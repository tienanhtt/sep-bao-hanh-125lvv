param(
  [int]$MonthsBack = 12,
  [switch]$ClearSoAndImei
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms

$code = @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

public class SepSafeNav {
    public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr hWndParent, EnumWindowsProc lpEnumFunc, IntPtr lParam);
    [DllImport("user32.dll")] public static extern IntPtr GetParent(IntPtr hWnd);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr hWnd, StringBuilder lpClassName, int nMaxCount);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);
    [DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId();
    [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint idAttach, uint idAttachTo, bool fAttach);
    [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int X, int Y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint dwFlags, uint dx, uint dy, uint dwData, UIntPtr dwExtraInfo);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr hWnd, uint Msg, IntPtr wParam, string lParam);
    [DllImport("oleacc.dll")] public static extern int AccessibleObjectFromWindow(IntPtr hwnd, uint id, ref Guid iid, [MarshalAs(UnmanagedType.Interface)] out object ppvObject);
    [DllImport("oleacc.dll")] public static extern int AccessibleChildren(Accessibility.IAccessible paccContainer, int iChildStart, int cChildren, [Out] object[] rgvarChildren, out int pcObtained);

    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    const uint WM_SETTEXT = 0x000C;
    const uint MOUSEEVENTF_LEFTDOWN = 0x0002;
    const uint MOUSEEVENTF_LEFTUP   = 0x0004;

    public static void ClickAt(int x, int y) {
        SetCursorPos(x, y);
        Thread.Sleep(60);
        mouse_event(MOUSEEVENTF_LEFTDOWN, 0, 0, 0, UIntPtr.Zero);
        Thread.Sleep(40);
        mouse_event(MOUSEEVENTF_LEFTUP, 0, 0, 0, UIntPtr.Zero);
    }

    public static bool ForceForeground(IntPtr hwnd, List<string> log) {
        if (hwnd == IntPtr.Zero) return false;
        if (IsIconic(hwnd)) {
            ShowWindow(hwnd, 9); // SW_RESTORE
            Thread.Sleep(700);
        }
        keybd_event(0x12, 0, 0, UIntPtr.Zero);
        keybd_event(0x12, 0, 2, UIntPtr.Zero);
        IntPtr fgHwnd = GetForegroundWindow();
        uint dummy;
        uint fgThread = (fgHwnd != IntPtr.Zero) ? GetWindowThreadProcessId(fgHwnd, out dummy) : 0;
        uint curThread = GetCurrentThreadId();
        bool attached = false;
        try {
            if (fgThread != 0 && fgThread != curThread) {
                attached = AttachThreadInput(fgThread, curThread, true);
            }
            BringWindowToTop(hwnd);
            SetForegroundWindow(hwnd);
        } finally {
            if (attached) AttachThreadInput(fgThread, curThread, false);
        }
        Thread.Sleep(220);
        bool ok = (GetForegroundWindow() == hwnd);
        if (log != null) log.Add("ForceForeground: " + ok);
        return ok;
    }

    // Detects the SEP Login dialog (contains visible "Đăng nhập" button and "Mật khẩu" label)
    public static IntPtr FindLoginDialog(int pid) {
        IntPtr found = IntPtr.Zero;
        EnumWindows((h, l) => {
            if (!IsWindowVisible(h) || found != IntPtr.Zero) return true;
            uint wpid = 0; GetWindowThreadProcessId(h, out wpid);
            if ((int)wpid != pid) return true;
            bool hasLoginBtn = false, hasPwdLabel = false;
            EnumChildWindows(h, (ch, cl) => {
                if (!IsWindowVisible(ch)) return true;
                var sb = new StringBuilder(128); GetWindowText(ch, sb, 128);
                string s = sb.ToString().Trim();
                if (s == "Đăng nhập") hasLoginBtn = true;
                if (s == "Mật khẩu") hasPwdLabel = true;
                return !(hasLoginBtn && hasPwdLabel);
            }, IntPtr.Zero);
            if (hasLoginBtn && hasPwdLabel) { found = h; return false; }
            return true;
        }, IntPtr.Zero);
        return found;
    }

    public static bool SubmitLoginDialog(IntPtr loginHwnd, string username, string password) {
        if (loginHwnd == IntPtr.Zero) return false;
        ForceForeground(loginHwnd, null);
        var edits = new List<KeyValuePair<int, IntPtr>>();
        IntPtr loginBtn = IntPtr.Zero;
        EnumChildWindows(loginHwnd, (ch, cl) => {
            if (!IsWindowVisible(ch)) return true;
            var cls = new StringBuilder(128); GetClassName(ch, cls, 128);
            var txt = new StringBuilder(128); GetWindowText(ch, txt, 128);
            if (cls.ToString().IndexOf("EDIT", StringComparison.OrdinalIgnoreCase) >= 0) {
                RECT r; GetWindowRect(ch, out r);
                edits.Add(new KeyValuePair<int, IntPtr>(r.Top, ch));
            } else if (txt.ToString().Trim() == "Đăng nhập") {
                loginBtn = ch;
            }
            return true;
        }, IntPtr.Zero);
        if (edits.Count < 2) return false;
        edits.Sort((a, b) => a.Key.CompareTo(b.Key));
        SendMessage(edits[0].Value, WM_SETTEXT, IntPtr.Zero, username);
        Thread.Sleep(100);
        SendMessage(edits[1].Value, WM_SETTEXT, IntPtr.Zero, password);
        Thread.Sleep(200);
        if (loginBtn != IntPtr.Zero) {
            RECT br; GetWindowRect(loginBtn, out br);
            ClickAt(br.Left + (br.Right - br.Left) / 2, br.Top + (br.Bottom - br.Top) / 2);
        } else {
            RECT pr; GetWindowRect(edits[1].Value, out pr);
            ClickAt(pr.Left + 20, pr.Top + 10);
            Thread.Sleep(100);
            System.Windows.Forms.SendKeys.SendWait("{ENTER}");
        }
        return true;
    }

    public static IntPtr FindMainWindow(int pid) {
        IntPtr best = IntPtr.Zero;
        EnumWindows((h, l) => {
            uint wpid = 0; GetWindowThreadProcessId(h, out wpid);
            if ((int)wpid != pid) return true;
            var sb = new StringBuilder(256); GetWindowText(h, sb, 256);
            string t = sb.ToString();
            if (t.IndexOf("SEP -", StringComparison.OrdinalIgnoreCase) >= 0) {
                best = h;
                return false;
            }
            return true;
        }, IntPtr.Zero);
        return best;
    }

    public static bool HasVisibleNavBar(IntPtr mainHwnd) {
        if (mainHwnd == IntPtr.Zero) return false;
        bool found = false;
        EnumChildWindows(mainHwnd, (h, l) => {
            if (!IsWindowVisible(h)) return true;
            var t = new StringBuilder(128); GetWindowText(h, t, 128);
            if (t.ToString() == "navBar") { found = true; return false; }
            return true;
        }, IntPtr.Zero);
        return found;
    }

    public static bool HasSessionExpiredDialog(int pid) {
        bool expired = false;
        EnumWindows((h, l) => {
            if (!IsWindowVisible(h)) return true;
            uint wpid = 0; GetWindowThreadProcessId(h, out wpid);
            if ((int)wpid != pid) return true;
            var sb = new StringBuilder(512); GetWindowText(h, sb, 512);
            string title = sb.ToString().ToLowerInvariant();
            if (title.Contains("hết phiên") || title.Contains("phiên làm việc") || title.Contains("session")) {
                expired = true; return false;
            }
            EnumChildWindows(h, (ch, cl) => {
                if (!IsWindowVisible(ch)) return true;
                var csb = new StringBuilder(512); GetWindowText(ch, csb, 512);
                string ct = csb.ToString().ToLowerInvariant();
                if (ct.Contains("hết phiên") || ct.Contains("phiên làm việc") || ct.Contains("đăng nhập lại")) {
                    expired = true; return false;
                }
                return true;
            }, IntPtr.Zero);
            return !expired;
        }, IntPtr.Zero);
        return expired;
    }

    public static IntPtr FindTuNgayLabel(IntPtr mainHwnd) {
        IntPtr found = IntPtr.Zero;
        EnumChildWindows(mainHwnd, (h, l) => {
            if (!IsWindowVisible(h)) return true;
            var t = new StringBuilder(128); GetWindowText(h, t, 128);
            if (t.ToString() == "Từ ngày") {
                RECT r; GetWindowRect(h, out r);
                if (r.Left >= 0) { found = h; return false; }
            }
            return true;
        }, IntPtr.Zero);
        return found;
    }

    static Accessibility.IAccessible FindTabAcc(Accessibility.IAccessible a, string targetName, int depth) {
        if (a == null || depth > 3) return null;
        string nm = ""; int role = 0;
        try { nm = a.get_accName(0) ?? ""; } catch {}
        try { role = Convert.ToInt32(a.get_accRole(0)); } catch {}
        if (role == 37 && nm.Trim().Equals(targetName, StringComparison.OrdinalIgnoreCase)) return a;
        int cc = 0; try { cc = a.accChildCount; } catch {}
        if (cc <= 0) return null;
        var k = new object[Math.Min(cc, 30)]; int g = 0;
        if (AccessibleChildren(a, 0, k.Length, k, out g) == 0) {
            for (int i = 0; i < g; i++) {
                var found = FindTabAcc(k[i] as Accessibility.IAccessible, targetName, depth + 1);
                if (found != null) return found;
            }
        }
        return null;
    }

    public static bool ActivateExistingTab(IntPtr mainHwnd, string tabName) {
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        bool activated = false;
        EnumChildWindows(mainHwnd, (h, l) => {
            if (!IsWindowVisible(h) || activated) return true;
            RECT r; GetWindowRect(h, out r);
            if (r.Left >= 180 && r.Top >= 60 && r.Top <= 135 && (r.Bottom - r.Top) <= 45 && (r.Right - r.Left) >= 200) {
                object o;
                if (AccessibleObjectFromWindow(h, 0xFFFFFFFC, ref iid, out o) == 0 && o != null) {
                    var bar = (Accessibility.IAccessible)o;
                    int bx=0, by=0, bw=0, bh=0;
                    try { bar.accLocation(out bx, out by, out bw, out bh, 0); } catch {}
                    if (bw <= 0 || bh <= 0) return true;
                    var tab = FindTabAcc(bar, tabName, 0);
                    if (tab != null) {
                        int tx=0, ty=0, tw=0, th=0;
                        try { tab.accLocation(out tx, out ty, out tw, out th, 0); } catch {}
                        if (tw > 0 && th > 0) {
                            int clickX = r.Left + (int)Math.Round((double)(tx + tw / 2 - bx) * (r.Right - r.Left) / bw);
                            int clickY = r.Top  + (int)Math.Round((double)(ty + th / 2 - by) * (r.Bottom - r.Top) / bh);
                            ClickAt(clickX, clickY);
                            Thread.Sleep(450);
                            activated = true;
                            return false;
                        }
                    }
                }
            }
            return true;
        }, IntPtr.Zero);
        return activated;
    }

    public static bool HasVisibleIntakeGrid(IntPtr mainHwnd) {
        var iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        bool found = false;
        EnumChildWindows(mainHwnd, (window, unused) => {
            if (!IsWindowVisible(window)) return true;
            RECT rect; GetWindowRect(window, out rect);
            if (rect.Right - rect.Left < 380 || rect.Bottom - rect.Top < 180) return true;
            object accessible;
            if (AccessibleObjectFromWindow(window, 0xFFFFFFFC, ref iid, out accessible) != 0) return true;
            var grid = accessible as Accessibility.IAccessible;
            if (grid == null) return true;
            try {
                int length = grid.accChildCount;
                if (length < 3 || length > 14) return true;
                var areas = new object[length]; int areaCount;
                if (AccessibleChildren(grid, 0, length, areas, out areaCount) != 0) return true;
                for (int i = 0; i < areaCount; i++) {
                    var area = areas[i] as Accessibility.IAccessible;
                    if (area == null || area.get_accName(0) != "Vùng Tiêu đề đầu") continue;
                    int columns = area.accChildCount;
                    if (columns < 70 || columns > 110) continue;
                    var headers = new object[columns]; int headerCount;
                    if (AccessibleChildren(area, 0, columns, headers, out headerCount) != 0) continue;
                    var names = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                    for (int col = 0; col < headerCount; col++) {
                        var header = headers[col] as Accessibility.IAccessible;
                        if (header != null) names.Add((header.get_accName(0) ?? "").Trim());
                    }
                    if (names.Contains("Ngày TN") && names.Contains("IMEI") &&
                        names.Contains("SĐT") && (names.Contains("SO") || names.Contains("Số SO"))) {
                        found = true;
                        return false;
                    }
                }
            } catch (COMException) {}
            return true;
        }, IntPtr.Zero);
        return found;
    }

    public static bool EnsureTiepNhanOpen(IntPtr mainHwnd, List<string> log) {
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        ForceForeground(mainHwnd, log);

        // 1. Already active?
        if (HasVisibleIntakeGrid(mainHwnd)) {
            log.Add("Tab Tiếp nhận is already active.");
            return true;
        }

        // 2. Already open in background tab? Click existing tab (zero duplicate tabs!)
        if (ActivateExistingTab(mainHwnd, "Tiếp nhận")) {
            for (int wait = 0; wait < 10; wait++) {
                if (HasVisibleIntakeGrid(mainHwnd)) {
                    log.Add("Switched to existing tab Tiếp nhận.");
                    return true;
                }
                Thread.Sleep(180);
            }
        }

        // 3. Open fresh from BẢO HÀNH -> Dịch vụ -> Tiếp nhận
        for (int attempt = 0; attempt < 3; attempt++) {
            EnumChildWindows(mainHwnd, (h, l) => {
                if (!IsWindowVisible(h)) return true;
                var t = new StringBuilder(128); GetWindowText(h, t, 128);
                if (t.ToString() == "navBar") {
                    object o;
                    if (AccessibleObjectFromWindow(h, 0xFFFFFFFC, ref iid, out o) == 0 && o != null) {
                        var a = (Accessibility.IAccessible)o; int n = a.accChildCount; var k = new object[n]; int g = 0;
                        AccessibleChildren(a, 0, n, k, out g);
                        for (int i = 0; i < g; i++) {
                            var ka = k[i] as Accessibility.IAccessible;
                            if (ka != null && (ka.get_accName(0) ?? "") == "BẢO HÀNH") {
                                ka.accDoDefaultAction(0);
                                Thread.Sleep(450);
                                break;
                            }
                        }
                    }
                    return false;
                }
                return true;
            }, IntPtr.Zero);

            // Look for "Tiếp nhận" item in left sidebar MSAA list first (works even if Dịch vụ already expanded)
            bool clickedItem = false;
            EnumChildWindows(mainHwnd, (h, l) => {
                if (!IsWindowVisible(h) || clickedItem) return true;
                RECT r; GetWindowRect(h, out r);
                if (r.Left < 240 && (r.Bottom - r.Top) >= 50 && (r.Right - r.Left) <= 250) {
                    object o;
                    if (AccessibleObjectFromWindow(h, 0xFFFFFFFC, ref iid, out o) == 0 && o != null) {
                        var a = (Accessibility.IAccessible)o;
                        int cc = 0; try { cc = a.accChildCount; } catch {}
                        if (cc >= 1 && cc <= 15) {
                            var k = new object[cc]; int g = 0;
                            if (AccessibleChildren(a, 0, cc, k, out g) == 0) {
                                for (int i = 0; i < g; i++) {
                                    var ka = k[i] as Accessibility.IAccessible;
                                    if (ka != null && (ka.get_accName(0) ?? "") == "Tiếp nhận") {
                                        int rowH = (r.Bottom - r.Top) / Math.Max(1, g);
                                        ClickAt(r.Left + 80, r.Top + (i * rowH) + (rowH / 2));
                                        clickedItem = true;
                                        return false;
                                    }
                                }
                            }
                        }
                    }
                }
                return true;
            }, IntPtr.Zero);

            if (clickedItem) {
                for (int w = 0; w < 12; w++) {
                    Thread.Sleep(500);
                    if (HasVisibleIntakeGrid(mainHwnd)) {
                        log.Add("Opened Tiếp nhận from BẢO HÀNH sidebar.");
                        return true;
                    }
                }
            }

            // Otherwise click "Dịch vụ" header to expand it
            IntPtr dichVu = IntPtr.Zero;
            EnumChildWindows(mainHwnd, (h, l) => {
                if (!IsWindowVisible(h)) return true;
                var t = new StringBuilder(128); GetWindowText(h, t, 128);
                RECT r; GetWindowRect(h, out r);
                if (r.Left < 240 && t.ToString() == "Dịch vụ") { dichVu = h; return false; }
                return true;
            }, IntPtr.Zero);
            if (dichVu != IntPtr.Zero) {
                RECT dr; GetWindowRect(dichVu, out dr);
                ClickAt(dr.Left + 80, dr.Top + 18);
                Thread.Sleep(450);
            } else {
                Thread.Sleep(600);
            }
        }
        log.Add("ERROR: Could not open tab Tiếp nhận under BẢO HÀNH.");
        return false;
    }

    public static List<IntPtr> FindFilterPickers(IntPtr mainHwnd, out List<IntPtr> editBoxes) {
        editBoxes = new List<IntPtr>();
        var pickers = new List<KeyValuePair<int, IntPtr>>();
        IntPtr tuLabel = FindTuNgayLabel(mainHwnd);
        if (tuLabel == IntPtr.Zero) return new List<IntPtr>();
        IntPtr panel = GetParent(tuLabel);
        RECT tuRect; GetWindowRect(tuLabel, out tuRect);
        var localEdits = editBoxes;

        EnumChildWindows(panel, (h, l) => {
            if (!IsWindowVisible(h)) return true;
            var cls = new StringBuilder(256); GetClassName(h, cls, 256);
            string cs = cls.ToString();
            RECT r; GetWindowRect(h, out r);
            if (cs.Contains("SysDateTimePick32")) {
                pickers.Add(new KeyValuePair<int, IntPtr>(r.Left, h));
            } else if (cs.IndexOf("EDIT", StringComparison.OrdinalIgnoreCase) >= 0 && Math.Abs(r.Top - tuRect.Top) <= 80 && (r.Right - r.Left) >= 60) {
                localEdits.Add(h);
            }
            return true;
        }, IntPtr.Zero);

        pickers.Sort((a, b) => a.Key.CompareTo(b.Key));
        var result = new List<IntPtr>();
        foreach (var kv in pickers) result.Add(kv.Value);
        return result;
    }

    public static RECT GetRect(IntPtr h) { RECT r; GetWindowRect(h, out r); return r; }
    public static void ClearEdit(IntPtr h) { SendMessage(h, WM_SETTEXT, IntPtr.Zero, ""); }

    public static string GetAccValue(IntPtr h) {
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        object o;
        if (AccessibleObjectFromWindow(h, 0xFFFFFFFC, ref iid, out o) == 0 && o != null) {
            var a = (Accessibility.IAccessible)o;
            try { return a.get_accValue(0) ?? ""; } catch {}
        }
        var sb = new StringBuilder(256); GetWindowText(h, sb, 256);
        return sb.ToString();
    }

    public static bool ClearGridFilterPanel(IntPtr mainHwnd) {
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        bool cleared = false;
        EnumChildWindows(mainHwnd, (h, l) => {
            if (!IsWindowVisible(h) || cleared) return true;
            RECT rc; GetWindowRect(h, out rc);
            if ((rc.Right - rc.Left) < 500 || (rc.Bottom - rc.Top) < 300) return true;
            object o;
            if (AccessibleObjectFromWindow(h, 0xFFFFFFFC, ref iid, out o) == 0 && o != null) {
                var a = (Accessibility.IAccessible)o;
                int n = 0; try { n = a.accChildCount; } catch {}
                if (n >= 5 && n <= 14) {
                    var k = new object[n]; int g = 0;
                    if (AccessibleChildren(a, 0, n, k, out g) == 0) {
                        bool isWarranty = false;
                        int gridX=0, gridY=0, gridW=0, gridH=0;
                        try { a.accLocation(out gridX, out gridY, out gridW, out gridH, 0); } catch {}
                        int hScrollBottom = 0;
                        bool hasActiveFilterText = false;
                        for (int i = 0; i < g; i++) {
                            var ka = k[i] as Accessibility.IAccessible;
                            if (ka == null) continue;
                            string nm = ""; try { nm = ka.get_accName(0) ?? ""; } catch {}
                            if (nm == "Vùng Tiêu đề đầu" && ka.accChildCount >= 70 && ka.accChildCount <= 110) {
                                isWarranty = true;
                            } else if (nm == "thanh cuộn") {
                                int sx=0, sy=0, sw=0, sh=0;
                                try { ka.accLocation(out sx, out sy, out sw, out sh, 0); } catch {}
                                if (sw > sh && sy + sh > hScrollBottom) hScrollBottom = sy + sh;
                            } else if (nm == "Dòng Lọc" || nm == "Filter Row") {
                                int fc = Math.Min(ka.accChildCount, 30);
                                var fk = new object[fc]; int fg = 0;
                                if (fc > 0 && AccessibleChildren(ka, 0, fc, fk, out fg) == 0) {
                                    for (int j = 0; j < fg; j++) {
                                        var fa = fk[j] as Accessibility.IAccessible;
                                        if (fa == null) continue;
                                        string fv = ""; try { fv = (fa.get_accValue(0) ?? "").Trim(); } catch {}
                                        if (fv.Length > 0 && !fv.Equals("Không xác định", StringComparison.OrdinalIgnoreCase)) {
                                            hasActiveFilterText = true;
                                            break;
                                        }
                                    }
                                }
                            }
                        }
                        if (isWarranty) {
                            bool hasBottomFilterBar = (hScrollBottom > 0 && (gridY + gridH - hScrollBottom) >= 35);
                            if (hasBottomFilterBar || hasActiveFilterText) {
                                ForceForeground(mainHwnd, null);
                                ClickAt(rc.Left + 14, rc.Bottom - 16);
                                Thread.Sleep(400);
                                cleared = true;
                            }
                            return false;
                        }
                    }
                }
            }
            return true;
        }, IntPtr.Zero);
        return cleared;
    }

    public static bool ClickLamMoi(IntPtr mainHwnd) {
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        IntPtr cmdBar = IntPtr.Zero;
        EnumChildWindows(mainHwnd, (h, l) => {
            if (!IsWindowVisible(h)) return true;
            var t = new StringBuilder(128); GetWindowText(h, t, 128);
            if (t.ToString() == "Commands Bar") { cmdBar = h; return false; }
            return true;
        }, IntPtr.Zero);
        if (cmdBar == IntPtr.Zero) return false;
        object o;
        if (AccessibleObjectFromWindow(cmdBar, 0xFFFFFFFC, ref iid, out o) == 0 && o != null) {
            var a = (Accessibility.IAccessible)o; int n = a.accChildCount; var k = new object[n]; int g = 0;
            AccessibleChildren(a, 0, n, k, out g);
            for (int i = 0; i < g; i++) {
                var ka = k[i] as Accessibility.IAccessible;
                if (ka != null && (ka.get_accName(0) ?? "") == "Làm mới") {
                    ka.accDoDefaultAction(0);
                    return true;
                }
            }
        }
        return false;
    }
}
"@

Add-Type -TypeDefinition $code -ReferencedAssemblies @('Accessibility.dll', 'System.Windows.Forms.dll')

function Get-SepLoginConfig {
  $cfgPath = Join-Path $PSScriptRoot 'sep_login_config.json'
  if (Test-Path $cfgPath) {
    return (Get-Content $cfgPath -Raw -Encoding utf8 | ConvertFrom-Json)
  }
  return [pscustomobject]@{ exePath = 'C:\SEP\CPS\HCM\SEP.Shell.exe'; username = ''; password = '' }
}

function Ensure-SepLoggedIn([switch]$ForceRestart) {
  $cfg = Get-SepLoginConfig
  $exe = if ($cfg.exePath -and (Test-Path $cfg.exePath)) { $cfg.exePath } else { 'C:\SEP\CPS\HCM\SEP.Shell.exe' }
  $shortcut = (Get-ChildItem "$env:USERPROFILE\Desktop","$env:PUBLIC\Desktop" -Filter 'SEP - CPS HCM.lnk' -ErrorAction SilentlyContinue | Select-Object -First 1).FullName

  $proc = Get-Process -Name 'SEP.Shell' -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($ForceRestart -and $proc) {
    Write-Host "Restarting SEP cleanly due to expired session..."
    Get-Process -Name 'SEP.Shell' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2
    $proc = $null
  }

  if (-not $proc) {
    if ($shortcut -and (Test-Path $shortcut)) {
      Write-Host "Launching SEP Desktop via shortcut: $shortcut"
      Start-Process -FilePath 'explorer.exe' -ArgumentList "`"$shortcut`""
    } elseif (Test-Path $exe) {
      Write-Host "Launching SEP Desktop: $exe"
      Start-Process -FilePath $exe -WorkingDirectory (Split-Path $exe -Parent)
    } else {
      throw "SEP executable not found at $exe"
    }
  }

  # Wait up to 60s for either login dialog OR ready main shell (cold start takes ~20-25s)
  $submittedLogin = $false
  for ($i = 0; $i -lt 60; $i++) {
    Start-Sleep -Seconds 1
    $proc = Get-Process -Name 'SEP.Shell' -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $proc) { continue }

    $loginHwnd = [SepSafeNav]::FindLoginDialog($proc.Id)
    if ($loginHwnd -ne [IntPtr]::Zero) {
      if (-not $submittedLogin -and $cfg.username -and $cfg.password) {
        Write-Host "SEP login dialog detected. Logging in as $($cfg.username)..."
        if ([SepSafeNav]::SubmitLoginDialog($loginHwnd, [string]$cfg.username, [string]$cfg.password)) {
          $submittedLogin = $true
          Start-Sleep -Seconds 4
        }
      }
      continue
    }

    $mainHwnd = [SepSafeNav]::FindMainWindow($proc.Id)
    if ($mainHwnd -eq [IntPtr]::Zero) { $mainHwnd = $proc.MainWindowHandle }
    if ($mainHwnd -ne [IntPtr]::Zero) {
      if ([SepSafeNav]::IsIconic($mainHwnd)) {
        [void][SepSafeNav]::ShowWindow($mainHwnd, 3)
        Start-Sleep -Milliseconds 400
      }
      if ([SepSafeNav]::HasVisibleNavBar($mainHwnd) -or [SepSafeNav]::FindTuNgayLabel($mainHwnd) -ne [IntPtr]::Zero) {
        Write-Host "SEP main shell is ready (PID=$($proc.Id) HWND=$mainHwnd)."
        Start-Sleep -Milliseconds 1000
        return $proc
      }
    }
  }
  throw "SEP timed out waiting for login / main shell."
}

function Invoke-SepRefreshPass([switch]$ForceRestart) {
  $proc = Get-Process -Name 'SEP.Shell' -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($ForceRestart -or -not $proc) {
    $proc = Ensure-SepLoggedIn -ForceRestart:$ForceRestart
  } elseif ([SepSafeNav]::HasSessionExpiredDialog($proc.Id)) {
    Write-Host "Detected session expired dialog. Restarting SEP..."
    $proc = Ensure-SepLoggedIn -ForceRestart
  } else {
    $mHwnd = [SepSafeNav]::FindMainWindow($proc.Id)
    if ($mHwnd -eq [IntPtr]::Zero) { $mHwnd = $proc.MainWindowHandle }
    if ($mHwnd -ne [IntPtr]::Zero -and [SepSafeNav]::IsIconic($mHwnd)) {
      [void][SepSafeNav]::ShowWindow($mHwnd, 3)
      Start-Sleep -Milliseconds 400
    }
    if ([SepSafeNav]::FindLoginDialog($proc.Id) -ne [IntPtr]::Zero -or ($mHwnd -eq [IntPtr]::Zero) -or (-not [SepSafeNav]::HasVisibleNavBar($mHwnd) -and [SepSafeNav]::FindTuNgayLabel($mHwnd) -eq [IntPtr]::Zero)) {
      $proc = Ensure-SepLoggedIn
    }
  }

  $mainHwnd = [SepSafeNav]::FindMainWindow($proc.Id)
  if ($mainHwnd -eq [IntPtr]::Zero) { $mainHwnd = $proc.MainWindowHandle }
  $log = New-Object 'System.Collections.Generic.List[string]'
  $ok = [SepSafeNav]::EnsureTiepNhanOpen($mainHwnd, $log)
  $log | ForEach-Object { Write-Host $_ }
  if (-not $ok) { return $false }

  $editBoxes = New-Object 'System.Collections.Generic.List[IntPtr]'
  $pickers = [SepSafeNav]::FindFilterPickers($mainHwnd, [ref]$editBoxes)
  Write-Host "DatePickers found: $($pickers.Count)"

  $toDt = Get-Date
  $fromDt = $toDt.AddMonths(-$MonthsBack)

  if ($pickers.Count -ge 1) {
    [void][SepSafeNav]::ForceForeground($mainHwnd, $null)
    $fromHwnd = $pickers[0]
    $before = [SepSafeNav]::GetAccValue($fromHwnd)
    $targetStr = $fromDt.ToString('dd/MM/yyyy')
    if ($before -ne $targetStr) {
      $r = [SepSafeNav]::GetRect($fromHwnd)
      [SepSafeNav]::ClickAt($r.Left + 14, $r.Top + ($r.Bottom - $r.Top) / 2)
      Start-Sleep -Milliseconds 120
      $dStr = $fromDt.ToString('dd'); $mStr = $fromDt.ToString('MM'); $yStr = $fromDt.ToString('yyyy')
      [System.Windows.Forms.SendKeys]::SendWait("$dStr{RIGHT}$mStr{RIGHT}$yStr")
      Start-Sleep -Milliseconds 200
      $after = [SepSafeNav]::GetAccValue($fromHwnd)
      Write-Host "Từ ngày: '$before' -> '$after' (target: $targetStr)"
    } else {
      Write-Host "Từ ngày already set to $targetStr."
    }
  }

  if ($ClearSoAndImei) {
    foreach ($eb in $editBoxes) { [SepSafeNav]::ClearEdit($eb) }
    Write-Host "Cleared $($editBoxes.Count) filter edit box(es)."
    if ([SepSafeNav]::ClearGridFilterPanel($mainHwnd)) {
      Write-Host "Cleared active DevExpress grid Filter Panel (red X)."
    }
  }

  $clicked = [SepSafeNav]::ClickLamMoi($mainHwnd)
  if (-not $clicked) {
    [void][SepSafeNav]::ForceForeground($mainHwnd, $null)
    [System.Windows.Forms.SendKeys]::SendWait("{F5}")
    Write-Host "Sent F5 fallback for Làm mới."
  } else {
    Write-Host "Clicked Làm mới: $clicked"
  }
  Start-Sleep -Seconds 3

  if ([SepSafeNav]::HasSessionExpiredDialog($proc.Id)) {
    Write-Host "Session expired popup detected after refresh!"
    return $false
  }
  if (-not [SepSafeNav]::HasVisibleIntakeGrid($mainHwnd)) {
    $log.Clear()
    $ok = [SepSafeNav]::EnsureTiepNhanOpen($mainHwnd, $log)
    $log | ForEach-Object { Write-Host $_ }
    if (-not $ok) { return $false }
  }
  return $true
}

$success = Invoke-SepRefreshPass
if (-not $success) {
  $pNow = Get-Process -Name 'SEP.Shell' -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($pNow -and [SepSafeNav]::HasSessionExpiredDialog($pNow.Id)) {
    Write-Host "Session expired confirmed. Restarting SEP once..."
    $success = Invoke-SepRefreshPass -ForceRestart
  }
}
if (-not $success) { exit 1 }
