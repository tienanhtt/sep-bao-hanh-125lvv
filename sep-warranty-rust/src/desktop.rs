use crate::progress::Progress;
use anyhow::{Context, Result};
use std::os::windows::process::CommandExt;
use std::path::PathBuf;
use std::process::Command;
use std::ptr::null;
use std::sync::{
    Arc,
    atomic::{AtomicBool, Ordering},
};
use std::time::{Duration, Instant};
use tao::{
    dpi::LogicalSize,
    event::{Event, WindowEvent},
    event_loop::{ControlFlow, EventLoop},
    platform::windows::{WindowBuilderExtWindows, WindowExtWindows},
    window::{Icon, Window, WindowBuilder},
};
use windows_sys::Win32::{
    Foundation::HWND,
    Graphics::{
        Dwm::{
            DWMWA_BORDER_COLOR, DWMWA_WINDOW_CORNER_PREFERENCE, DWMWCP_DONOTROUND,
            DwmSetWindowAttribute,
        },
        Gdi::{GetMonitorInfoW, MONITOR_DEFAULTTONEAREST, MONITORINFO, MonitorFromWindow},
    },
    UI::{
        HiDpi::GetDpiForWindow,
        Shell::{SetCurrentProcessExplicitAppUserModelID, ShellExecuteW},
        WindowsAndMessaging::{
            FindWindowW, GetForegroundWindow, HWND_TOPMOST, SW_HIDE, SW_RESTORE, SW_SHOWNORMAL,
            SWP_NOACTIVATE, SWP_SHOWWINDOW, SetForegroundWindow, SetWindowPos, ShowWindow,
        },
    },
};
use wry::{NewWindowResponse, PageLoadEvent, WebContext, WebViewBuilder};

const MAIN_CLASS: &str = "SepBaoHanhDesktop";
const ICON: &[u8] = include_bytes!("../assets/sep-app.rgba");
const ISLAND: &str = include_str!("../web/progress.html");
const ISLAND_SIZE: LogicalSize<f64> = LogicalSize::new(472.0, 114.0);

fn wide(value: &str) -> Vec<u16> {
    value.encode_utf16().chain([0]).collect()
}

pub fn raise_existing() -> bool {
    let name = wide(MAIN_CLASS);
    unsafe {
        let window = FindWindowW(name.as_ptr(), null());
        if window.is_null() {
            return false;
        }
        ShowWindow(window, SW_RESTORE);
        SetForegroundWindow(window);
        true
    }
}

fn focus_existing_zalo_tab() -> bool {
    const CREATE_NO_WINDOW: u32 = 0x0800_0000;
    let script = r#"
$ErrorActionPreference = 'SilentlyContinue'
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
public static class ZaloTabWin {
    public delegate bool Cb(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] public static extern bool EnumWindows(Cb cb, IntPtr l);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int n);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr h);
    [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassName(IntPtr h, StringBuilder sb, int n);
    public static List<IntPtr> BrowserWindows(HashSet<uint> pids) {
        var list = new List<IntPtr>();
        EnumWindows((h, l) => {
            if (!IsWindowVisible(h)) return true;
            uint p; GetWindowThreadProcessId(h, out p);
            if (!pids.Contains(p)) return true;
            var cls = new StringBuilder(64); GetClassName(h, cls, 64);
            if (cls.ToString() == "Chrome_WidgetWin_1") list.Add(h);
            return true;
        }, IntPtr.Zero);
        return list;
    }
    public static void FocusWin(IntPtr h) {
        if (IsIconic(h)) ShowWindow(h, 9);
        keybd_event(0x12, 0, 0, UIntPtr.Zero);
        SetForegroundWindow(h);
        BringWindowToTop(h);
        keybd_event(0x12, 0, 2, UIntPtr.Zero);
    }
}
'@
$pids = New-Object 'System.Collections.Generic.HashSet[uint32]'
foreach ($p in (Get-Process -Name chrome,msedge -ErrorAction SilentlyContinue)) { [void]$pids.Add([uint32]$p.Id) }
$tabCond = [Windows.Automation.PropertyCondition]::new([Windows.Automation.AutomationElement]::ControlTypeProperty, [Windows.Automation.ControlType]::TabItem)
foreach ($hwnd in [ZaloTabWin]::BrowserWindows($pids)) {
  try {
    $root = [Windows.Automation.AutomationElement]::FromHandle($hwnd)
    $tabs = $root.FindAll([Windows.Automation.TreeScope]::Descendants, $tabCond)
    foreach ($t in $tabs) {
      $name = $t.Current.Name
      if ($name -match 'Salework\s*Zalo|zalo\.salework\.net') {
        [ZaloTabWin]::FocusWin($hwnd)
        $sel = $null
        if ($t.TryGetCurrentPattern([Windows.Automation.SelectionItemPattern]::Pattern, [ref]$sel)) {
          $sel.Select()
        } else {
          $inv = $null
          if ($t.TryGetCurrentPattern([Windows.Automation.InvokePattern]::Pattern, [ref]$inv)) { $inv.Invoke() }
        }
        exit 0
      }
    }
  } catch {}
}
exit 1
"#;
    Command::new("powershell.exe")
        .creation_flags(CREATE_NO_WINDOW)
        .args(["-NoProfile", "-NonInteractive", "-Command", script])
        .status()
        .is_ok_and(|s| s.success())
}

fn open_link(url: &str) {
    if !url.starts_with("https://") && !url.starts_with("http://") {
        return;
    }
    let url = url.to_owned();
    std::thread::spawn(move || {
        if url.starts_with("https://zalo.salework.net") && focus_existing_zalo_tab() {
            return;
        }
        let verb = wide("open");
        let url_w = wide(&url);
        unsafe {
            ShellExecuteW(
                std::ptr::null_mut(),
                verb.as_ptr(),
                url_w.as_ptr(),
                null(),
                null(),
                SW_SHOWNORMAL,
            );
        }
    });
}

fn place_island(island: &Window, main: &Window) {
    unsafe {
        let foreground = GetForegroundWindow();
        let source = if foreground.is_null() {
            main.hwnd() as HWND
        } else {
            foreground
        };
        let monitor = MonitorFromWindow(source, MONITOR_DEFAULTTONEAREST);
        let mut info = MONITORINFO {
            cbSize: size_of::<MONITORINFO>() as u32,
            ..std::mem::zeroed()
        };
        if GetMonitorInfoW(monitor, &mut info) == 0 {
            return;
        }
        let window = island.hwnd() as HWND;
        // Always use our own DPI-aware island/main window for scaling — never a DPI-unaware
        // foreground app like SEP.Shell (whose GetDpiForWindow returns 96 even at 175% DPI).
        let scale = f64::from(GetDpiForWindow(window).max(GetDpiForWindow(main.hwnd() as HWND)).max(96)) / 96.0;
        let width = (ISLAND_SIZE.width * scale).round() as i32;
        let height = (ISLAND_SIZE.height * scale).round() as i32;
        let x = info.rcWork.left + (info.rcWork.right - info.rcWork.left - width) / 2;
        let y = info.rcWork.top + (2.0 * scale).round() as i32;
        SetWindowPos(
            window,
            HWND_TOPMOST,
            x,
            y,
            width,
            height,
            SWP_NOACTIVATE | SWP_SHOWWINDOW,
        );
    }
}

fn set_island_frame(window: &Window) {
    const NO_BORDER: u32 = 0xffff_fffe;
    let window = window.hwnd() as HWND;
    unsafe {
        DwmSetWindowAttribute(
            window,
            DWMWA_BORDER_COLOR as u32,
            (&NO_BORDER as *const u32).cast(),
            size_of::<u32>() as u32,
        );
        DwmSetWindowAttribute(
            window,
            DWMWA_WINDOW_CORNER_PREFERENCE as u32,
            (&DWMWCP_DONOTROUND as *const i32).cast(),
            size_of::<i32>() as u32,
        );
    }
}

pub fn run(origin: String, progress: Arc<Progress>) -> Result<()> {
    let app_id = wide("SEP.BaoHanh.PC.125LVV");
    unsafe { SetCurrentProcessExplicitAppUserModelID(app_id.as_ptr()) };
    let events = EventLoop::new();
    let icon = Icon::from_rgba(ICON.to_vec(), 64, 64)?;
    let main = WindowBuilder::new()
        .with_title("SEP Bảo Hành • 125LVV (PC)")
        .with_window_classname(MAIN_CLASS)
        .with_window_icon(Some(icon.clone()))
        .with_taskbar_icon(Some(icon))
        .with_inner_size(LogicalSize::new(1440.0, 940.0))
        .with_min_inner_size(LogicalSize::new(780.0, 540.0))
        .with_visible(false)
        .build(&events)?;

    let folder = std::env::var_os("LOCALAPPDATA")
        .map(PathBuf::from)
        .unwrap_or_else(std::env::temp_dir)
        .join("SEP-Bao-Hanh")
        .join("WebView");
    std::fs::create_dir_all(&folder)?;
    let mut context = WebContext::new(Some(folder));
    let local_url = format!("{origin}/");
    let allowed = local_url.clone();
    let board = WebViewBuilder::new_with_web_context(&mut context)
        .with_url(local_url)
        .with_background_color((24, 25, 33, 255))
        .with_navigation_handler(move |url| {
            if url.starts_with(&allowed) {
                true
            } else {
                open_link(&url);
                false
            }
        })
        .with_new_window_req_handler(|url, _| {
            open_link(&url);
            NewWindowResponse::Deny
        })
        .build(&main)
        .context("Không mở được cửa sổ SEP Bảo Hành bằng Microsoft Edge WebView2")?;
    let island = WindowBuilder::new()
        .with_title("Tiến trình SEP")
        .with_window_classname("SepBaoHanhProgress")
        .with_inner_size(ISLAND_SIZE)
        .with_resizable(false)
        .with_decorations(false)
        .with_undecorated_shadow(false)
        .with_transparent(true)
        .with_skip_taskbar(true)
        .with_focusable(false)
        .with_focused(false)
        .with_always_on_top(true)
        .with_visible(false)
        .build(&events)?;
    set_island_frame(&island);
    island.set_ignore_cursor_events(true)?;
    let ready = Arc::new(AtomicBool::new(false));
    let report_ready = ready.clone();
    let island_view = WebViewBuilder::new_with_web_context(&mut context)
        .with_html(ISLAND)
        .with_transparent(true)
        .with_background_color((0, 0, 0, 0))
        .with_focused(false)
        .with_on_page_load_handler(move |event, _| {
            if matches!(event, PageLoadEvent::Finished) {
                report_ready.store(true, Ordering::Relaxed);
            }
        })
        .build(&island)?;
    main.set_visible(true);
    main.set_focus();

    let mut last = None;
    events.run(move |event, _, flow| {
        let _keep_alive = (&board, &context);
        *flow = ControlFlow::WaitUntil(Instant::now() + Duration::from_millis(200));
        match event {
            Event::WindowEvent {
                window_id,
                event: WindowEvent::CloseRequested,
                ..
            } if window_id == main.id() => main.set_visible(false),
            Event::MainEventsCleared if ready.load(Ordering::Relaxed) => {
                let current = progress.snapshot();
                if current != last {
                    if let Some(state) = &current {
                        let script = format!("window.renderProgress({state},{});", last.is_none());
                        if island_view.evaluate_script(&script).is_err() {
                            return;
                        }
                        if last.is_none()
                            || last.as_ref().is_some_and(|previous: &serde_json::Value| {
                                previous["detail"] != state["detail"]
                            })
                        {
                            place_island(&island, &main);
                        }
                    } else {
                        unsafe { ShowWindow(island.hwnd() as HWND, SW_HIDE) };
                    }
                    last = current;
                }
            }
            _ => {}
        }
    });
}
