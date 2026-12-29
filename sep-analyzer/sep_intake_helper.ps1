param(
  [Parameter(Mandatory = $true)]
  [string]$RequestJsonPath,
  [Parameter(Mandatory = $true)]
  [string]$OutJsonPath
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms

$code = @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

public class SepIntakeEngine {
    public delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr l);
    [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr p, EnumProc cb, IntPtr l);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId();
    [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint a, uint b, bool f);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr h);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] public static extern bool IsWindowEnabled(IntPtr h);
    [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder sb, int n);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassName(IntPtr h, StringBuilder sb, int n);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr h, uint msg, IntPtr wp, StringBuilder lp);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr h, uint msg, IntPtr wp, string lp);
    [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, uint msg, IntPtr wp, IntPtr lp);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
    [DllImport("user32.dll", SetLastError=true)] public static extern uint SendInput(uint nInputs, INPUT[] pInputs, int cbSize);
    [DllImport("oleacc.dll")] public static extern int AccessibleObjectFromWindow(IntPtr hwnd, uint id, ref Guid iid, [MarshalAs(UnmanagedType.Interface)] out object ppvObject);
    [DllImport("oleacc.dll")] public static extern int AccessibleChildren(Accessibility.IAccessible paccContainer, int iChildStart, int cChildren, [Out] object[] rgvarChildren, out int pcObtained);

    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }

    [StructLayout(LayoutKind.Sequential)]
    public struct INPUT {
        public uint type;
        public INPUTUNION U;
    }
    [StructLayout(LayoutKind.Explicit)]
    public struct INPUTUNION {
        [FieldOffset(0)] public MOUSEINPUT mi;
        [FieldOffset(0)] public KEYBDINPUT ki;
    }
    [StructLayout(LayoutKind.Sequential)]
    public struct MOUSEINPUT {
        public int dx, dy;
        public uint mouseData, dwFlags, time;
        public IntPtr dwExtraInfo;
    }
    [StructLayout(LayoutKind.Sequential)]
    public struct KEYBDINPUT {
        public ushort wVk, wScan;
        public uint dwFlags, time;
        public IntPtr dwExtraInfo;
    }

    const uint INPUT_KEYBOARD = 1;
    const uint KEYEVENTF_KEYUP = 0x0002;
    const uint KEYEVENTF_UNICODE = 0x0004;
    const uint WM_SETTEXT = 0x000C;
    const uint WM_GETTEXT = 0x000D;
    const uint WM_GETTEXTLENGTH = 0x000E;
    const uint BM_GETCHECK = 0x00F0;

    public static string GetText(IntPtr h) {
        if (h == IntPtr.Zero) return "";
        var sb = new StringBuilder(512);
        int len = GetWindowText(h, sb, 512);
        if (len > 0) return sb.ToString();
        try {
            IntPtr l = SendMessage(h, WM_GETTEXTLENGTH, IntPtr.Zero, IntPtr.Zero);
            int n = l.ToInt32();
            if (n > 0 && n < 8192) {
                var sb2 = new StringBuilder(n + 4);
                SendMessage(h, WM_GETTEXT, new IntPtr(n + 2), sb2);
                if (sb2.Length > 0) return sb2.ToString();
            }
        } catch {}
        return "";
    }

    public static string GetCls(IntPtr h) {
        if (h == IntPtr.Zero) return "";
        var sb = new StringBuilder(256);
        GetClassName(h, sb, 256);
        return sb.ToString();
    }

    public static string GetOnlyAccValue(IntPtr h) {
        if (h == IntPtr.Zero) return "";
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        object o;
        if (AccessibleObjectFromWindow(h, 0xFFFFFFFC, ref iid, out o) == 0 && o != null) {
            var a = (Accessibility.IAccessible)o;
            try { return (a.get_accValue(0) ?? "").Trim(); } catch {}
        }
        return "";
    }

    public static string GetAccValue(IntPtr h) {
        if (h == IntPtr.Zero) return "";
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        object o;
        if (AccessibleObjectFromWindow(h, 0xFFFFFFFC, ref iid, out o) == 0 && o != null) {
            var a = (Accessibility.IAccessible)o;
            try {
                string v = a.get_accValue(0);
                if (!string.IsNullOrEmpty(v)) return v;
            } catch {}
            try {
                string n = a.get_accName(0);
                if (!string.IsNullOrEmpty(n)) return n;
            } catch {}
        }
        return GetText(h);
    }

    public static string ReadFieldSmart(IntPtr containerOrEdit, string placeholderToIgnore) {
        if (containerOrEdit == IntPtr.Zero) return "";
        string t = GetOnlyAccValue(containerOrEdit).Trim();
        if (string.IsNullOrEmpty(t)) t = GetText(containerOrEdit).Trim();
        if (string.IsNullOrEmpty(t)) {
            EnumChildWindows(containerOrEdit, (ch, cl) => {
                if (GetCls(ch).IndexOf("EDIT", StringComparison.OrdinalIgnoreCase) >= 0) {
                    string ct = GetText(ch).Trim();
                    if (!string.IsNullOrEmpty(ct)) { t = ct; return false; }
                }
                return true;
            }, IntPtr.Zero);
        }
        if (string.IsNullOrEmpty(t)) {
            Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
            object o;
            if (AccessibleObjectFromWindow(containerOrEdit, 0xFFFFFFFC, ref iid, out o) == 0 && o != null) {
                var a = (Accessibility.IAccessible)o;
                try { t = (a.get_accValue(0) ?? "").Trim(); } catch {}
            }
        }
        if (!string.IsNullOrEmpty(placeholderToIgnore) && t.Equals(placeholderToIgnore, StringComparison.OrdinalIgnoreCase)) {
            return "";
        }
        return t;
    }

    public static bool IsChecked(IntPtr chkHwnd) {
        if (chkHwnd == IntPtr.Zero) return false;
        object obj;
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        if (AccessibleObjectFromWindow(chkHwnd, 0xFFFFFFFC, ref iid, out obj) == 0 && obj != null) {
            try {
                var acc = (Accessibility.IAccessible)obj;
                if (Convert.ToInt32(acc.get_accRole(0)) == 0x2C)
                    return (Convert.ToInt32(acc.get_accState(0)) & 0x10) != 0;
            } catch { }
        }
        IntPtr res = SendMessage(chkHwnd, BM_GETCHECK, IntPtr.Zero, IntPtr.Zero);
        return res.ToInt32() == 1;
    }

    public static bool SetChecked(IntPtr hwnd, bool target) {
        if (hwnd == IntPtr.Zero) return false;
        if (IsChecked(hwnd) != target) { ClickCenter(hwnd); Thread.Sleep(150); }
        return IsChecked(hwnd) == target;
    }

    public static void ForceFg(IntPtr hwnd) {
        if (hwnd == IntPtr.Zero) return;
        if (IsIconic(hwnd)) { ShowWindow(hwnd, 9); Thread.Sleep(350); }
        keybd_event(0x12, 0, 0, UIntPtr.Zero);
        keybd_event(0x12, 0, 2, UIntPtr.Zero);
        IntPtr fg = GetForegroundWindow();
        uint dummy; uint fgT = fg != IntPtr.Zero ? GetWindowThreadProcessId(fg, out dummy) : 0;
        uint curT = GetCurrentThreadId();
        bool att = false;
        try {
            if (fgT != 0 && fgT != curT) att = AttachThreadInput(fgT, curT, true);
            BringWindowToTop(hwnd);
            SetForegroundWindow(hwnd);
        } finally { if (att) AttachThreadInput(fgT, curT, false); }
        Thread.Sleep(150);
    }

    public static void ClickAt(int x, int y) {
        SetCursorPos(x, y);
        Thread.Sleep(45);
        mouse_event(0x0002, 0, 0, 0, UIntPtr.Zero);
        Thread.Sleep(35);
        mouse_event(0x0004, 0, 0, 0, UIntPtr.Zero);
    }

    public static void DoubleClickAt(int x, int y) {
        ClickAt(x, y);
        Thread.Sleep(65);
        mouse_event(0x0002, 0, 0, 0, UIntPtr.Zero);
        Thread.Sleep(35);
        mouse_event(0x0004, 0, 0, 0, UIntPtr.Zero);
    }

    public static void ClickCenter(IntPtr h) {
        if (h == IntPtr.Zero) return;
        RECT r; GetWindowRect(h, out r);
        ClickAt((r.L + r.R) / 2, (r.T + r.B) / 2);
    }

    public static void SendUnicodeString(string text) {
        if (string.IsNullOrEmpty(text)) return;
        var inputs = new List<INPUT>(text.Length * 2);
        foreach (char ch in text) {
            if (ch == '\r') continue;
            if (ch == '\n') {
                var kd = new INPUT { type = INPUT_KEYBOARD };
                kd.U.ki.wVk = 0x0D;
                var ku = new INPUT { type = INPUT_KEYBOARD };
                ku.U.ki.wVk = 0x0D; ku.U.ki.dwFlags = KEYEVENTF_KEYUP;
                inputs.Add(kd); inputs.Add(ku);
                continue;
            }
            var down = new INPUT { type = INPUT_KEYBOARD };
            down.U.ki.wVk = 0; down.U.ki.wScan = (ushort)ch; down.U.ki.dwFlags = KEYEVENTF_UNICODE;
            var up = new INPUT { type = INPUT_KEYBOARD };
            up.U.ki.wVk = 0; up.U.ki.wScan = (ushort)ch; up.U.ki.dwFlags = KEYEVENTF_UNICODE | KEYEVENTF_KEYUP;
            inputs.Add(down);
            inputs.Add(up);
        }
        if (inputs.Count > 0) {
            SendInput((uint)inputs.Count, inputs.ToArray(), Marshal.SizeOf(typeof(INPUT)));
            Thread.Sleep(80);
        }
    }

    public static void FocusAndType(IntPtr topWin, IntPtr targetEdit, string value, bool pressTabAfter) {
        if (targetEdit == IntPtr.Zero || !IsWindowEnabled(targetEdit)) return;
        ForceFg(topWin);
        RECT r; GetWindowRect(targetEdit, out r);
        int clickY = Math.Min(r.T + 14, (r.T + r.B) / 2);
        ClickAt(r.L + Math.Min(25, Math.Max(6, (r.R - r.L) / 4)), clickY);
        Thread.Sleep(85);
        System.Windows.Forms.SendKeys.SendWait("^a{BS}");
        Thread.Sleep(55);
        if (!string.IsNullOrEmpty(value)) {
            SendUnicodeString(value);
            Thread.Sleep(75);
        }
        if (pressTabAfter) {
            System.Windows.Forms.SendKeys.SendWait("{TAB}");
            Thread.Sleep(150);
        }
    }

    public static void SetEditDirectOrType(IntPtr topWin, IntPtr targetEdit, string value) {
        if (targetEdit == IntPtr.Zero) return;
        SendMessage(targetEdit, WM_SETTEXT, IntPtr.Zero, value ?? "");
        Thread.Sleep(40);
        if (GetText(targetEdit).Trim() != (value ?? "").Trim()) {
            FocusAndType(topWin, targetEdit, value ?? "", false);
        }
    }

    public static IntPtr FindMainWindow(int pid) {
        IntPtr best = IntPtr.Zero;
        EnumWindows((h, l) => {
            uint wpid = 0; GetWindowThreadProcessId(h, out wpid);
            if ((int)wpid != pid || !IsWindowVisible(h)) return true;
            if (GetText(h).IndexOf("SEP -", StringComparison.OrdinalIgnoreCase) >= 0) { best = h; return false; }
            return true;
        }, IntPtr.Zero);
        return best;
    }

    public static List<IntPtr> GetTopWindows(int targetPid) {
        var list = new List<IntPtr>();
        EnumWindows((h, l) => {
            uint pid = 0; GetWindowThreadProcessId(h, out pid);
            if ((int)pid == targetPid && IsWindowVisible(h)) {
                RECT r; GetWindowRect(h, out r);
                if ((r.R - r.L) > 80 && (r.B - r.T) > 60) list.Add(h);
            }
            return true;
        }, IntPtr.Zero);
        return list;
    }

    public static IntPtr FindModalByTitle(int pid, IntPtr mainHwnd, string titlePart) {
        foreach (var w in GetTopWindows(pid)) {
            if (w == mainHwnd) continue;
            string t = GetText(w);
            if (t.IndexOf(titlePart, StringComparison.OrdinalIgnoreCase) >= 0) return w;
        }
        return IntPtr.Zero;
    }

    public static void DismissInfoDialogs(int pid, IntPtr mainHwnd, string keepTitlePart) {
        for (int pass = 0; pass < 3; pass++) {
            bool closedAny = false;
            foreach (var w in GetTopWindows(pid)) {
                if (w == mainHwnd) continue;
                string t = GetText(w).Trim();
                if (t.StartsWith("SEP -", StringComparison.OrdinalIgnoreCase)) continue;
                if (!string.IsNullOrEmpty(keepTitlePart) && t.IndexOf(keepTitlePart, StringComparison.OrdinalIgnoreCase) >= 0) continue;
                RECT r; GetWindowRect(w, out r);
                int width = r.R - r.L, height = r.B - r.T;
                if (width <= 1050 && height <= 680) {
                    IntPtr btnClose = IntPtr.Zero;
                    IntPtr btnOk = IntPtr.Zero;
                    EnumChildWindows(w, (ch, cl) => {
                        if (!IsWindowVisible(ch)) return true;
                        string bt = GetText(ch).Trim();
                        if (string.IsNullOrEmpty(bt) || bt.Length > 24) return true;
                        string norm = bt.Replace("&", "").Trim();
                        if (norm.Equals("Đóng", StringComparison.OrdinalIgnoreCase) || norm.Equals("Close", StringComparison.OrdinalIgnoreCase) ||
                            norm.Equals("Hủy", StringComparison.OrdinalIgnoreCase) || norm.Equals("Cancel", StringComparison.OrdinalIgnoreCase) ||
                            norm.Equals("Không", StringComparison.OrdinalIgnoreCase) || norm.Equals("No", StringComparison.OrdinalIgnoreCase)) {
                            btnClose = ch;
                        } else if (norm.Equals("OK", StringComparison.OrdinalIgnoreCase) || norm.Equals("Đồng ý", StringComparison.OrdinalIgnoreCase)) {
                            btnOk = ch;
                        }
                        return true;
                    }, IntPtr.Zero);
                    ForceFg(w);
                    if (btnOk != IntPtr.Zero) ClickCenter(btnOk);
                    else if (btnClose != IntPtr.Zero) ClickCenter(btnClose);
                    else PostMessage(w, 0x0010, IntPtr.Zero, IntPtr.Zero);
                    Thread.Sleep(180);
                    if (IsWindowVisible(w)) {
                        PostMessage(w, 0x0010, IntPtr.Zero, IntPtr.Zero);
                        Thread.Sleep(150);
                    }
                    closedAny = true;
                }
            }
            if (!closedAny) break;
        }
        ForceFg(mainHwnd);
    }

    public static void DismissBlockingPopups(int pid, IntPtr mainHwnd, string keepTitlePart) {
        DismissInfoDialogs(pid, mainHwnd, keepTitlePart);
        // Also close any larger leftover SEP modal/child windows (e.g., Hóa đơn bán lẻ, Phiếu giao hàng) blocking lookup
        for (int pass = 0; pass < 2; pass++) {
            bool closedAny = false;
            foreach (var w in GetTopWindows(pid)) {
                if (w == mainHwnd) continue;
                string t = GetText(w).Trim();
                if (t.StartsWith("SEP -", StringComparison.OrdinalIgnoreCase)) continue;
                if (!string.IsNullOrEmpty(keepTitlePart) && t.IndexOf(keepTitlePart, StringComparison.OrdinalIgnoreCase) >= 0) continue;
                PostMessage(w, 0x0010, IntPtr.Zero, IntPtr.Zero);
                Thread.Sleep(200);
                closedAny = true;
            }
            if (!closedAny) break;
        }
        ForceFg(mainHwnd);
    }

    static Accessibility.IAccessible FindTabAcc(Accessibility.IAccessible a, string targetName, bool exact, int depth) {
        if (a == null || depth > 3) return null;
        string nm = ""; int role = 0;
        try { nm = (a.get_accName(0) ?? "").Trim(); } catch {}
        try { role = Convert.ToInt32(a.get_accRole(0)); } catch {}
        if (role == 37) {
            if (exact && nm.Equals(targetName, StringComparison.OrdinalIgnoreCase)) return a;
            if (!exact && nm.StartsWith(targetName, StringComparison.OrdinalIgnoreCase)) return a;
        }
        int cc = 0; try { cc = a.accChildCount; } catch {}
        if (cc <= 0) return null;
        var k = new object[Math.Min(cc, 35)]; int g = 0;
        if (AccessibleChildren(a, 0, k.Length, k, out g) == 0) {
            for (int i = 0; i < g; i++) {
                var f = FindTabAcc(k[i] as Accessibility.IAccessible, targetName, exact, depth + 1);
                if (f != null) return f;
            }
        }
        return null;
    }

    public static bool HasOpenTab(IntPtr mainHwnd, string tabName, bool exact) {
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        bool found = false;
        EnumChildWindows(mainHwnd, (h, l) => {
            if (!IsWindowVisible(h) || found) return true;
            RECT r; GetWindowRect(h, out r);
            if ((r.B - r.T) <= 55 && (r.R - r.L) >= 200) {
                object o;
                if (AccessibleObjectFromWindow(h, 0xFFFFFFFC, ref iid, out o) == 0 && o != null) {
                    if (FindTabAcc(o as Accessibility.IAccessible, tabName, exact, 0) != null) {
                        found = true; return false;
                    }
                }
            }
            return true;
        }, IntPtr.Zero);
        return found;
    }

    public static bool ActivateTab(IntPtr mainHwnd, string tabName, bool exact) {
        ForceFg(mainHwnd);
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        bool ok = false;
        EnumChildWindows(mainHwnd, (h, l) => {
            if (!IsWindowVisible(h) || ok) return true;
            RECT r; GetWindowRect(h, out r);
            if ((r.B - r.T) <= 55 && (r.R - r.L) >= 200) {
                object o;
                if (AccessibleObjectFromWindow(h, 0xFFFFFFFC, ref iid, out o) == 0 && o != null) {
                    var bar = (Accessibility.IAccessible)o;
                    int bx=0, by=0, bw=0, bh=0;
                    try { bar.accLocation(out bx, out by, out bw, out bh, 0); } catch {}
                    if (bw <= 0 || bh <= 0) return true;
                    var tab = FindTabAcc(bar, tabName, exact, 0);
                    if (tab != null) {
                        int tx=0, ty=0, tw=0, th=0;
                        try { tab.accLocation(out tx, out ty, out tw, out th, 0); } catch {}
                        if (tw > 0 && th > 0) {
                            int clickX = r.L + (int)Math.Round((double)(tx + tw / 2 - bx) * (r.R - r.L) / bw);
                            int clickY = r.T + (int)Math.Round((double)(ty + th / 2 - by) * (r.B - r.T) / bh);
                            ClickAt(clickX, clickY);
                            Thread.Sleep(500);
                            ok = true;
                            return false;
                        }
                    }
                }
            }
            return true;
        }, IntPtr.Zero);
        return ok;
    }

    public static bool OpenFromNavBar(IntPtr mainHwnd, string navGroup, string sectionHeader, string itemName) {
        ForceFg(mainHwnd);
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        EnumChildWindows(mainHwnd, (h, l) => {
            if (!IsWindowVisible(h)) return true;
            if (GetText(h) == "navBar") {
                object o;
                if (AccessibleObjectFromWindow(h, 0xFFFFFFFC, ref iid, out o) == 0 && o != null) {
                    var a = (Accessibility.IAccessible)o; int n = a.accChildCount; var k = new object[n]; int g = 0;
                    AccessibleChildren(a, 0, n, k, out g);
                    for (int i = 0; i < g; i++) {
                        var ka = k[i] as Accessibility.IAccessible;
                        if (ka != null && (ka.get_accName(0) ?? "").Equals(navGroup, StringComparison.OrdinalIgnoreCase)) {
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

        RECT mr; GetWindowRect(mainHwnd, out mr);
        for (int attempt = 0; attempt < 2; attempt++) {
            bool clicked = false;
            EnumChildWindows(mainHwnd, (h, l) => {
                if (!IsWindowVisible(h) || clicked) return true;
                RECT r; GetWindowRect(h, out r);
                if ((r.L - mr.L) < 250 && (r.R - r.L) <= 260 && (r.B - r.T) >= 24) {
                    object o;
                    if (AccessibleObjectFromWindow(h, 0xFFFFFFFC, ref iid, out o) == 0 && o != null) {
                        var a = (Accessibility.IAccessible)o;
                        int cc = 0; try { cc = a.accChildCount; } catch {}
                        if (cc >= 1 && cc <= 20) {
                            var k = new object[cc]; int g = 0;
                            if (AccessibleChildren(a, 0, cc, k, out g) == 0) {
                                for (int i = 0; i < g; i++) {
                                    var ka = k[i] as Accessibility.IAccessible;
                                    if (ka != null && (ka.get_accName(0) ?? "").Trim().Equals(itemName, StringComparison.OrdinalIgnoreCase)) {
                                        int rowH = (r.B - r.T) / Math.Max(1, g);
                                        ClickAt(r.L + 80, r.T + (i * rowH) + (rowH / 2));
                                        clicked = true;
                                        return false;
                                    }
                                }
                            }
                        }
                    }
                }
                return true;
            }, IntPtr.Zero);

            if (clicked) {
                for (int w = 0; w < 10; w++) {
                    Thread.Sleep(400);
                    if (HasOpenTab(mainHwnd, itemName, true)) return true;
                }
            }

            if (!string.IsNullOrEmpty(sectionHeader)) {
                EnumChildWindows(mainHwnd, (h, l) => {
                    if (!IsWindowVisible(h)) return true;
                    RECT r; GetWindowRect(h, out r);
                    if ((r.L - mr.L) < 250 && GetText(h).Trim().Equals(sectionHeader, StringComparison.OrdinalIgnoreCase)) {
                        ClickAt(r.L + 80, r.T + 16);
                        Thread.Sleep(400);
                        return false;
                    }
                    return true;
                }, IntPtr.Zero);
            }
        }
        return HasOpenTab(mainHwnd, itemName, true);
    }

    public static bool ClickCmd(IntPtr winHwnd, string name) {
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        IntPtr cmdBar = IntPtr.Zero;
        EnumChildWindows(winHwnd, (h, l) => {
            if (GetText(h) == "Commands Bar") { cmdBar = h; return false; }
            return true;
        }, IntPtr.Zero);
        if (cmdBar == IntPtr.Zero) return false;
        object o;
        if (AccessibleObjectFromWindow(cmdBar, 0xFFFFFFFC, ref iid, out o) == 0 && o != null) {
            var a = (Accessibility.IAccessible)o; int n = a.accChildCount; var k = new object[n]; int g = 0;
            AccessibleChildren(a, 0, n, k, out g);
            for (int i = 0; i < g; i++) {
                var ka = k[i] as Accessibility.IAccessible;
                if (ka != null && (ka.get_accName(0) ?? "").Equals(name, StringComparison.OrdinalIgnoreCase)) {
                    int st = 0; try { st = Convert.ToInt32(ka.get_accState(0)); } catch {}
                    if ((st & 0x1) != 0) return false;
                    ka.accDoDefaultAction(0);
                    return true;
                }
            }
        }
        return false;
    }

    public static IntPtr FindLabel(IntPtr root, string labelText, int nth = 0) {
        var matches = new List<KeyValuePair<int, IntPtr>>();
        RECT rr; GetWindowRect(root, out rr);
        EnumChildWindows(root, (h, l) => {
            if (!IsWindowVisible(h)) return true;
            RECT r; GetWindowRect(h, out r);
            if (root != IntPtr.Zero && (r.R - rr.L) < 230 && (rr.R - rr.L) > 1100) return true;
            string cls = GetCls(h);
            if (cls.IndexOf("STATIC", StringComparison.OrdinalIgnoreCase) < 0 && cls.IndexOf("BUTTON", StringComparison.OrdinalIgnoreCase) < 0) return true;
            if (GetText(h).Trim().Equals(labelText, StringComparison.OrdinalIgnoreCase)) {
                matches.Add(new KeyValuePair<int, IntPtr>(r.T * 5000 + r.L, h));
            }
            return true;
        }, IntPtr.Zero);
        matches.Sort((a, b) => a.Key.CompareTo(b.Key));
        return (nth >= 0 && nth < matches.Count) ? matches[nth].Value : IntPtr.Zero;
    }

    public static IntPtr FindControlRightOf(IntPtr root, IntPtr lblHwnd, string clsFilter, int maxDx = 150, int maxDy = 35) {
        if (lblHwnd == IntPtr.Zero) return IntPtr.Zero;
        RECT lr; GetWindowRect(lblHwnd, out lr);
        int midY = (lr.T + lr.B) / 2;
        int bestScore = 999999;
        IntPtr best = IntPtr.Zero;
        EnumChildWindows(root, (h, l) => {
            if (!IsWindowVisible(h) || h == lblHwnd) return true;
            string cls = GetCls(h);
            if (!string.IsNullOrEmpty(clsFilter) && cls.IndexOf(clsFilter, StringComparison.OrdinalIgnoreCase) < 0) return true;
            if (cls.IndexOf("STATIC", StringComparison.OrdinalIgnoreCase) >= 0) return true;
            RECT r; GetWindowRect(h, out r);
            if ((r.R - r.L) < 40 || (r.B - r.T) < 14) return true;
            int dyCenter = Math.Abs(((r.T + r.B) / 2) - midY);
            int dyTop = Math.Abs(r.T - lr.T);
            int dy = Math.Min(dyCenter, dyTop);
            if (dy <= Math.Min(maxDy, 18) && r.L >= lr.R - 12 && (r.L - lr.R) <= maxDx) {
                int score = Math.Max(0, r.L - lr.R) + dy * 3;
                if (score < bestScore) { bestScore = score; best = h; }
            }
            return true;
        }, IntPtr.Zero);
        return best;
    }

    public static IntPtr FindInputByLabel(IntPtr root, string labelText, string clsFilter, int nth = 0) {
        IntPtr lbl = FindLabel(root, labelText, nth);
        IntPtr field = FindControlRightOf(root, lbl, clsFilter);
        // Read-only DevExpress editors may expose only their container, no EDIT child.
        if (field == IntPtr.Zero && clsFilter == "EDIT") field = FindControlRightOf(root, lbl, "Window.b");
        return field;
    }

    public static IntPtr FindButtonByText(IntPtr root, string btnText) {
        IntPtr found = IntPtr.Zero;
        EnumChildWindows(root, (h, l) => {
            if (!IsWindowVisible(h)) return true;
            if (GetCls(h).IndexOf("BUTTON", StringComparison.OrdinalIgnoreCase) >= 0 &&
                GetText(h).Trim().Equals(btnText, StringComparison.OrdinalIgnoreCase)) {
                found = h; return false;
            }
            return true;
        }, IntPtr.Zero);
        return found;
    }

    public static void SetDatePicker(IntPtr topWin, IntPtr pickerHwnd, DateTime dt) {
        if (pickerHwnd == IntPtr.Zero) return;
        string target = dt.ToString("dd/MM/yyyy");
        string cur = GetAccValue(pickerHwnd).Trim();
        if (cur == target) return;
        ForceFg(topWin);
        RECT r; GetWindowRect(pickerHwnd, out r);
        ClickAt(r.L + 14, (r.T + r.B) / 2);
        Thread.Sleep(110);
        System.Windows.Forms.SendKeys.SendWait(dt.ToString("dd") + "{RIGHT}" + dt.ToString("MM") + "{RIGHT}" + dt.ToString("yyyy"));
        Thread.Sleep(160);
    }

    public static bool SetAppointmentPicker(IntPtr topWin, IntPtr pickerHwnd, DateTime dt) {
        if (pickerHwnd == IntPtr.Zero || !IsWindowEnabled(pickerHwnd)) return false;
        ForceFg(topWin);
        RECT r; GetWindowRect(pickerHwnd, out r);
        ClickAt(r.L + 14, (r.T + r.B) / 2);
        Thread.Sleep(110);
        System.Windows.Forms.SendKeys.SendWait(dt.ToString("dd") + "{RIGHT}" + dt.ToString("MM") + "{RIGHT}" + dt.ToString("yyyy") + "{RIGHT}" + dt.ToString("HH") + "{RIGHT}" + dt.ToString("mm") + "{TAB}");
        Thread.Sleep(200);
        DateTime actual;
        return DateTime.TryParseExact(GetOnlyAccValue(pickerHwnd).Trim(),
            new string[] { "dd/MM/yyyy HH:mm", "dd/MM/yyyy H:mm", "dd/MM/yy HH:mm" },
            System.Globalization.CultureInfo.InvariantCulture,
            System.Globalization.DateTimeStyles.None, out actual) && actual == dt;
    }

    public static IntPtr FindGridWithHeader(IntPtr root, string mustContainHeader) {
        IntPtr found = IntPtr.Zero;
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        EnumChildWindows(root, (h, l) => {
            if (!IsWindowVisible(h) || found != IntPtr.Zero) return true;
            RECT r; GetWindowRect(h, out r);
            if ((r.R - r.L) < 250 || (r.B - r.T) < 100) return true;
            object o;
            if (AccessibleObjectFromWindow(h, 0xFFFFFFFC, ref iid, out o) == 0 && o != null) {
                var a = (Accessibility.IAccessible)o;
                int n = 0; try { n = a.accChildCount; } catch {}
                if (n >= 2 && n <= 20) {
                    var k = new object[n]; int g = 0;
                    if (AccessibleChildren(a, 0, n, k, out g) == 0) {
                        for (int i = 0; i < g; i++) {
                            var ka = k[i] as Accessibility.IAccessible;
                            if (ka == null) continue;
                            string nm = ""; try { nm = ka.get_accName(0) ?? ""; } catch {}
                            if (nm == "Vùng Tiêu đề đầu") {
                                if (string.IsNullOrEmpty(mustContainHeader)) { found = h; return false; }
                                int hc = 0; try { hc = ka.accChildCount; } catch {}
                                var hk = new object[hc]; int hg = 0;
                                AccessibleChildren(ka, 0, hc, hk, out hg);
                                for (int c = 0; c < hg; c++) {
                                    var ca = hk[c] as Accessibility.IAccessible;
                                    string cn = ""; try { cn = ca != null ? (ca.get_accName(0) ?? "") : ""; } catch {}
                                    if (cn.Equals(mustContainHeader, StringComparison.OrdinalIgnoreCase)) {
                                        found = h; return false;
                                    }
                                }
                            }
                        }
                    }
                }
            }
            return true;
        }, IntPtr.Zero);
        return found;
    }

    public class GridReadResult {
        public string[] Headers = new string[0];
        public List<string[]> Rows = new List<string[]>();
    }

    public static GridReadResult ReadGridAll(IntPtr gridHwnd, int maxRows = 60) {
        var res = new GridReadResult();
        if (gridHwnd == IntPtr.Zero) return res;
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        object obj;
        if (AccessibleObjectFromWindow(gridHwnd, 0xFFFFFFFC, ref iid, out obj) != 0 || obj == null) return res;
        var acc = (Accessibility.IAccessible)obj;
        int n = 0; try { n = acc.accChildCount; } catch {}
        if (n <= 0) return res;
        var kids = new object[n]; int got = 0;
        AccessibleChildren(acc, 0, n, kids, out got);

        Accessibility.IAccessible dataAcc = null;
        string[] headers = new string[0];
        for (int i = 0; i < got; i++) {
            var ka = kids[i] as Accessibility.IAccessible;
            if (ka == null) continue;
            string nm = ""; try { nm = ka.get_accName(0) ?? ""; } catch {}
            if (nm == "Vùng Tiêu đề đầu") {
                int hc = 0; try { hc = ka.accChildCount; } catch {}
                var hk = new object[hc]; int hg = 0;
                AccessibleChildren(ka, 0, hc, hk, out hg);
                headers = new string[hg];
                for (int c = 0; c < hg; c++) {
                    var ca = hk[c] as Accessibility.IAccessible;
                    try { headers[c] = ca != null ? (ca.get_accName(0) ?? "").Trim() : ""; } catch { headers[c] = ""; }
                }
            } else if (nm == "Vùng Dữ liệu") {
                dataAcc = ka;
            }
        }
        res.Headers = headers;
        if (dataAcc == null) return res;
        int rc = 0; try { rc = dataAcc.accChildCount; } catch {}
        int take = Math.Min(rc, maxRows);
        if (take <= 0) return res;
        var rk = new object[take]; int rgot = 0;
        AccessibleChildren(dataAcc, 0, take, rk, out rgot);

        // Derive exact visual column order directly from Row 0 cell accNames ("<Caption> row0")
        if (rgot > 0 && rk[0] is Accessibility.IAccessible) {
            var r0 = (Accessibility.IAccessible)rk[0];
            int cc0 = 0; try { cc0 = r0.accChildCount; } catch {}
            if (cc0 > 0) {
                var ck0 = new object[cc0]; int cg0 = 0;
                if (AccessibleChildren(r0, 0, cc0, ck0, out cg0) == 0 && cg0 > 0) {
                    var visualHdrs = new string[cg0];
                    bool anyNamed = false;
                    for (int c = 0; c < cg0; c++) {
                        var ca = ck0[c] as Accessibility.IAccessible;
                        string cn = "";
                        if (ca != null) {
                            try { cn = (ca.get_accName(0) ?? "").Trim(); } catch {}
                            cn = System.Text.RegularExpressions.Regex.Replace(cn, @"\s+(row|dòng)\s*\d+$", "", System.Text.RegularExpressions.RegexOptions.IgnoreCase).Trim();
                            if (cn.Length > 0) anyNamed = true;
                        }
                        visualHdrs[c] = cn;
                    }
                    if (anyNamed) { headers = visualHdrs; res.Headers = headers; }
                }
            }
        }

        int expectedCols = headers.Length;

        for (int r = 0; r < rgot; r++) {
            var ra = rk[r] as Accessibility.IAccessible;
            if (ra == null) continue;
            string[] vals = null;
            if (expectedCols > 0) {
                string rowStr = ""; try { rowStr = ra.get_accValue(0) ?? ""; } catch {}
                if (rowStr.Length > 0) {
                    var parts = rowStr.Split(';');
                    if (parts.Length == expectedCols) {
                        vals = new string[expectedCols];
                        for (int c = 0; c < expectedCols; c++) vals[c] = parts[c].Trim();
                    }
                }
            }
            if (vals == null) {
                int cc = 0; try { cc = ra.accChildCount; } catch {}
                var ck = new object[Math.Max(1, cc)]; int cgot = 0;
                if (cc > 0) AccessibleChildren(ra, 0, cc, ck, out cgot);
                int len = Math.Max(cgot, expectedCols);
                vals = new string[len];
                for (int c = 0; c < len; c++) {
                    string v = "";
                    if (c < cgot && ck[c] != null) {
                        var ca = ck[c] as Accessibility.IAccessible;
                        if (ca != null) { try { v = (ca.get_accValue(0) ?? "").Trim(); } catch {} }
                    }
                    vals[c] = v;
                }
            }
            res.Rows.Add(vals);
        }
        return res;
    }

    // Reveal only the verified purchase row's phone. MSAA bounds are physical at
    // 175% DPI; scale through the grid's accessible rectangle before clicking.
    public static bool RevealGridPhoneCell(IntPtr topWin, IntPtr gridHwnd, int rowIndex, int phoneColIndex) {
        if (topWin == IntPtr.Zero || gridHwnd == IntPtr.Zero || rowIndex < 0 || phoneColIndex < 0) return false;
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        object obj;
        if (AccessibleObjectFromWindow(gridHwnd, 0xFFFFFFFC, ref iid, out obj) != 0 || obj == null) return false;
        var acc = (Accessibility.IAccessible)obj;
        int gx=0, gy=0, gw=0, gh=0;
        try { acc.accLocation(out gx, out gy, out gw, out gh, 0); } catch {}
        if (gw <= 0 || gh <= 0) return false;
        int n=0; try { n=acc.accChildCount; } catch {}
        if (n <= 0) return false;
        var kids = new object[n]; int got=0;
        if (AccessibleChildren(acc, 0, n, kids, out got) != 0) return false;
        Accessibility.IAccessible dataAcc = null;
        for (int i=0; i<got; i++) {
            var child = kids[i] as Accessibility.IAccessible;
            if (child == null) continue;
            string name=""; try { name=child.get_accName(0) ?? ""; } catch {}
            if (name == "Vùng Dữ liệu") { dataAcc=child; break; }
        }
        if (dataAcc == null || rowIndex >= dataAcc.accChildCount) return false;
        var rows = new object[rowIndex + 1]; int rowCount=0;
        if (AccessibleChildren(dataAcc, 0, rowIndex + 1, rows, out rowCount) != 0 || rowIndex >= rowCount) return false;
        var row = rows[rowIndex] as Accessibility.IAccessible;
        if (row == null) return false;
        int cc=0; try { cc=row.accChildCount; } catch {}
        if (phoneColIndex >= cc) return false;
        var cells = new object[cc]; int cellCount=0;
        if (AccessibleChildren(row, 0, cc, cells, out cellCount) != 0 || phoneColIndex >= cellCount) return false;
        var cell = cells[phoneColIndex] as Accessibility.IAccessible;
        if (cell == null) return false;
        string before=""; try { before=(cell.get_accValue(0) ?? "").Trim(); } catch {}
        if (System.Text.RegularExpressions.Regex.IsMatch(before, @"^0[35789]\d{8}$")) return true;
        if (before.Length == 0 || before.IndexOf('*') < 0) return false;
        int cx=0, cy=0, cw=0, ch=0;
        try { cell.accLocation(out cx, out cy, out cw, out ch, 0); } catch {}
        if (cw <= 0 || ch <= 0) return false;
        RECT gr; GetWindowRect(gridHwnd, out gr);
        int clickX = gr.L + (int)Math.Round((double)(cx + cw * 0.94 - gx) * (gr.R - gr.L) / gw);
        int clickY = gr.T + (int)Math.Round((double)(cy + ch * 0.5 - gy) * (gr.B - gr.T) / gh);
        ForceFg(topWin);
        ClickAt(clickX, clickY);
        Thread.Sleep(250);
        string after=""; try { after=(cell.get_accValue(0) ?? "").Trim(); } catch {}
        return System.Text.RegularExpressions.Regex.IsMatch(after, @"^0[35789]\d{8}$");
    }
    public static bool ClickGridRow(IntPtr topWin, IntPtr gridHwnd, int rowIndex, bool doubleClick, bool forceForeground = true) {
        if (gridHwnd == IntPtr.Zero || rowIndex < 0) return false;
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        object obj;
        if (AccessibleObjectFromWindow(gridHwnd, 0xFFFFFFFC, ref iid, out obj) != 0 || obj == null) return false;
        var acc = (Accessibility.IAccessible)obj;
        RECT gr; GetWindowRect(gridHwnd, out gr);
        int gx=0, gy=0, gw=0, gh=0;
        try { acc.accLocation(out gx, out gy, out gw, out gh, 0); } catch {}
        if (gw <= 0 || gh <= 0) return false;

        int n = acc.accChildCount; var kids = new object[n]; int got = 0;
        AccessibleChildren(acc, 0, n, kids, out got);
        for (int i = 0; i < got; i++) {
            var ka = kids[i] as Accessibility.IAccessible;
            if (ka == null) continue;
            string nm = ""; try { nm = ka.get_accName(0) ?? ""; } catch {}
            if (nm == "Vùng Dữ liệu") {
                int rc = ka.accChildCount;
                if (rowIndex >= rc) return false;
                var rk = new object[rowIndex + 1]; int rgot = 0;
                AccessibleChildren(ka, 0, rowIndex + 1, rk, out rgot);
                var ra = rk[rowIndex] as Accessibility.IAccessible;
                if (ra == null) return false;
                int rx=0, ry=0, rw=0, rh=0;
                try { ra.accLocation(out rx, out ry, out rw, out rh, 0); } catch {}
                if (rw <= 0 || rh <= 0) return false;
                int clickX = gr.L + (int)Math.Round((double)(rx + Math.Min(100, rw / 3) - gx) * (gr.R - gr.L) / gw);
                int clickY = gr.T + (int)Math.Round((double)(ry + rh / 2 - gy) * (gr.B - gr.T) / gh);
                // IMPORTANT: Do NOT call ForceFg (which sends ALT key) on open dropdown popups, because ALT dismisses the popup!
                if (forceForeground && topWin != IntPtr.Zero) ForceFg(topWin);
                if (doubleClick) DoubleClickAt(clickX, clickY);
                else ClickAt(clickX, clickY);
                Thread.Sleep(220);
                return true;
            }
        }
        return false;
    }

    public static void ClearGridSubSearchBox(IntPtr mainHwnd, IntPtr gridHwnd) {
        if (mainHwnd == IntPtr.Zero || gridHwnd == IntPtr.Zero) return;
        RECT gr; GetWindowRect(gridHwnd, out gr);
        IntPtr dirtyEdit = IntPtr.Zero;
        EnumChildWindows(mainHwnd, (ch, cl) => {
            if (!IsWindowVisible(ch)) return true;
            if (GetCls(ch).IndexOf("EDIT", StringComparison.OrdinalIgnoreCase) >= 0) {
                RECT cr; GetWindowRect(ch, out cr);
                if (cr.T >= (gr.T - 15) && cr.B <= (gr.T + 100)) {
                    string curTxt = GetText(ch).Trim();
                    if (!string.IsNullOrEmpty(curTxt) && !curTxt.Equals("Enter text to search...", StringComparison.OrdinalIgnoreCase)) {
                        dirtyEdit = ch;
                        return false;
                    }
                }
            }
            return true;
        }, IntPtr.Zero);
        if (dirtyEdit != IntPtr.Zero) {
            FocusAndType(mainHwnd, dirtyEdit, "", false);
            System.Windows.Forms.SendKeys.SendWait("{ENTER}");
            Thread.Sleep(220);
        }
    }

    public static bool SelectSearchLookUp(IntPtr mainHwnd, int pid, IntPtr lookUpHwnd, string searchKeyword) {
        if (lookUpHwnd == IntPtr.Zero || string.IsNullOrWhiteSpace(searchKeyword)) return false;
        ForceFg(mainHwnd);
        ClickCenter(lookUpHwnd);
        Thread.Sleep(350);

        IntPtr popup = IntPtr.Zero;
        foreach (var w in GetTopWindows(pid)) {
            if (w == mainHwnd) continue;
            string cls = GetCls(w);
            string ttl = GetText(w);
            if (string.IsNullOrEmpty(ttl) || cls.IndexOf("Window", StringComparison.OrdinalIgnoreCase) >= 0) {
                if (FindGridWithHeader(w, "") != IntPtr.Zero) { popup = w; break; }
            }
        }
        if (popup == IntPtr.Zero) {
            System.Windows.Forms.SendKeys.SendWait("%{DOWN}");
            Thread.Sleep(350);
            foreach (var w in GetTopWindows(pid)) {
                if (w != mainHwnd && FindGridWithHeader(w, "") != IntPtr.Zero) { popup = w; break; }
            }
        }
        if (popup == IntPtr.Zero) return false;

        IntPtr pGrid = FindGridWithHeader(popup, "");

        // Fast & exact path for short non-scrolling dropdowns (<= 10 rows, e.g. Loại dịch vụ 8 rows): single-click directly without ALT or typing!
        string kw = searchKeyword.Trim();
        string kwLow = kw.ToLowerInvariant();
        var initRes = ReadGridAll(pGrid, 15);
        if (initRes.Rows.Count > 0 && initRes.Rows.Count <= 10) {
            int directPick = -1;
            for (int i = 0; i < initRes.Rows.Count; i++) {
                foreach (var cell in initRes.Rows[i]) {
                    string cLow = (cell ?? "").Trim().ToLowerInvariant();
                    if (cLow == kwLow) { directPick = i; break; }
                }
                if (directPick >= 0) break;
            }
            if (directPick >= 0) {
                ClickGridRow(popup, pGrid, directPick, false, false);
                Thread.Sleep(220);
                if (IsWindowVisible(popup)) {
                    System.Windows.Forms.SendKeys.SendWait("{ESC}");
                    Thread.Sleep(120);
                }
                return true;
            }
        }

        IntPtr searchEdit = IntPtr.Zero;
        int bestTop = 999999;
        EnumChildWindows(popup, (ch, cl) => {
            if (!IsWindowVisible(ch)) return true;
            if (GetCls(ch).IndexOf("EDIT", StringComparison.OrdinalIgnoreCase) >= 0) {
                RECT r; GetWindowRect(ch, out r);
                if (r.T < bestTop) { bestTop = r.T; searchEdit = ch; }
            }
            return true;
        }, IntPtr.Zero);

        if (searchEdit != IntPtr.Zero) {
            RECT sr; GetWindowRect(searchEdit, out sr);
            ClickAt(sr.L + 20, (sr.T + sr.B) / 2);
            Thread.Sleep(75);
            System.Windows.Forms.SendKeys.SendWait("^a{BS}");
            Thread.Sleep(45);
            SendUnicodeString(kw);
            Thread.Sleep(75);
            System.Windows.Forms.SendKeys.SendWait("{ENTER}");
            Thread.Sleep(380);
        }

        pGrid = FindGridWithHeader(popup, "");
        var gRes = ReadGridAll(pGrid, 15);
        var rows = gRes.Rows;
        if (rows.Count > 0) {
            int pick = 0;
            int bestScore = -1;
            for (int i = 0; i < Math.Min(rows.Count, 8); i++) {
                int rowScore = 0;
                foreach (var cell in rows[i]) {
                    string cLow = (cell ?? "").Trim().ToLowerInvariant();
                    if (string.IsNullOrEmpty(cLow)) continue;
                    if (cLow == kwLow) { rowScore = Math.Max(rowScore, 1000); }
                    else if (cLow.StartsWith(kwLow)) { rowScore = Math.Max(rowScore, 600 - Math.Min(200, cLow.Length)); }
                    else if (cLow.Contains(kwLow)) { rowScore = Math.Max(rowScore, 250 - Math.Min(100, cLow.Length)); }
                }
                if (rowScore > bestScore) { bestScore = rowScore; pick = i; }
            }
            ClickGridRow(popup, pGrid, pick, false, false);
            Thread.Sleep(240);
            if (IsWindowVisible(popup)) {
                System.Windows.Forms.SendKeys.SendWait("{ESC}");
                Thread.Sleep(120);
            }
            return true;
        } else {
            System.Windows.Forms.SendKeys.SendWait("{ESC}");
            Thread.Sleep(120);
            return false;
        }
    }

    public static bool SelectRadioOption(IntPtr mainHwnd, IntPtr radioGroupHwnd, string targetName) {
        if (radioGroupHwnd == IntPtr.Zero || string.IsNullOrWhiteSpace(targetName)) return false;
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        object o;
        if (AccessibleObjectFromWindow(radioGroupHwnd, 0xFFFFFFFC, ref iid, out o) != 0 || o == null) return false;
        var acc = (Accessibility.IAccessible)o;
        RECT rr; GetWindowRect(radioGroupHwnd, out rr);
        int gx=0, gy=0, gw=0, gh=0;
        try { acc.accLocation(out gx, out gy, out gw, out gh, 0); } catch {}
        int n = 0; try { n = acc.accChildCount; } catch {}
        if (n <= 0) return false;
        var k = new object[n]; int g = 0;
        AccessibleChildren(acc, 0, n, k, out g);
        for (int i = 0; i < g; i++) {
            var ka = k[i] as Accessibility.IAccessible;
            if (ka == null) continue;
            string nm = ""; try { nm = (ka.get_accName(0) ?? "").Trim(); } catch {}
            if (nm.Equals(targetName, StringComparison.OrdinalIgnoreCase)) {
                try { ka.accDoDefaultAction(0); Thread.Sleep(120); } catch {}
                int st = 0; try { st = Convert.ToInt32(ka.get_accState(0)); } catch {}
                if ((st & 0x10) != 0) return true;

                int cx=0, cy=0, cw=0, ch=0;
                try { ka.accLocation(out cx, out cy, out cw, out ch, 0); } catch {}
                ForceFg(mainHwnd);
                if (cw > 0 && ch > 0 && gw > 0 && gh > 0) {
                    // Click left radio circle inside item (+14px from item left)
                    int clickX = rr.L + (int)Math.Round((double)(cx + Math.Min(16, cw / 4) - gx) * (rr.R - rr.L) / gw);
                    int clickY = rr.T + (int)Math.Round((double)(cy + ch / 2 - gy) * (rr.B - rr.T) / gh);
                    ClickAt(clickX, clickY);
                } else {
                    int segW = (rr.R - rr.L) / Math.Max(1, g);
                    ClickAt(rr.L + i * segW + 16, (rr.T + rr.B) / 2);
                }
                Thread.Sleep(180);
                return true;
            }
        }
        return false;
    }

    public static string GetSelectedRadioOption(IntPtr radioGroupHwnd) {
        if (radioGroupHwnd == IntPtr.Zero) return "";
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        object o;
        if (AccessibleObjectFromWindow(radioGroupHwnd, 0xFFFFFFFC, ref iid, out o) != 0 || o == null) return "";
        var acc = (Accessibility.IAccessible)o;
        int n = 0; try { n = acc.accChildCount; } catch {}
        if (n <= 0) return "";
        var k = new object[n]; int g = 0;
        AccessibleChildren(acc, 0, n, k, out g);
        for (int i = 0; i < g; i++) {
            var ka = k[i] as Accessibility.IAccessible;
            if (ka == null) continue;
            int st = 0; try { st = Convert.ToInt32(ka.get_accState(0)); } catch {}
            // STATE_SYSTEM_CHECKED = 0x10
            if ((st & 0x10) != 0) {
                try { return (ka.get_accName(0) ?? "").Trim(); } catch {}
            }
        }
        return "";
    }
}
"@

Add-Type -TypeDefinition $code -ReferencedAssemblies @('Accessibility.dll', 'System.Windows.Forms.dll')

function Normalize-Text([string]$s) {
  if ([string]::IsNullOrWhiteSpace($s)) { return '' }
  $norm = $s.Normalize([System.Text.NormalizationForm]::FormD)
  $sb = New-Object System.Text.StringBuilder
  foreach ($ch in $norm.ToCharArray()) {
    $cat = [System.Globalization.CharUnicodeInfo]::GetUnicodeCategory($ch)
    if ($cat -ne [System.Globalization.UnicodeCategory]::NonSpacingMark) {
      [void]$sb.Append($ch)
    }
  }
  return ($sb.ToString().Replace([char]0x0111, 'd').Replace([char]0x0110, 'D').ToLowerInvariant() -replace '\s+', ' ').Trim()
}

function Parse-VnDateSafe([string]$s) {
  if ([string]::IsNullOrWhiteSpace($s)) { return $null }
  $clean = ($s.Trim() -split '\s+')[0]
  foreach ($fmt in @('dd/MM/yyyy', 'dd/MM/yy', 'yyyy-MM-dd', 'd/M/yyyy')) {
    $dt = [datetime]::MinValue
    if ([datetime]::TryParseExact($clean, $fmt, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::None, [ref]$dt)) {
      return $dt
    }
  }
  return $null
}

function Test-IsAppleProduct([string]$prodText) {
  $n = Normalize-Text $prodText
  if (-not $n) { return $false }
  return ($n -match '\b(apple|iphone|ipad|macbook|imac|mac\s*mini|mac\s*studio|mac\s*pro|airpods|earpods|airtag|apple\s*watch|pencil|magic\s*(mouse|keyboard|trackpad)|beats)\b')
}

function Test-IsLaptopProduct([string]$prodText) {
  $n = Normalize-Text $prodText
  if (-not $n) { return $false }
  if (Test-IsServiceProduct $prodText) { return $false }
  if ($n -match '^(tui|balo|ba lo|de tan nhiet|gia do|ban phim|chuot|sac|cap|pin|ram|o cung|man hinh|mieng dan|bao da|op lung)\b') { return $false }
  return ($n -match '\b(laptop|macbook|notebook|ultrabook|vivobook|zenbook|thinkpad|ideapad|legion|loq|yoga|inspiron|vostro|xps|latitude|alienware|pavilion|victus|envy|probook|elitebook|omen|katana|cyborg|prestige|modern\s*1[45]|nitro|aspire|predator|swift|tuf\s*gaming|rog\s*(strix|zephyrus|flow)|lg\s*gram|surface\s*laptop)\b')
}

# A warranty/service line can have the very same invoice and S/N as its device.
function Test-IsServiceProduct([string]$name) {
  $n = (Normalize-Text $name) -replace '_', ' '
  return [string]::IsNullOrWhiteSpace($n) -or $n -match '(^|\s)(bao hanh\s*(1\s*doi\s*1|mo rong|roi|vip)|goi\s*(bao hanh|dich vu|cham soc)|phi\s*(dich vu|sua chua|van chuyen)|dich vu|care\+|applecare|samsung\s*care)' -or $n -match '^(bao hanh|ve sinh|cai dat|sua chua|gia han|bao hiem|thu ho)\b'
}

function Select-IntakePurchase($items, [string]$sn, [string]$bill, [string]$prod) {
  $candidates = @($items | Where-Object { -not (Test-IsServiceProduct ([string]$_.productName)) })
  if ($sn) { $candidates = @($candidates | Where-Object { ([string]$_.imei).Trim().Equals($sn.Trim(), [StringComparison]::OrdinalIgnoreCase) }) }
  if ($bill -and $bill -notmatch '^SO\.') { $candidates = @($candidates | Where-Object { ([string]$_.billCode).Trim().Equals($bill.Trim(), [StringComparison]::OrdinalIgnoreCase) }) }
  if ($prod -and $candidates.Count -gt 1) {
    $exact = @($candidates | Where-Object { (Normalize-Text $_.productName) -eq (Normalize-Text $prod) })
    if ($exact.Count) { $candidates = $exact }
  }
  # Phone alone must not select the first unrelated item in a customer's history.
  if (-not $sn -and -not $bill -and $prod) {
    $tokens = @((Normalize-Text $prod) -split '\s+' | Where-Object { $_.Length -ge 2 })
    $candidates = @($candidates | Where-Object {
      $name = Normalize-Text $_.productName
      @($tokens | Where-Object { -not $name.Contains($_) }).Count -eq 0 -and $tokens.Count -gt 0
    })
  }
  if (-not $sn -and -not $bill -and -not $prod) { return $null }
  $unique = @($candidates | Group-Object billCode, productName, imei | ForEach-Object { $_.Group[0] })
  if ($unique.Count -eq 1) { return $unique[0] }
  return $null
}

function Get-IntakeSlaDays([string]$package) {
  if ((Normalize-Text $package) -match '^(tham dinh|bao hanh 1 doi 1|bao hanh rv-rn \(chua roi\))$') { return 7 }
  return 14
}

function Get-IntakeAppointment([datetime]$start, [string]$package) {
  # Same configured holiday calendar as the PC SLA display. Do not count intake day.
  $holidays = @('2025-01-01','2025-01-27','2025-01-28','2025-01-29','2025-01-30','2025-01-31','2025-04-07','2025-04-30','2025-05-01','2025-09-01','2025-09-02','2026-01-01','2026-02-16','2026-02-17','2026-02-18','2026-02-19','2026-02-20','2026-04-26','2026-04-27','2026-04-30','2026-05-01','2026-09-02','2026-09-03','2027-01-01','2027-02-05','2027-02-06','2027-02-07','2027-02-08','2027-02-09','2027-02-10','2027-04-16','2027-04-30','2027-05-01','2027-05-03','2027-09-02','2027-09-03','2028-01-01','2028-01-03','2028-01-25','2028-01-26','2028-01-27','2028-01-28','2028-01-31','2028-04-04','2028-04-30','2028-05-01','2028-05-02','2028-09-02','2028-09-04')
  if ($start.Year -lt 2025 -or $start.Year -gt 2028) { throw 'Lịch ngày nghỉ tiếp nhận chưa cấu hình cho năm này.' }
  $date = $start.Date
  $remaining = Get-IntakeSlaDays $package
  while ($remaining -gt 0) {
    $date = $date.AddDays(1)
    if ($date.Year -gt 2028) { throw 'Lịch ngày nghỉ tiếp nhận chưa cấu hình cho năm này.' }
    if ($date.DayOfWeek -notin @([DayOfWeek]::Saturday, [DayOfWeek]::Sunday) -and $date.ToString('yyyy-MM-dd') -notin $holidays) { $remaining-- }
  }
  return $date.AddHours($start.Hour).AddMinutes($start.Minute)
}

function Get-IntakeAppearance([string]$text) {
  $sentence = 'Không tiếp nhận dữ liệu và các phụ kiện không liên quan đến máy'
  if (-not $text) { return $sentence }
  if ((Normalize-Text $text).Contains((Normalize-Text $sentence))) { return $text.Trim() }
  return "$($text.Trim().TrimEnd('.',' ',';',',')). $sentence"
}

# Maps purchase warranty info -> exact 1-of-8 SEP Loại dịch vụ catalog string
function Resolve-ServicePackage($purchase, [string]$overridePkg, [ref]$reasonOut) {
  $exactCatalog = @(
    'Bảo hành',
    'Sửa chữa dịch vụ',
    'Bảo hành hãng',
    'Bảo hành 1 đổi 1',
    'Bảo hành RV-RN',
    'Bảo hành dịch vụ',
    'Bảo hành RV-RN (chưa rơi)',
    'Thẩm định'
  )
  if (-not [string]::IsNullOrWhiteSpace($overridePkg)) {
    $trimmed = $overridePkg.Trim()
    foreach ($item in $exactCatalog) {
      if ($item.Equals($trimmed, [StringComparison]::OrdinalIgnoreCase)) {
        if ($reasonOut) { $reasonOut.Value = "Theo lựa chọn trực tiếp của bạn: $item" }
        return $item
      }
    }
    $ov = Normalize-Text $trimmed
    if ($ov -match 'tham\s*dinh') { return 'Thẩm định' }
    if ($ov -match '1\s*doi\s*1|1-1') { return 'Bảo hành 1 đổi 1' }
    if ($ov -match 'chua\s*roi') { return 'Bảo hành RV-RN (chưa rơi)' }
    if ($ov -match 'roi\s*vo|rv-rn|\brv\b') { return 'Bảo hành RV-RN' }
    if ($ov -match 'bao\s*hanh\s*hang') { return 'Bảo hành hãng' }
    if ($ov -match 'sua\s*(chua\s*)?dich\s*vu') { return 'Sửa chữa dịch vụ' }
    if ($ov -match 'bao\s*hanh\s*dich\s*vu') { return 'Bảo hành dịch vụ' }
    return $trimmed
  }
  if (-not $purchase) {
    if ($reasonOut) { $reasonOut.Value = 'Chưa có hóa đơn khớp để gợi ý tự động' }
    return ''
  }

  $today   = (Get-Date).Date
  $buyDt   = Parse-VnDateSafe ([string]$purchase.date)
  $bhtcDt  = Parse-VnDateSafe ([string]$purchase.bhtc)
  $bhmrDt  = Parse-VnDateSafe ([string]$purchase.bhmr)
  $bhmrRaw = ("$($purchase.bhmrPackage) $($purchase.bhmr)").Trim()
  $bhmrNorm= Normalize-Text $bhmrRaw

  $isBhtcValid = ($null -ne $bhtcDt -and $bhtcDt.Date -ge $today)
  $hasBhtcCol  = -not [string]::IsNullOrWhiteSpace([string]$purchase.bhtc)
  $isBhmrValid = if ($null -ne $bhmrDt) {
    $bhmrDt.Date -ge $today
  } elseif (-not [string]::IsNullOrWhiteSpace([string]$purchase.bhmrPackage)) {
    $true
  } elseif ($bhmrRaw -and $bhmrNorm -notmatch 'het\s*han|khong') {
    $true
  } else {
    $false
  }

  $daysSinceBuy = if ($buyDt) { [int][Math]::Floor(($today - $buyDt.Date).TotalDays) } else { 99999 }

  if ($daysSinceBuy -ge 0 -and $daysSinceBuy -lt 30 -and ($isBhtcValid -or $isBhmrValid -or $hasBhtcCol)) {
    if ($reasonOut) { $reasonOut.Value = "Mua $daysSinceBuy ngày (< 30 ngày từ ngày xuất HĐ $($purchase.date))" }
    return 'Thẩm định'
  }
  if ($isBhmrValid -and ($bhmrNorm -match '1\s*doi\s*1|1-1|vip')) {
    if ($reasonOut) { $reasonOut.Value = "Có gói BHMR 1 đổi 1 còn hạn ($bhmrRaw)" }
    return 'Bảo hành 1 đổi 1'
  }
  if ($isBhmrValid -and ($bhmrNorm -match 'roi\s*vo|roi\s*nuoc|rv-rn|\brv\b|\brn\b|r\.v')) {
    if ($reasonOut) { $reasonOut.Value = "Có gói BHMR Rơi vỡ/Rơi nước còn hạn ($bhmrRaw)" }
    return 'Bảo hành RV-RN (chưa rơi)'
  }
  if ($isBhtcValid) {
    if ($reasonOut) { $reasonOut.Value = "Còn hạn BHTC đến $($purchase.bhtc)" }
    return 'Bảo hành hãng'
  }
  if ($reasonOut) {
    $bhtcTxt = if ($purchase.bhtc) { "quá hạn BHTC $($purchase.bhtc)" } else { "không còn hạn BHTC" }
    $reasonOut.Value = "Sản phẩm hết bảo hành ($bhtcTxt)"
  }
  return 'Sửa chữa dịch vụ'
}

# Maps fault description + product -> exact 1-of-42 SEP Lỗi dự kiến catalog string
function Resolve-ExpectedError([string]$faultText, [string]$prodText, [string]$overrideError) {
  if (-not [string]::IsNullOrWhiteSpace($overrideError)) { return $overrideError.Trim() }
  $f = Normalize-Text $faultText
  if (-not $f) { return '' }
  $p = Normalize-Text $prodText
  $isAudioProd = ($p -match '\b(tai\s*nghe|airpods|earpods|earbuds|openrun|shokz|buds|headphone)\b')

  if ($f -match 'treo\s*logo|treo\s*tao|treo\s*may|khoi\s*dong\s*lai|bootloop') { return 'Treo Logo | Táo' }
  if ($f -match 'mat\s*nguon|khong\s*len\s*nguon|sap\s*nguon|chet\s*nguon|mo\s*khong\s*len|khong\s*khoi\s*dong') { return 'Mất nguồn' }
  if ($f -match 'icloud|khoa\s*kich\s*hoat') { return 'Mất iCloud' }
  if ($f -match 'face\s*id|khuon\s*mat') { return 'Lỗi faceid' }
  if ($f -match 'van\s*tay|touch\s*id') { return 'Lỗi vân tay' }
  if ($f -match 'touchpad|trackpad|ban\s*di') { return 'Lỗi touchpad' }
  if ($f -match 'ban\s*phim|liet\s*phim|ket\s*phim|loan\s*phim|keyboard') { return 'Lỗi bàn phím' }
  if ($f -match 'ban\s*le|gay\s*ban\s*le|bung\s*ban\s*le') { return 'Lỗi bản lề' }
  if ($f -match 'quat|tan\s*nhiet') { return 'Lỗi quạt tản nhiệt' }
  if ($f -match 'o\s*cung|ssd|hdd') { return 'Lỗi ổ cứng' }
  if ($f -match '\bram\b|man\s*hinh\s*xanh|bsod') { return 'Lỗi RAM' }
  if ($f -match 'but\s*cam\s*ung|s\s*pen|pencil') { return 'Lỗi bút cảm ứng' }
  if ($f -match 'vo\s*kinh\s*lung|nut\s*lung|be\s*lung|nap\s*lung') { return 'Vỡ kính lưng' }
  if ($f -match 'vo\s*tray|can\s*mop|cong\s*khung|bung\s*vo') { return 'Vỏ trầy cấn' }
  if ($f -match 've\s*sinh') { return 'Vệ sinh máy' }
  if ($f -match 'phan\s*quang|lot\s*sang|ho\s*sang') { return 'Lỗi phản quang' }
  if ($f -match 'vo\s*kinh|be\s*kinh|nut\s*kinh') { return 'Lỗi kính màn hình' }
  if ($f -match 'liet\s*cam\s*ung|loan\s*cam\s*ung|do\s*cam\s*ung|khong\s*cam\s*ung|cam\s*ung') { return 'Lỗi kính cảm ứng' }
  if ($f -match 'man\s*hinh|soc\s*man|dom|chay\s*muc|nhay\s*man|den\s*man|trang\s*man|am\s*man|hien\s*thi|loang\s*mau') { return 'Lỗi màn hình hiển thị' }
  if ($f -match 'wifi|wi-fi|bluetooth|\bbt\b') { return 'Lỗi wìifi/ bluetooth' }
  if ($isAudioProd -and ($f -match 're|mat\s*am|mat\s*tieng|1\s*ben|mot\s*ben|nho\s*tieng|am\s*thanh|chong\s*on|tai\s*nghe')) { return 'Lỗi tai nghe' }
  if ($f -match 'sac|khong\s*vao\s*dien|khong\s*nhan\s*sac|chan\s*sac|cong\s*sac|type\s*c|lightning') { return 'Lỗi sạc' }
  if ($f -match '\bpin\b|hao\s*pin|phu\s*pin|phong\s*pin|tuot\s*pin|nong\s*may|mau\s*het') { return 'Lỗi pin' }
  if ($f -match '\bmic\b|thu\s*am|goi\s*khong\s*nghe|dau\s*day') { return 'Lỗi mic' }
  if ($f -match 'tai\s*nghe') { return 'Lỗi tai nghe' }
  if ($f -match '\bloa\b|re\s*loa|mat\s*am|mat\s*tieng|am\s*thanh') { return 'Lỗi loa' }
  if ($f -match 'camera|\bcam\b|chup\s*anh|quay\s*phim|lay\s*net') { return 'Lỗi camera' }
  if ($f -match 'mat\s*song|yeu\s*song|khong\s*co\s*dich\s*vu|no\s*service') { return 'Mất sóng' }
  if ($f -match '\bsim\b|esim|khong\s*nhan\s*sim') { return 'Lỗi sim' }
  if ($f -match 'the\s*nho') { return 'Lỗi thẻ nhớ' }
  if ($f -match '\bnfc\b') { return 'Lỗi NFC' }
  if ($f -match '\bgps\b|dinh\s*vi') { return 'Lỗi GPS' }
  if ($f -match 'cam\s*bien|tiem\s*can') { return 'Lỗi cảm biến' }
  if ($f -match '\brung\b|mat\s*rung') { return 'Lỗi rung' }
  if ($f -match 'phim|nut\s*nguon|am\s*luong|volume') { return 'Lỗi phím chức năng' }
  if ($f -match 'mat\s*imei') { return 'Mất imei' }
  if ($f -match 'ket\s*noi|chap\s*chon|khong\s*nhan') { return 'Lỗi kết nối' }
  if ($f -match 'phan\s*mem|loi\s*win|cai\s*win|ung\s*dung|he\s*dieu\s*hanh') { return 'Lỗi phần mềm' }
  return 'Lỗi phần mềm'
}

function Get-AppointmentSentence([string]$pkgName) {
  $n = Normalize-Text $pkgName
  if ($n -match 'tham\s*dinh|1\s*doi\s*1|chua\s*roi') {
    return 'Nhận gửi trung tâm bảo hành kiểm tra thẩm định lỗi thời gian từ 5-7 ngày làm việc không bao gồm thứ 7, chủ nhật và các ngày nghĩ lễ được qui định bởi luật'
  }
  return 'Nhận gửi trung tâm bảo hành kiểm tra thẩm định lỗi thời gian từ 7 - 14 ngày làm việc không bao gồm thứ 7, chủ nhật và các ngày nghĩ lễ được qui định bởi luật'
}

function Resolve-StaffFromSchedule([string]$schedulePath) {
  $cashier = 'S11879'
  $manager = 'S10364'
  $sourceNote = 'Mặc định'
  if (-not (Test-Path $schedulePath)) {
    return @{ Cashier = $cashier; Manager = $manager; Note = $sourceNote }
  }
  try {
    $sched = Get-Content $schedulePath -Raw -Encoding utf8 | ConvertFrom-Json
    $todayKey = (Get-Date).ToString('dd/MM/yyyy')
    $hour = (Get-Date).Hour
    $isMorning = ($hour -lt 15)
    $dayProp = $sched.days.PSObject.Properties[$todayKey]
    if ($dayProp -and $dayProp.Value) {
      $d = $dayProp.Value
      function Test-OnShift([string]$val, [bool]$morning) {
        if ([string]::IsNullOrWhiteSpace($val)) { return $false }
        $v = $val.Trim().ToUpperInvariant()
        if ($v -match 'OFF|NGHỈ|NGHI|PHÉP') { return $false }
        if ($v -match 'FULL|CẢ|CA NGAY|8-22') { return $true }
        if ($morning -and ($v -match '8-15|08-15|SÁNG|SANG|CA\s*7')) { return $true }
        if (-not $morning -and ($v -match '15-22|CHIỀU|CHIEU|TỐI|CA\s*8')) { return $true }
        return $false
      }
      function Test-OppositeShift([string]$val, [bool]$morning) {
        if ([string]::IsNullOrWhiteSpace($val)) { return $false }
        $v = $val.Trim().ToUpperInvariant()
        if ($morning -and ($v -match '15-22|CHIỀU|CHIEU|CA\s*8')) { return $true }
        if (-not $morning -and ($v -match '8-15|08-15|SÁNG|SANG|CA\s*7')) { return $true }
        return $false
      }

      if (Test-OnShift ([string]$d.S11879) $isMorning) { $cashier = 'S11879' }
      elseif (Test-OnShift ([string]$d.S05518) $isMorning) { $cashier = 'S05518' }
      elseif (([string]$d.S11879).ToUpperInvariant() -match 'OFF') { $cashier = 'S05518' }

      if (Test-OnShift ([string]$d.S10364) $isMorning) { $manager = 'S10364' }
      elseif (Test-OnShift ([string]$d.S01552) $isMorning) { $manager = 'S01552' }
      elseif (Test-OppositeShift ([string]$d.S10364) $isMorning -or (([string]$d.S10364).ToUpperInvariant() -match 'OFF')) {
        $manager = 'S01552'
      }
      $sourceNote = "Theo lịch ca ngày $todayKey ($(if ($isMorning) {'Ca sáng'} else {'Ca chiều'}))"
    }
  } catch {}
  return @{ Cashier = $cashier; Manager = $manager; Note = $sourceNote }
}

$reqRaw = Get-Content -Path $RequestJsonPath -Raw -Encoding utf8
$req = $reqRaw | ConvertFrom-Json

function Write-IntakeProgress([int]$Step, [string]$Message) {
  if (!$env:SEP_PROGRESS_FILE) { return }
  try {
    [IO.File]::WriteAllText($env:SEP_PROGRESS_FILE, "$Step|$script:intakeProgressTotal|$Message", [Text.UTF8Encoding]::new($false))
  } catch { }
}

$mode         = if ($req.mode) { [string]$req.mode } else { 'lookup_and_fill' }
$inputPhone   = if ($req.phone) { ([string]$req.phone -replace '[^0-9]', '') } else { '' }
$inputSn      = if ($req.sn) { ([string]$req.sn).Trim() } else { '' }
$inputProduct = if ($req.product) { ([string]$req.product).Trim() } else { '' }
$inputBill    = if ($req.billCode) { ([string]$req.billCode).Trim() } else { '' }
$otherPhoneIn = if ($req.otherPhone) { ([string]$req.otherPhone -replace '[^0-9]', '') } else { '' }
$packageIn    = if ($req.packageName) { ([string]$req.packageName).Trim() } else { '' }
$errorIn      = if ($req.errorName) { ([string]$req.errorName).Trim() } else { '' }
$descIn       = if ($req.description) { ([string]$req.description).Trim() } else { '' }
$appearIn     = if ($req.appearance) { ([string]$req.appearance).Trim() } else { '' }
$passIn       = if ($req.password) { ([string]$req.password).Trim() } else { '' }
$accIn        = if ($req.account) { ([string]$req.account).Trim() } else { '' }
$notesIn      = if ($req.careNotes) { ([string]$req.careNotes).Trim() } else { '' }
$cashierIn    = if ($req.cashier) { ([string]$req.cashier).Trim() } else { '' }
$managerIn    = if ($req.manager) { ([string]$req.manager).Trim() } else { '' }
$reuseOpen    = [bool]$req.reuseOpenForm

# Fixed NV Kiểm tra = S03054; auto-resolve Cashier & Manager from weekly schedule if not explicitly passed
$fixedTechCode = 'S03054'
$schedPath = Join-Path (Resolve-Path (Join-Path $PSScriptRoot '..\sep-warranty-pc')).Path 'weekly_staff_schedule.json'
$autoStaff = Resolve-StaffFromSchedule -schedulePath $schedPath
$effectiveCashier = if ($cashierIn) { $cashierIn } else { $autoStaff.Cashier }
$effectiveManager = if ($managerIn) { $managerIn } else { $autoStaff.Manager }
# Extract S-code (e.g. "Ngô Việc Liên - S11879" -> "S11879") so SEP SearchLookUpEdit matches 100% uniquely
if ($effectiveCashier -match '\b(S\d{4,6})\b') { $effectiveCashier = $Matches[1] }
if ($effectiveManager -match '\b(S\d{4,6})\b') { $effectiveManager = $Matches[1] }

$logs = New-Object 'System.Collections.Generic.List[string]'

$proc = Get-Process -Name 'SEP.Shell' -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $proc) {
  $logs.Add("SEP.Shell chưa chạy — đang tự khởi động SEP.Shell...")
  $refreshScript = Join-Path $PSScriptRoot 'sep_refresh_warranty.ps1'
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $refreshScript -MonthsBack 1 | Out-Null
  $proc = Get-Process -Name 'SEP.Shell' -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $proc) { throw "Không thể mở SEP.Shell trên máy tính. Vui lòng kiểm tra ứng dụng SEP." }
}

$main = [SepIntakeEngine]::FindMainWindow($proc.Id)
if ($main -eq [IntPtr]::Zero) { $main = $proc.MainWindowHandle }
if ($main -eq [IntPtr]::Zero) { throw "Không tìm thấy cửa sổ chính của SEP.Shell." }

# 1. Check local SO warranty history cache (sep_android_latest.json)
$soCachePath = Join-Path $PSScriptRoot 'sep_android_latest.json'
$prevSos = @()
if (Test-Path $soCachePath) {
  try {
    $cachedOrders = Get-Content $soCachePath -Raw -Encoding utf8 | ConvertFrom-Json
    foreach ($o in $cachedOrders) {
      $hit = $false
      if ($inputBill -and $o.so -and $o.so.Equals($inputBill, [StringComparison]::OrdinalIgnoreCase)) { $hit = $true }
      elseif ($inputSn -and $inputSn.Length -ge 5 -and $o.imei -and $o.imei.IndexOf($inputSn, [StringComparison]::OrdinalIgnoreCase) -ge 0) { $hit = $true }
      elseif ($inputPhone -and $inputPhone.Length -ge 9 -and $o.sdt -and ($o.sdt -replace '[^0-9]','') -eq $inputPhone) { $hit = $true }
      if ($hit) {
        $prevSos += [pscustomobject]@{
          so          = [string]$o.so
          imei        = [string]$o.imei
          san_pham    = [string]$o.san_pham
          loai_bh     = [string]$o.loai_bh
          ngay_tn     = [string]$o.ngay_tn
          trang_thai  = [string]$o.trang_thai
          ket_qua_sua = [string]$o.ket_qua_sua
          mo_ta_tn    = [string]$o.mo_ta_tn
          ten_khach   = [string]$o.ten_khach
          sdt         = [string]$o.sdt
        }
      }
    }
  } catch {}
}

if ($inputBill -match '^SO\.' -and $prevSos.Count -gt 0) {
  $exactSo = $prevSos | Where-Object { $_.so.Equals($inputBill, [StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
  if (-not $exactSo) { $exactSo = $prevSos[0] }
  if (-not $inputPhone -and $exactSo.sdt) {
    $inputPhone = ($exactSo.sdt -replace '[^0-9]', '')
    $logs.Add("Tự lấy SĐT $inputPhone từ phiếu cũ $($exactSo.so)")
  }
  if (-not $inputSn -and $exactSo.imei -and $exactSo.imei -notin @('.','-','x','X')) {
    $inputSn = $exactSo.imei.Trim()
    $logs.Add("Tự lấy S/N $inputSn từ phiếu cũ $($exactSo.so)")
  }
  if (-not $inputProduct -and $exactSo.san_pham) {
    $inputProduct = $exactSo.san_pham.Trim()
  }
}

$customer = [ordered]@{
  phone      = $inputPhone
  buyerPhone = $inputPhone
  name       = ''
  email      = ''
  dob        = ''
  memberTier = ''
  revenue    = ''
  address    = ''
}
$purchases = @()
$matchedPurchase = $null

function Invoke-TraCuuKhachHang([string]$qPhone, [string]$qImei) {
  [SepIntakeEngine]::DismissBlockingPopups($proc.Id, $main, '')
  if (-not [SepIntakeEngine]::ActivateTab($main, 'Tra cứu khách hàng', $true)) {
    $opened = [SepIntakeEngine]::OpenFromNavBar($main, 'KHÁCH HÀNG', '', 'Tra cứu khách hàng')
    if (-not $opened) { $opened = [SepIntakeEngine]::OpenFromNavBar($main, 'BÁN HÀNG', '', 'Tra cứu khách hàng') }
    if (-not $opened) { $opened = [SepIntakeEngine]::OpenFromNavBar($main, 'BẢO HÀNH', 'Dịch vụ', 'Tra cứu khách hàng') }
    if (-not $opened) { throw "Không thể mở tab 'Tra cứu khách hàng' trên SEP.Shell." }
  }

  $sdtBox  = [SepIntakeEngine]::FindInputByLabel($main, 'Số điện thoại', 'EDIT')
  $imeiBox = [SepIntakeEngine]::FindInputByLabel($main, 'IMEI', 'EDIT')
  $btnTra  = [SepIntakeEngine]::FindButtonByText($main, 'Tra cứu')

  if ($sdtBox -eq [IntPtr]::Zero -or $btnTra -eq [IntPtr]::Zero) {
    throw "Không tìm thấy ô Số điện thoại / nút Tra cứu trên tab Tra cứu khách hàng."
  }

  $gridMua = [SepIntakeEngine]::FindGridWithHeader($main, 'Số phiếu')
  if ($gridMua -ne [IntPtr]::Zero) {
    [SepIntakeEngine]::ClearGridSubSearchBox($main, $gridMua)
  }

  [SepIntakeEngine]::SetEditDirectOrType($main, $sdtBox, $qPhone)
  if ($imeiBox -ne [IntPtr]::Zero) {
    [SepIntakeEngine]::SetEditDirectOrType($main, $imeiBox, $qImei)
  }

  [SepIntakeEngine]::ForceFg($main)
  [SepIntakeEngine]::ClickCenter($btnTra)
  Start-Sleep -Milliseconds 1700
  [SepIntakeEngine]::DismissInfoDialogs($proc.Id, $main, '')

  $nameBox = [SepIntakeEngine]::FindInputByLabel($main, 'Tên khách', 'EDIT')
  $mailBox = [SepIntakeEngine]::FindInputByLabel($main, 'Email', 'EDIT')
  $dobBox  = [SepIntakeEngine]::FindInputByLabel($main, 'Ngày sinh', 'EDIT')
  $tierBox = [SepIntakeEngine]::FindInputByLabel($main, 'Thẻ T.V', 'EDIT')
  $revBox  = [SepIntakeEngine]::FindInputByLabel($main, 'Doanh thu', 'EDIT')

  $prof = @{
    phone      = [SepIntakeEngine]::GetText($sdtBox).Trim()
    name       = [SepIntakeEngine]::GetText($nameBox).Trim()
    email      = [SepIntakeEngine]::GetText($mailBox).Trim()
    dob        = [SepIntakeEngine]::GetText($dobBox).Trim()
    memberTier = [SepIntakeEngine]::GetText($tierBox).Trim()
    revenue    = [SepIntakeEngine]::GetText($revBox).Trim()
  }

  $grid = [SepIntakeEngine]::FindGridWithHeader($main, 'Số phiếu')
  $gRes = [SepIntakeEngine]::ReadGridAll($grid, 80)
  $hdrs = $gRes.Headers
  $rawRows = $gRes.Rows

  $colMap = @{}
  for ($c = 0; $c -lt $hdrs.Length; $c++) {
    if ($hdrs[$c]) { $colMap[$hdrs[$c]] = $c }
  }
  function Get-Col($row, [string]$colName, [int]$fallbackIdx) {
    $idx = if ($colMap.ContainsKey($colName)) { $colMap[$colName] } else { $fallbackIdx }
    if ($idx -ge 0 -and $idx -lt $row.Length) { return [string]$row[$idx] }
    return ''
  }

  # Reveal the SĐT eye control only on the verified real product row with the queried S/N.
  if ($qImei -and $grid -ne [IntPtr]::Zero) {
    $phoneCol = -1; $imeiCol = -1
    for ($c = 0; $c -lt $hdrs.Length; $c++) {
      if ($hdrs[$c] -match '^(SĐT|SDT)$') { $phoneCol = $c }
      if ($hdrs[$c] -match '^IMEI$') { $imeiCol = $c }
    }
    if ($phoneCol -ge 0 -and $imeiCol -ge 0) {
      for ($rowIndex = 0; $rowIndex -lt $rawRows.Count; $rowIndex++) {
        $row = $rawRows[$rowIndex]
        $rowSn = Get-Col $row 'IMEI' 10
        $rowProduct = Get-Col $row 'Tên hàng' 9
        if ($rowSn.Trim().Equals($qImei.Trim(), [StringComparison]::OrdinalIgnoreCase) -and -not (Test-IsServiceProduct $rowProduct)) {
          $rowPhone = Get-Col $row 'SĐT' 7
          if ($rowPhone.Contains('*')) {
            [void][SepIntakeEngine]::RevealGridPhoneCell($main, $grid, $rowIndex, $phoneCol)
            Start-Sleep -Milliseconds 100
            $gRes = [SepIntakeEngine]::ReadGridAll($grid, 80)
            $hdrs = $gRes.Headers; $rawRows = $gRes.Rows
            $colMap = @{}
            for ($c = 0; $c -lt $hdrs.Length; $c++) { if ($hdrs[$c]) { $colMap[$hdrs[$c]] = $c } }
          }
          break
        }
      }
    }
  }
  $items = @()
  foreach ($r in $rawRows) {
    $bill = Get-Col $r 'Số phiếu' 3
    $prod = Get-Col $r 'Tên hàng' 9
    if ([string]::IsNullOrWhiteSpace($bill) -and [string]::IsNullOrWhiteSpace($prod)) { continue }
    $items += [pscustomobject]@{
      date        = Get-Col $r 'Ngày' 2
      billCode    = $bill
      orderCode   = Get-Col $r 'Mã đặt hàng' 4
      shop        = Get-Col $r 'Cửa hàng' 6
      phone       = Get-Col $r 'SĐT' 7
      note        = Get-Col $r 'Ghi chú' 8
      productName = $prod
      imei        = Get-Col $r 'IMEI' 10
      qty         = Get-Col $r 'SL' 11
      amount      = Get-Col $r 'Thành tiền' 12
      bhtc        = Get-Col $r 'BHTC' 14
      bhmr        = Get-Col $r 'BHMR' 15
      bhmrPackage = Get-Col $r 'Gói BHMR' 16
      score       = 0
    }
  }
  return @{ Profile = $prof; Items = $items }
}

function Score-Purchases($items, [string]$sn, [string]$bill, [string]$prod) {
  $normSn   = if ($sn) { $sn.Trim().ToLowerInvariant() } else { '' }
  $normBill = if ($bill -and $bill -notmatch '^SO\.') { $bill.Trim().ToLowerInvariant() } else { '' }
  $normProd = Normalize-Text $prod
  $prodTokens = @($normProd -split '\s+' | Where-Object { $_.Length -ge 2 })

  foreach ($it in $items) {
    $serviceLine = Test-IsServiceProduct ([string]$it.productName)
    $it | Add-Member -NotePropertyName isService -NotePropertyValue $serviceLine -Force
    $sc = 0
    $itImei = ($it.imei | Out-String).Trim().ToLowerInvariant()
    $itBill = ($it.billCode | Out-String).Trim().ToLowerInvariant()
    $itProd = Normalize-Text $it.productName

    if ($normSn) {
      if ($itImei -eq $normSn) { $sc += 1000 }
      elseif ($itImei -and ($itImei.Contains($normSn) -or $normSn.Contains($itImei))) { $sc += 650 }
    }
    if ($normBill) {
      if ($itBill -eq $normBill) { $sc += 950 }
      elseif ($itBill -and ($itBill.Contains($normBill) -or $normBill.Contains($itBill))) { $sc += 550 }
    }
    if ($prodTokens.Count -gt 0 -and $itProd) {
      $matchedToks = 0
      foreach ($tk in $prodTokens) {
        if ($itProd.Contains($tk)) { $matchedToks++; $sc += 90 }
      }
      if ($matchedToks -eq $prodTokens.Count) { $sc += 320 }
    }
    $dt = Parse-VnDateSafe $it.date
    if ($dt) {
      $daysAgo = [Math]::Max(0, ((Get-Date) - $dt).TotalDays)
      $sc += [int][Math]::Max(0, 40 - ($daysAgo / 30))
    }
    $it.score = if ($serviceLine) { -10000 } else { $sc }
  }
  return ($items | Sort-Object -Property @{Expression='score';Descending=$true})
}

$script:intakeProgressTotal = if ($mode -eq 'lookup_only') { 2 } else { 9 }
if ($mode -ne 'fill_only') { Write-IntakeProgress 1 'Đang tra cứu khách và lịch sử mua hàng' }
# 2. Run Tra cứu khách hàng unless mode == 'fill_only'
if ($mode -ne 'fill_only') {
  if ($inputPhone) {
    $logs.Add("Tra cứu khách hàng theo SĐT: $inputPhone")
    $res1 = Invoke-TraCuuKhachHang -qPhone $inputPhone -qImei ''
    $customer.phone      = if ($res1.Profile.phone) { $res1.Profile.phone } else { $inputPhone }
    $customer.buyerPhone = $customer.phone
    $customer.name       = $res1.Profile.name
    $customer.email      = $res1.Profile.email
    $customer.dob        = $res1.Profile.dob
    $customer.memberTier = $res1.Profile.memberTier
    $customer.revenue    = $res1.Profile.revenue
    $purchases           = @(Score-Purchases -items $res1.Items -sn $inputSn -bill $inputBill -prod $inputProduct)

    $hasSnHit = ($inputSn -and ($purchases | Where-Object { $_.score -ge 600 } | Select-Object -First 1))
    if ($inputSn -and -not $hasSnHit) {
      $logs.Add("SĐT $inputPhone chưa khớp trực tiếp S/N $inputSn — thử tra cứu chéo theo IMEI/S/N...")
      $res2 = Invoke-TraCuuKhachHang -qPhone '' -qImei $inputSn
      if ($res2.Items.Count -gt 0) {
        $scored2 = @(Score-Purchases -items $res2.Items -sn $inputSn -bill $inputBill -prod $inputProduct)
        $buyerPh = ($res2.Profile.phone -replace '[^0-9]', '')
        if (-not $buyerPh -and $scored2[0].phone) { $buyerPh = ($scored2[0].phone -replace '[^0-9]', '') }
        if ($buyerPh -and $buyerPh -ne $inputPhone) {
          $logs.Add("Phát hiện máy S/N $inputSn được mua bởi SĐT $buyerPh ($($res2.Profile.name)). Dùng SĐT mua để lấy HĐ & điền $inputPhone vào Số liên hệ.")
          $customer.buyerPhone = $buyerPh
          if (-not $otherPhoneIn) { $otherPhoneIn = $inputPhone }
          if ($res2.Profile.name) { $customer.name = $res2.Profile.name }
          if ($res2.Profile.email) { $customer.email = $res2.Profile.email }
          if ($res2.Profile.memberTier) { $customer.memberTier = $res2.Profile.memberTier }
          if ($res2.Profile.revenue) { $customer.revenue = $res2.Profile.revenue }
        }
        $purchases = @($scored2 + $purchases)
      }
    }
  } elseif ($inputSn) {
    $logs.Add("Tra cứu khách hàng theo IMEI/S/N: $inputSn")
    $resSn = Invoke-TraCuuKhachHang -qPhone '' -qImei $inputSn
    $foundPh = ($resSn.Profile.phone -replace '[^0-9]', '')
    if (-not $foundPh -and $resSn.Items.Count -gt 0 -and $resSn.Items[0].phone) {
      $foundPh = ($resSn.Items[0].phone -replace '[^0-9]', '')
    }
    $customer.phone      = $foundPh
    $customer.buyerPhone = $foundPh
    $customer.name       = $resSn.Profile.name
    $customer.email      = $resSn.Profile.email
    $customer.dob        = $resSn.Profile.dob
    $customer.memberTier = $resSn.Profile.memberTier
    $customer.revenue    = $resSn.Profile.revenue
    $purchases           = @(Score-Purchases -items $resSn.Items -sn $inputSn -bill $inputBill -prod $inputProduct)
  }

  if (@($purchases).Count -gt 0) {
    $matchedPurchase = Select-IntakePurchase -items $purchases -sn $inputSn -bill $inputBill -prod $inputProduct
    if ($matchedPurchase) {
      $logs.Add("Đã khớp đơn mua hàng: $($matchedPurchase.billCode) | $($matchedPurchase.productName) | BHTC: $($matchedPurchase.bhtc)")
        if ($matchedPurchase -and $inputSn -and $matchedPurchase.imei -and
        ([string]$matchedPurchase.imei).Trim().Equals($inputSn.Trim(), [StringComparison]::OrdinalIgnoreCase) -and
        -not (Test-IsServiceProduct ([string]$matchedPurchase.productName))) {
      $verifiedPhone = ([string]$matchedPurchase.phone -replace '[^0-9]', '')
      if ($verifiedPhone -match '^0[35789]\d{8}$') {
        $customer.phone = $verifiedPhone
        $customer.buyerPhone = $verifiedPhone
      }
    }  }
  }
} else {
  if ($req.selectedPurchase) {
    if (Test-IsServiceProduct ([string]$req.selectedPurchase.productName)) { throw 'Dòng đang chọn là dịch vụ/gói bảo hành. Vui lòng chọn dòng sản phẩm thực tế.' }
    $matchedPurchase = $req.selectedPurchase
    if ($matchedPurchase.phone -and -not $customer.buyerPhone) {
      $maybePh = ([string]$matchedPurchase.phone -replace '[^0-9]', '')
      if ($maybePh.Length -ge 9) { $customer.buyerPhone = $maybePh }
    }
  }
  if ($req.customerName) { $customer.name = [string]$req.customerName }
  if ($req.customerEmail) { $customer.email = [string]$req.customerEmail }
}

# Pre-compute Service Package, Expected Error, Apple/Laptop flags
$knownProdName      = if ($matchedPurchase -and $matchedPurchase.productName) { [string]$matchedPurchase.productName } else { $inputProduct }
$suggestedPkgReason = ''
Write-IntakeProgress 2 'Đang khớp sản phẩm và loại dịch vụ'
$suggestedPackage   = Resolve-ServicePackage -purchase $matchedPurchase -overridePkg '' -reasonOut ([ref]$suggestedPkgReason)
$pkgReason          = ''
$resolvedPackage    = Resolve-ServicePackage -purchase $matchedPurchase -overridePkg $packageIn -reasonOut ([ref]$pkgReason)
$resolvedError      = Resolve-ExpectedError -faultText $descIn -prodText $knownProdName -overrideError $errorIn
$isAppleDevice      = Test-IsAppleProduct $knownProdName
$isLaptopDevice     = Test-IsLaptopProduct $knownProdName

$filledFields  = New-Object 'System.Collections.Generic.List[string]'
$missingFields = New-Object 'System.Collections.Generic.List[string]'
$sepFormState  = [ordered]@{}
$requiresProductChoice = $mode -eq 'lookup_and_fill' -and @($purchases).Count -gt 0 -and -not $matchedPurchase
if ($requiresProductChoice) {
  $mode = 'lookup_only'
  $logs.Add('Chưa xác định duy nhất sản phẩm thực tế. Hãy chọn đúng dòng sản phẩm trong lịch sử mua hàng, không chọn gói dịch vụ.')
}

if ($mode -ne 'lookup_only') { Write-IntakeProgress 3 'Đang mở phiếu tiếp nhận' }
# 3. Auto-fill Phiếu tiếp nhận on SEP.Shell when mode != 'lookup_only'
if ($mode -ne 'lookup_only') {
  if ($knownProdName -and (Test-IsServiceProduct $knownProdName)) { throw 'Tên hàng là dịch vụ/gói bảo hành, không phải sản phẩm tiếp nhận.' }
  $hasBlankIntake = [SepIntakeEngine]::HasOpenTab($main, 'Phiếu tiếp nhận', $true)
  if ($hasBlankIntake -and -not $reuseOpen) {
    [void][SepIntakeEngine]::ActivateTab($main, 'Phiếu tiếp nhận', $true)
    [void][SepIntakeEngine]::ClickCmd($main, 'Đóng')
    Start-Sleep -Milliseconds 450
    [SepIntakeEngine]::DismissInfoDialogs($proc.Id, $main, '')
    $hasBlankIntake = [SepIntakeEngine]::HasOpenTab($main, 'Phiếu tiếp nhận', $true)
  }

  if ($hasBlankIntake -and $reuseOpen) {
    [void][SepIntakeEngine]::ActivateTab($main, 'Phiếu tiếp nhận', $true)
  } else {
    if (-not [SepIntakeEngine]::ActivateTab($main, 'Tiếp nhận', $true)) {
      [void][SepIntakeEngine]::OpenFromNavBar($main, 'BẢO HÀNH', 'Dịch vụ', 'Tiếp nhận')
    }
    if (-not [SepIntakeEngine]::ClickCmd($main, 'Thêm')) {
      throw "Không thể bấm nút 'Thêm' trên tab Tiếp nhận để mở Phiếu tiếp nhận mới."
    }
    for ($w = 0; $w -lt 18; $w++) {
      Start-Sleep -Milliseconds 300
      if ([SepIntakeEngine]::HasOpenTab($main, 'Phiếu tiếp nhận', $true)) {
        $recepChk = [SepIntakeEngine]::FindInputByLabel($main, 'Lễ tân', 'Window.b')
        if ($recepChk -ne [IntPtr]::Zero) {
          $rv = ([SepIntakeEngine]::GetAccValue($recepChk)).Trim()
          if ($rv -and $rv -ne 'Lễ tân') { break }
        }
      }
    }
    Start-Sleep -Milliseconds 400
  }

  # Locate controls on Phiếu tiếp nhận
  $pkgLookup     = [SepIntakeEngine]::FindInputByLabel($main, 'Loại dịch vụ', 'Window.b')
  $telEdit       = [SepIntakeEngine]::FindInputByLabel($main, 'Điện thoại', 'EDIT')
  $otherTelEdit  = [SepIntakeEngine]::FindInputByLabel($main, 'Số liên hệ', 'EDIT')
  $nameEdit      = [SepIntakeEngine]::FindInputByLabel($main, 'Họ và tên', 'EDIT')
  $emailEdit     = [SepIntakeEngine]::FindInputByLabel($main, 'Email', 'EDIT')
  $addrEdit      = [SepIntakeEngine]::FindInputByLabel($main, 'Địa chỉ', 'EDIT')
  $chkSerialBtn  = [SepIntakeEngine]::FindLabel($main, 'Serial', 0)
  $serialEdit    = [SepIntakeEngine]::FindInputByLabel($main, 'Serial', 'EDIT')
  $chkImeiBtn    = [SepIntakeEngine]::FindLabel($main, 'IMEI', 0)
  $imeiEdit      = [SepIntakeEngine]::FindInputByLabel($main, 'IMEI', 'EDIT')
  $prodContainer = [SepIntakeEngine]::FindInputByLabel($main, 'Tên hàng', 'Window.b')
  $prodEdit      = [SepIntakeEngine]::FindInputByLabel($main, 'Tên hàng', 'EDIT')
  $expContainer  = [SepIntakeEngine]::FindInputByLabel($main, 'Số phiếu bán', 'Window.b')
  $expEdit       = [SepIntakeEngine]::FindInputByLabel($main, 'Số phiếu bán', 'EDIT')
  $errLookup     = [SepIntakeEngine]::FindInputByLabel($main, 'Lỗi dự kiến', 'Window.b')
  $descEdit      = [SepIntakeEngine]::FindInputByLabel($main, 'Mô tả lỗi', 'EDIT')
  $appearEdit    = [SepIntakeEngine]::FindInputByLabel($main, 'Ngoại quan', 'EDIT')
  $notesEdit     = [SepIntakeEngine]::FindInputByLabel($main, 'Ghi chú sửa sữa', 'EDIT')
  $chkAccBtn     = [SepIntakeEngine]::FindLabel($main, 'Tài khoản', 0)
  $accEdit       = [SepIntakeEngine]::FindInputByLabel($main, 'Tài khoản', 'EDIT')
  $chkPassBtn    = [SepIntakeEngine]::FindLabel($main, 'Mật khẩu', 0)
  $passEdit      = [SepIntakeEngine]::FindInputByLabel($main, 'Mật khẩu', 'EDIT')
  $techLookup    = [SepIntakeEngine]::FindInputByLabel($main, 'Kiểm tra', 'Window.b')
  $cashLookup    = [SepIntakeEngine]::FindInputByLabel($main, 'Thu ngân', 'Window.b')
  $mgrLookup     = [SepIntakeEngine]::FindInputByLabel($main, 'Quản lý', 'Window.b')
  $toBranchLookup= [SepIntakeEngine]::FindInputByLabel($main, 'Chuyển sang', 'Window.b', 0)
  $moveRadio     = [SepIntakeEngine]::FindInputByLabel($main, 'Chuyển sang', 'Window.b', 1)
  $buyDatePick   = [SepIntakeEngine]::FindInputByLabel($main, 'Ngày bán', 'SysDateTimePick32')
  $dueDatePick   = [SepIntakeEngine]::FindInputByLabel($main, 'Ngày hẹn trả khách', 'SysDateTimePick32')

  Write-IntakeProgress 4 'Đang chọn loại dịch vụ'
  # STEP 1 (STRICT RULE: MUST SELECT LOẠI DỊCH VỤ FIRST BEFORE TOUCHING ANY OTHER FIELD — AND NEVER TOUCH IT AGAIN AFTER!):
  $lockedStep1Package = ''
  $fallbackPkg = if ($resolvedPackage) { $resolvedPackage } else { 'Bảo hành hãng' }
  if (-not $reuseOpen -and $pkgLookup -ne [IntPtr]::Zero) {
    for ($tryPkg = 0; $tryPkg -lt 3; $tryPkg++) {
      [void][SepIntakeEngine]::SelectSearchLookUp($main, $proc.Id, $pkgLookup, $fallbackPkg)
      Start-Sleep -Milliseconds 300
      $verifyPkg = [SepIntakeEngine]::GetOnlyAccValue($pkgLookup)
      if (-not [string]::IsNullOrWhiteSpace($verifyPkg)) {
        if ((Normalize-Text $verifyPkg) -ne (Normalize-Text $fallbackPkg)) { continue }
        $lockedStep1Package = $verifyPkg
        $logs.Add("Bước 1 (Đầu tiên) - Đã chọn Loại dịch vụ trước mọi thao tác khác: $verifyPkg")
        break
      }
    }
    if (-not $lockedStep1Package) { throw 'Chưa chọn đúng Loại dịch vụ ở Bước 1. Dừng trước khi điền điện thoại.' }
  }
  if ($reuseOpen -and -not [SepIntakeEngine]::GetOnlyAccValue($pkgLookup)) { throw 'Form SEP chưa có Loại dịch vụ. Hãy chọn dịch vụ trước khi cập nhật phiếu.' }

  Write-IntakeProgress 5 'Đang điền thông tin liên hệ'
  # STEP 2: Fill Điện thoại & Số liên hệ -> wait for Smember ShowMember
  $effectiveBuyerPhone = if ($customer.buyerPhone) { $customer.buyerPhone } else { $inputPhone }
  $effectiveContactPhone = if ($otherPhoneIn) { $otherPhoneIn } elseif ($inputPhone) { $inputPhone } else { $effectiveBuyerPhone }

  if (-not $reuseOpen -and $effectiveBuyerPhone -and $telEdit -ne [IntPtr]::Zero) {
    [SepIntakeEngine]::FocusAndType($main, $telEdit, $effectiveBuyerPhone, $true)
    for ($w = 0; $w -lt 8; $w++) {
      Start-Sleep -Milliseconds 300
      [SepIntakeEngine]::DismissInfoDialogs($proc.Id, $main, '')
      if ([SepIntakeEngine]::ReadFieldSmart($nameEdit, 'Họ và tên')) { break }
    }
  }

  if ($effectiveContactPhone -and $otherTelEdit -ne [IntPtr]::Zero) {
    $curOther = [SepIntakeEngine]::ReadFieldSmart($otherTelEdit, '')
    if (-not $reuseOpen -or $otherPhoneIn -or -not $curOther) {
      [SepIntakeEngine]::FocusAndType($main, $otherTelEdit, $effectiveContactPhone, $false)
    }
  }

  $curName = [SepIntakeEngine]::ReadFieldSmart($nameEdit, 'Họ và tên')
  if (-not $curName -and $customer.name -and $nameEdit -ne [IntPtr]::Zero) {
    [SepIntakeEngine]::FocusAndType($main, $nameEdit, $customer.name, $false)
  }

  # Apply Email rule BEFORE ChooseExportBill (since ChooseExportBill may lock txtEmail ReadOnly!)
  function Apply-EmailRule([bool]$appleFlag) {
    if ($emailEdit -eq [IntPtr]::Zero) { return }
    $curEm = [SepIntakeEngine]::ReadFieldSmart($emailEdit, 'Email')
    $isDummyCps = ($curEm -match '@cps\.mail\.com$|^null@gmail\.com$')
    if ($appleFlag) {
      # Apple requires exact customer email -> leave blank if empty or dummy placeholder
      if (-not $curEm -or $isDummyCps) {
        if ($curEm) { [SepIntakeEngine]::FocusAndType($main, $emailEdit, '', $false) }
      }
    } else {
      # Non-Apple: default to null@gmail.com if missing
      if (-not $curEm) {
        [SepIntakeEngine]::FocusAndType($main, $emailEdit, 'null@gmail.com', $false)
      }
    }
  }
  Apply-EmailRule -appleFlag $isAppleDevice
  # Invoice binding can make Địa chỉ readonly, just like Email. Set it first.
  function Apply-AddressRule([bool]$appleFlag) {
    if (-not $appleFlag -and $addrEdit -ne [IntPtr]::Zero -and [SepIntakeEngine]::IsWindowEnabled($addrEdit)) {
      [SepIntakeEngine]::FocusAndType($main, $addrEdit, 'TP Hồ Chí Minh', $true)
    }
  }
  if ($knownProdName) { Apply-AddressRule -appleFlag $isAppleDevice }

  Write-IntakeProgress 6 'Đang khớp hóa đơn bán và tên hàng'
  # STEP 3: Bind exact sales invoice via 'Chọn phiếu bán / phiếu sửa'
  $targetBillCode    = if ($matchedPurchase -and $matchedPurchase.billCode) { [string]$matchedPurchase.billCode } elseif ($inputBill -and $inputBill -notmatch '^SO\.') { $inputBill } else { '' }
  $targetSnForBill   = if ($matchedPurchase -and $matchedPurchase.imei) { [string]$matchedPurchase.imei } else { $inputSn }
  $targetProdForBill = if ($matchedPurchase -and $matchedPurchase.productName) { [string]$matchedPurchase.productName } else { $inputProduct }
  $targetBuyDate     = if ($matchedPurchase -and $matchedPurchase.date) { Parse-VnDateSafe ([string]$matchedPurchase.date) } else { $null }

  if (-not $reuseOpen -and $effectiveBuyerPhone -and $expContainer -ne [IntPtr]::Zero -and ($matchedPurchase -or $targetBillCode -or $targetSnForBill -or $targetProdForBill)) {
    [SepIntakeEngine]::ForceFg($main)
    $er = New-Object SepIntakeEngine+RECT
    [void][SepIntakeEngine]::GetWindowRect($expContainer, [ref]$er)
    [SepIntakeEngine]::ClickAt($er.R - 8, [int](($er.T + $er.B) / 2))

    $modal = [IntPtr]::Zero
    for ($w = 0; $w -lt 12; $w++) {
      Start-Sleep -Milliseconds 300
      $modal = [SepIntakeEngine]::FindModalByTitle($proc.Id, $main, 'Chọn phiếu bán')
      if ($modal -ne [IntPtr]::Zero) { break }
    }

    if ($modal -ne [IntPtr]::Zero) {
      $mFrom = [SepIntakeEngine]::FindInputByLabel($modal, 'Từ ngày', 'SysDateTimePick32')
      $mTo   = [SepIntakeEngine]::FindInputByLabel($modal, 'Đến ngày', 'SysDateTimePick32')
      $mPh   = [SepIntakeEngine]::FindInputByLabel($modal, 'SĐT', 'EDIT')
      $mBill = [SepIntakeEngine]::FindInputByLabel($modal, 'Số phiếu', 'EDIT')
      $mImei = [SepIntakeEngine]::FindInputByLabel($modal, 'IMEI', 'EDIT')
      $mOk   = [SepIntakeEngine]::FindButtonByText($modal, 'OK')

      $nowDt = (Get-Date).Date
      if ($targetBuyDate) {
        $winTo = $targetBuyDate.AddMonths(1)
        if ($winTo -gt $nowDt) { $winTo = $nowDt }
        $winFrom = $winTo.AddMonths(-22)
        if ($targetBuyDate -lt $winFrom) {
          $winFrom = $targetBuyDate.AddDays(-15)
          $winTo = $winFrom.AddMonths(22)
          if ($winTo -gt $nowDt) { $winTo = $nowDt }
        }
      } else {
        $winTo = $nowDt
        $winFrom = $nowDt.AddMonths(-23)
      }
      [SepIntakeEngine]::SetDatePicker($modal, $mTo, $winTo)
      [SepIntakeEngine]::SetDatePicker($modal, $mFrom, $winFrom)

      if ($mPh -ne [IntPtr]::Zero) { [SepIntakeEngine]::SetEditDirectOrType($modal, $mPh, $effectiveBuyerPhone) }
      if ($mBill -ne [IntPtr]::Zero) { [SepIntakeEngine]::SetEditDirectOrType($modal, $mBill, $targetBillCode) }
      if ($mImei -ne [IntPtr]::Zero) {
        $imeiFilter = if ($targetBillCode) { '' } else { $targetSnForBill }
        [SepIntakeEngine]::SetEditDirectOrType($modal, $mImei, $imeiFilter)
      }

      if (-not [SepIntakeEngine]::ClickCmd($modal, 'Làm mới')) {
        [SepIntakeEngine]::ForceFg($modal)
        [System.Windows.Forms.SendKeys]::SendWait("{F5}")
      }
      Start-Sleep -Milliseconds 1600
      [SepIntakeEngine]::DismissInfoDialogs($proc.Id, $modal, 'Chọn phiếu bán')

      $mGrid = [SepIntakeEngine]::FindGridWithHeader($modal, 'Số phiếu')
      $mRes  = [SepIntakeEngine]::ReadGridAll($mGrid, 40)
      $mHdrs = $mRes.Headers
      $mRows = $mRes.Rows

      if ($mRows.Count -eq 0 -and -not $targetBillCode -and $targetSnForBill -and $mImei -ne [IntPtr]::Zero) {
        [SepIntakeEngine]::SetEditDirectOrType($modal, $mImei, '')
        [void][SepIntakeEngine]::ClickCmd($modal, 'Làm mới')
        Start-Sleep -Milliseconds 1500
        $mRes  = [SepIntakeEngine]::ReadGridAll($mGrid, 40)
        $mHdrs = $mRes.Headers
        $mRows = $mRes.Rows
      }

      if ($mRows.Count -gt 0) {
        $mColMap = @{}
        for ($mc = 0; $mc -lt $mHdrs.Length; $mc++) { if ($mHdrs[$mc]) { $mColMap[$mHdrs[$mc]] = $mc } }
        $idxBill = if ($mColMap.ContainsKey('Số phiếu')) { $mColMap['Số phiếu'] } else { 2 }
        $idxProd = if ($mColMap.ContainsKey('Tên hàng')) { $mColMap['Tên hàng'] } else { 4 }
        $idxSer  = if ($mColMap.ContainsKey('Serial'))   { $mColMap['Serial'] }   else { 6 }
        $idxImei = if ($mColMap.ContainsKey('IMEI'))     { $mColMap['IMEI'] }     else { 7 }

        $bestIdx = -1
        $bestRowScore = -1
        $bestRowTies = 0
        $nProd = Normalize-Text $targetProdForBill
        $pToks = @($nProd -split '\s+' | Where-Object { $_.Length -ge 2 })
        for ($i = 0; $i -lt $mRows.Count; $i++) {
          $row = $mRows[$i]
          $rBill = if ($row.Length -gt $idxBill) { $row[$idxBill] } else { '' }
          $rProd = if ($row.Length -gt $idxProd) { Normalize-Text $row[$idxProd] } else { '' }
          $rSer  = if ($row.Length -gt $idxSer)  { $row[$idxSer] }  else { '' }
          $rImei = if ($row.Length -gt $idxImei) { $row[$idxImei] } else { '' }
          if (Test-IsServiceProduct $rProd) { continue }
          if ($targetBillCode -and -not $rBill.Equals($targetBillCode, [StringComparison]::OrdinalIgnoreCase)) { continue }
          if ($targetSnForBill -and -not ($rImei.Trim().Equals($targetSnForBill, [StringComparison]::OrdinalIgnoreCase) -or $rSer.Trim().Equals($targetSnForBill, [StringComparison]::OrdinalIgnoreCase))) { continue }
          $rs = 0
          if ($targetBillCode -and $rBill.Equals($targetBillCode, [StringComparison]::OrdinalIgnoreCase)) { $rs += 1000 }
          if ($targetSnForBill -and ($rImei.IndexOf($targetSnForBill, [StringComparison]::OrdinalIgnoreCase) -ge 0 -or $rSer.IndexOf($targetSnForBill, [StringComparison]::OrdinalIgnoreCase) -ge 0)) { $rs += 900 }
          foreach ($tk in $pToks) { if ($rProd.Contains($tk)) { $rs += 100 } }
          if ($nProd -and $rProd -eq $nProd) { $rs += 5000 }
          if ($rs -eq $bestRowScore) { $bestRowTies++ }
          if ($rs -gt $bestRowScore) { $bestRowScore = $rs; $bestIdx = $i; $bestRowTies = 1 }
        }

        if ($bestIdx -ge 0 -and $bestRowTies -eq 1 -and $bestRowScore -gt 0) {
          [void][SepIntakeEngine]::ClickGridRow($modal, $mGrid, $bestIdx, $false)
          Start-Sleep -Milliseconds 150
          if ($mOk -ne [IntPtr]::Zero) { [SepIntakeEngine]::ClickCenter($mOk) }
          else { [System.Windows.Forms.SendKeys]::SendWait("{ENTER}") }
          Start-Sleep -Milliseconds 1100
          [SepIntakeEngine]::DismissInfoDialogs($proc.Id, $main, '')
          $logs.Add("Đã chọn phiếu bán trên SEP (dòng #$($bestIdx + 1)).")
        } else {
          if (-not [SepIntakeEngine]::ClickCmd($modal, 'Đóng')) {
            [SepIntakeEngine]::ForceFg($modal); [System.Windows.Forms.SendKeys]::SendWait("%{F4}")
          }
          Start-Sleep -Milliseconds 300
        }
      } else {
        if (-not [SepIntakeEngine]::ClickCmd($modal, 'Đóng')) {
          [SepIntakeEngine]::ForceFg($modal); [System.Windows.Forms.SendKeys]::SendWait("%{F4}")
        }
        Start-Sleep -Milliseconds 300
      }
    }
  }

  # Supplement IMEI / Serial if still empty
  $curImeiVal   = [SepIntakeEngine]::ReadFieldSmart($imeiEdit, '')
  $curSerialVal = [SepIntakeEngine]::ReadFieldSmart($serialEdit, '')
  $snToFill = if ($inputSn) { $inputSn } elseif ($matchedPurchase -and $matchedPurchase.imei) { ([string]$matchedPurchase.imei).Trim() } else { '' }
  if ($snToFill -and -not $curImeiVal -and -not $curSerialVal) {
    if ($snToFill -match '^\d{15}$') {
      if ($chkImeiBtn -ne [IntPtr]::Zero -and -not [SepIntakeEngine]::IsChecked($chkImeiBtn)) {
        [SepIntakeEngine]::ClickCenter($chkImeiBtn); Start-Sleep -Milliseconds 120
      }
      [SepIntakeEngine]::FocusAndType($main, $imeiEdit, $snToFill, $false)
    } else {
      if ($chkSerialBtn -ne [IntPtr]::Zero -and -not [SepIntakeEngine]::IsChecked($chkSerialBtn)) {
        [SepIntakeEngine]::ClickCenter($chkSerialBtn); Start-Sleep -Milliseconds 120
      }
      if ([SepIntakeEngine]::IsWindowEnabled($serialEdit)) {
        [SepIntakeEngine]::FocusAndType($main, $serialEdit, $snToFill, $false)
      } elseif ($imeiEdit -ne [IntPtr]::Zero) {
        if ($chkImeiBtn -ne [IntPtr]::Zero -and -not [SepIntakeEngine]::IsChecked($chkImeiBtn)) {
          [SepIntakeEngine]::ClickCenter($chkImeiBtn); Start-Sleep -Milliseconds 120
        }
        [SepIntakeEngine]::FocusAndType($main, $imeiEdit, $snToFill, $false)
      }
    }
    [SepIntakeEngine]::DismissInfoDialogs($proc.Id, $main, '')
  }

  # Fallback product search if Tên hàng is still empty
  $curProdVal = [SepIntakeEngine]::ReadFieldSmart($prodEdit, 'Tên hàng')
  if (-not $curProdVal -and $knownProdName -and $prodEdit -ne [IntPtr]::Zero -and $prodContainer -ne [IntPtr]::Zero) {
    $catalogMatched = $false
    [SepIntakeEngine]::FocusAndType($main, $prodEdit, $knownProdName, $false)
    $pr = New-Object SepIntakeEngine+RECT
    [void][SepIntakeEngine]::GetWindowRect($prodContainer, [ref]$pr)
    [SepIntakeEngine]::ClickAt($pr.R - 8, [int](($pr.T + $pr.B) / 2))
    $pModal = [IntPtr]::Zero
    for ($w = 0; $w -lt 10; $w++) {
      Start-Sleep -Milliseconds 250
      $pModal = [SepIntakeEngine]::FindModalByTitle($proc.Id, $main, 'Tìm vật tư')
      if ($pModal -ne [IntPtr]::Zero) { break }
    }
    if ($pModal -ne [IntPtr]::Zero) {
      Start-Sleep -Milliseconds 400
      $pGrid = [SepIntakeEngine]::FindGridWithHeader($pModal, '')
      $pRes  = [SepIntakeEngine]::ReadGridAll($pGrid, 15)
      $pRows = $pRes.Rows
      $productCol = [Array]::IndexOf($pRes.Headers, 'Tên hàng')
      $validRows = @()
      if ($productCol -ge 0) {
        for ($pi = 0; $pi -lt $pRows.Count; $pi++) {
          $pn = [string]$pRows[$pi][$productCol]
          if (-not (Test-IsServiceProduct $pn) -and (Normalize-Text $pn) -eq (Normalize-Text $knownProdName)) { $validRows += $pi }
        }
      }
      if ($validRows.Count -eq 1) {
        $catalogMatched = [SepIntakeEngine]::ClickGridRow($pModal, $pGrid, $validRows[0], $true)
        Start-Sleep -Milliseconds 280
        if ([SepIntakeEngine]::IsWindowVisible($pModal)) {
          [System.Windows.Forms.SendKeys]::SendWait("{ENTER}"); Start-Sleep -Milliseconds 220
        }
      }
      if ([SepIntakeEngine]::IsWindowVisible($pModal)) {
        [System.Windows.Forms.SendKeys]::SendWait("{ESC}"); Start-Sleep -Milliseconds 180
      }
    }
    if (-not $catalogMatched) { throw 'Chưa khớp duy nhất sản phẩm trong Tìm vật tư. Hãy chọn đúng Tên hàng trên SEP rồi thử cập nhật lại.' }
    $curProdVal = [SepIntakeEngine]::ReadFieldSmart($prodEdit, 'Tên hàng')
  }

  # Re-evaluate Apple / Laptop flags from actual bound SEP product name!
  $finalProdCheck = if ($curProdVal) { $curProdVal } else { $knownProdName }
  if (Test-IsServiceProduct $finalProdCheck) { throw 'Chưa xác nhận được sản phẩm thực tế trên SEP. Hãy chọn lại Tên hàng, không chọn dịch vụ.' }
  if ($matchedPurchase -and $curProdVal -and (Normalize-Text $curProdVal) -ne (Normalize-Text $matchedPurchase.productName)) {
    throw 'Tên hàng trên SEP không trùng sản phẩm đã chọn. Dừng điền để bạn kiểm tra lại hóa đơn.'
  }
  if ($inputSn) {
    $boundImei = [SepIntakeEngine]::ReadFieldSmart($imeiEdit, '')
    $boundSerial = [SepIntakeEngine]::ReadFieldSmart($serialEdit, '')
    if (($boundImei -or $boundSerial) -and $boundImei -ne $inputSn -and $boundSerial -ne $inputSn) {
      throw 'S/N trên SEP không trùng S/N yêu cầu. Dừng điền để tránh chọn nhầm máy.'
    }
  }
  $isAppleDevice  = Test-IsAppleProduct $finalProdCheck
  $isLaptopDevice = Test-IsLaptopProduct $finalProdCheck
  Apply-EmailRule -appleFlag $isAppleDevice
  Apply-AddressRule -appleFlag $isAppleDevice

  Write-IntakeProgress 7 'Đang điền ngoại quan, lỗi và ngày hẹn'
  # STEP 4: Tài khoản (always unchecked by default) & Mật khẩu (unchecked ONLY for non-laptop; checked for Laptop/MacBook!)
  if ($chkAccBtn -ne [IntPtr]::Zero) {
    if (-not [SepIntakeEngine]::SetChecked($chkAccBtn, $false)) { $missingFields.Add('Bỏ tích Tài khoản trên SEP') }
  }

  if ($chkPassBtn -ne [IntPtr]::Zero) {
    if ($isLaptopDevice) {
      if (-not [SepIntakeEngine]::SetChecked($chkPassBtn, $true)) { $missingFields.Add('Bật Mật khẩu cho Laptop/MacBook') }
      if ($passIn -and $passEdit -ne [IntPtr]::Zero) {
        [SepIntakeEngine]::FocusAndType($main, $passEdit, $passIn, $false)
      }
    } else {
      # Non-laptop: uncheck Mật khẩu
      if (-not [SepIntakeEngine]::SetChecked($chkPassBtn, $false)) { $missingFields.Add('Bỏ tích Mật khẩu với sản phẩm không phải Laptop') }
    }
  }

  # STEP 5: Lỗi dự kiến (auto-matched from Mô tả lỗi — run BEFORE writing Mô tả lỗi because SEP appends "- <Lỗi>" on change!)
  $resolvedError = Resolve-ExpectedError -faultText $descIn -prodText $finalProdCheck -overrideError $errorIn
  if ($resolvedError -and $errLookup -ne [IntPtr]::Zero) {
    if ([SepIntakeEngine]::SelectSearchLookUp($main, $proc.Id, $errLookup, $resolvedError)) {
      $logs.Add("Đã tích Lỗi dự kiến: $resolvedError")
      Start-Sleep -Milliseconds 450
    }
  }

  # STEP 6: Mô tả lỗi + Câu hẹn mặc định theo Loại dịch vụ (5-7 ngày vs 7-14 ngày) & Ngoại quan
  $activePkgText = ([SepIntakeEngine]::GetAccValue($pkgLookup)).Trim()
  if ($activePkgText -in @('Kiểm tra', 'Loại dịch vụ', '')) { $activePkgText = $resolvedPackage }
  $apptSentence = Get-AppointmentSentence -pkgName $activePkgText

  if ($descEdit -ne [IntPtr]::Zero) {
    $finalDesc = ''
    if ($descIn) {
      if ((Normalize-Text $descIn) -match 'nhan\s*gui\s*trung\s*tam\s*bao\s*hanh') {
        $finalDesc = $descIn
      } else {
        $finalDesc = "$($descIn.TrimEnd('.',' ',';',',')). $apptSentence"
      }
    } elseif (-not $reuseOpen) {
      $finalDesc = $apptSentence
    }
    if ($finalDesc) {
      [SepIntakeEngine]::FocusAndType($main, $descEdit, $finalDesc, $false)
    }
  }

  if ($appearEdit -ne [IntPtr]::Zero) {
    $currentAppearance = [SepIntakeEngine]::ReadFieldSmart($appearEdit, '')
    $appearanceText = if ($appearIn -and $appearIn -ne (Get-IntakeAppearance '')) { $appearIn } else { $currentAppearance }
    [SepIntakeEngine]::FocusAndType($main, $appearEdit, (Get-IntakeAppearance $appearanceText), $false)
  }
  if ($notesIn -and $notesEdit -ne [IntPtr]::Zero) {
    [SepIntakeEngine]::FocusAndType($main, $notesEdit, $notesIn, $false)
  }

  Write-IntakeProgress 8 'Đang điền nơi chuyển và nhân sự trong ca'
  # STEP 7: Chuyển sang = CPSPBH & Bộ phận nhận = Điều phối
  if (-not $reuseOpen) {
    if ($toBranchLookup -ne [IntPtr]::Zero) {
      [void][SepIntakeEngine]::SelectSearchLookUp($main, $proc.Id, $toBranchLookup, 'CPSPBH')
      Start-Sleep -Milliseconds 250
    }
    if ($moveRadio -ne [IntPtr]::Zero) {
      [void][SepIntakeEngine]::SelectRadioOption($main, $moveRadio, 'Điều phối')
    }
  }

  # STEP 8: Nhân sự (Kiểm tra = S03054 cố định; Thu ngân & Quản lý theo ca trực / lựa chọn trên App)
  if (-not $reuseOpen -and $techLookup -ne [IntPtr]::Zero) {
    [void][SepIntakeEngine]::SelectSearchLookUp($main, $proc.Id, $techLookup, $fixedTechCode)
  }
  if ($effectiveCashier -and $cashLookup -ne [IntPtr]::Zero) {
    [void][SepIntakeEngine]::SelectSearchLookUp($main, $proc.Id, $cashLookup, $effectiveCashier)
  }
  if ($effectiveManager -and $mgrLookup -ne [IntPtr]::Zero) {
    [void][SepIntakeEngine]::SelectSearchLookUp($main, $proc.Id, $mgrLookup, $effectiveManager)
  }

  Write-IntakeProgress 9 'Đang kiểm tra lại phiếu vừa điền'
  # STEP 9: Read back actual live state of Phiếu tiếp nhận on SEP.Shell!
  $slaStart = Get-Date
  $appointment = Get-IntakeAppointment -start $slaStart -package $activePkgText
  if (-not [SepIntakeEngine]::SetAppointmentPicker($main, $dueDatePick, $appointment)) {
    $missingFields.Add("Kiểm tra Ngày hẹn trả phải là $($appointment.ToString('dd/MM/yyyy HH:mm'))")
  } else { $filledFields.Add("Ngày hẹn trả khớp Hạn SLA dự kiến: $($appointment.ToString('dd/MM/yyyy HH:mm'))") }
  $livePkgText = [SepIntakeEngine]::GetOnlyAccValue($pkgLookup)
  if ([string]::IsNullOrWhiteSpace($livePkgText) -and $lockedStep1Package) {
    $livePkgText = $lockedStep1Package
  }

  $sepFormState = [ordered]@{
    loai_dich_vu   = $livePkgText
    dien_thoai     = [SepIntakeEngine]::ReadFieldSmart($telEdit, '')
    so_lien_he     = [SepIntakeEngine]::ReadFieldSmart($otherTelEdit, '')
    ho_ten         = [SepIntakeEngine]::ReadFieldSmart($nameEdit, 'Họ và tên')
    email          = [SepIntakeEngine]::ReadFieldSmart($emailEdit, 'Email')
    dia_chi        = [SepIntakeEngine]::ReadFieldSmart($addrEdit, 'Địa chỉ')
    imei           = [SepIntakeEngine]::ReadFieldSmart($imeiEdit, '')
    serial         = [SepIntakeEngine]::ReadFieldSmart($serialEdit, '')
    ten_hang       = [SepIntakeEngine]::ReadFieldSmart($prodEdit, 'Tên hàng')
    so_phieu_ban   = [SepIntakeEngine]::ReadFieldSmart($expEdit, '')
    ngay_ban       = ([SepIntakeEngine]::GetAccValue($buyDatePick)).Trim()
    hen_tra        = ([SepIntakeEngine]::GetAccValue($dueDatePick)).Trim()
    loi_du_kien    = [SepIntakeEngine]::GetOnlyAccValue($errLookup)
    mo_ta_loi      = [SepIntakeEngine]::ReadFieldSmart($descEdit, '')
    ngoai_quan     = [SepIntakeEngine]::ReadFieldSmart($appearEdit, '')
    mat_khau       = [SepIntakeEngine]::ReadFieldSmart($passEdit, '')
    mat_khau_chk   = [SepIntakeEngine]::IsChecked($chkPassBtn)
    tai_khoan      = [SepIntakeEngine]::ReadFieldSmart($accEdit, '')
    tai_khoan_chk  = [SepIntakeEngine]::IsChecked($chkAccBtn)
    chuyen_sang    = [SepIntakeEngine]::GetOnlyAccValue($toBranchLookup)
    bo_phan_nhan   = [SepIntakeEngine]::GetSelectedRadioOption($moveRadio)
    kiem_tra       = [SepIntakeEngine]::GetOnlyAccValue($techLookup)
    thu_ngan       = [SepIntakeEngine]::GetOnlyAccValue($cashLookup)
    quan_ly        = [SepIntakeEngine]::GetOnlyAccValue($mgrLookup)
    is_apple       = $isAppleDevice
    is_laptop      = $isLaptopDevice
  }

  if ($sepFormState.loai_dich_vu -in @('Kiểm tra', 'Loại dịch vụ')) { $sepFormState.loai_dich_vu = '' }
  if ($sepFormState.loi_du_kien -eq 'Lỗi dự kiến') { $sepFormState.loi_du_kien = '' }
  if ($sepFormState.chuyen_sang -eq 'Chuyển sang') { $sepFormState.chuyen_sang = '' }
  if ($sepFormState.kiem_tra -eq 'Kiểm tra') { $sepFormState.kiem_tra = '' }
  if ($sepFormState.thu_ngan -eq 'Thu ngân') { $sepFormState.thu_ngan = '' }
  if ($sepFormState.quan_ly -eq 'Quản lý') { $sepFormState.quan_ly = '' }

  # Summarize filled vs remaining manual checklist
  if ($sepFormState.loai_dich_vu) { $filledFields.Add("Loại dịch vụ: $($sepFormState.loai_dich_vu)") } else { $missingFields.Add("Loại dịch vụ") }
  if ($sepFormState.dien_thoai)   { $filledFields.Add("Điện thoại: $($sepFormState.dien_thoai)") } else { $missingFields.Add("Điện thoại khách hàng") }
  if ($sepFormState.so_lien_he)   { $filledFields.Add("Số liên hệ: $($sepFormState.so_lien_he)") } else { $missingFields.Add("Số điện thoại liên hệ") }
  if ($sepFormState.ho_ten)       { $filledFields.Add("Khách hàng: $($sepFormState.ho_ten)") } else { $missingFields.Add("Họ và tên khách hàng") }
  if ($isAppleDevice) {
    if (-not $sepFormState.email -or $sepFormState.email -match '@cps\.mail\.com$|^null@gmail\.com$') {
      $missingFields.Add("Email chính xác của khách (bắt buộc với thiết bị Apple)")
    } else {
      $filledFields.Add("Email (Apple - cần xác nhận lại với khách): $($sepFormState.email)")
    }
  } elseif ($sepFormState.email) {
    $filledFields.Add("Email: $($sepFormState.email)")
  }
  if ($sepFormState.dia_chi)      { $filledFields.Add("Địa chỉ: $($sepFormState.dia_chi)") } else { $missingFields.Add("Địa chỉ khách hàng") }
  if (-not $isAppleDevice -and $sepFormState.dia_chi -ne 'TP Hồ Chí Minh') { $missingFields.Add('Địa chỉ chưa đúng TP Hồ Chí Minh. Nếu SEP đã khóa ô, cần kiểm tra lại trước khi lưu.') }
  if ($sepFormState.so_phieu_ban) { $filledFields.Add("Số phiếu bán: $($sepFormState.so_phieu_ban)") }
  if ($sepFormState.ten_hang)     { $filledFields.Add("Tên hàng: $($sepFormState.ten_hang)") } else { $missingFields.Add("Tên hàng / Vật tư") }
  if ($sepFormState.ngay_ban)     { $filledFields.Add("Ngày bán: $($sepFormState.ngay_ban)") } else { $missingFields.Add("Ngày bán") }
  if ($sepFormState.imei)         { $filledFields.Add("IMEI: $($sepFormState.imei)") }
  if ($sepFormState.serial)       { $filledFields.Add("Serial: $($sepFormState.serial)") }
  if (-not $sepFormState.imei -and -not $sepFormState.serial) { $missingFields.Add("IMEI hoặc Serial (nếu SP quản lý S/N)") }

  if ($sepFormState.loi_du_kien)  { $filledFields.Add("Lỗi dự kiến: $($sepFormState.loi_du_kien)") } else { $missingFields.Add("Tích chọn Lỗi dự kiến") }
  if ($sepFormState.mo_ta_loi) {
    if (-not $descIn) {
      $filledFields.Add("Câu hẹn mặc định (đã điền sẵn trong Mô tả lỗi)")
      $missingFields.Add("Gõ thêm chi tiết biểu hiện lỗi vào đầu ô Mô tả lỗi")
    } else {
      $filledFields.Add("Mô tả lỗi + Câu hẹn chuẩn: $($sepFormState.mo_ta_loi)")
    }
  } else {
    $missingFields.Add("Mô tả lỗi")
  }
  if ($sepFormState.ngoai_quan)   { $filledFields.Add("Ngoại quan: $($sepFormState.ngoai_quan)") } else { $missingFields.Add("Tình trạng ngoại quan máy") }

  if (-not $sepFormState.tai_khoan_chk) { $filledFields.Add("Tài khoản: Đã bỏ tích") }
  if ($isLaptopDevice) {
    if ($sepFormState.mat_khau) { $filledFields.Add("Mật khẩu Laptop/MacBook: $($sepFormState.mat_khau)") }
    else { $missingFields.Add("Mật khẩu màn hình (thiết bị Laptop / MacBook)") }
  } elseif (-not $sepFormState.mat_khau_chk) {
    $filledFields.Add("Mật khẩu: Đã bỏ tích (không phải Laptop)")
  }

  if ($sepFormState.chuyen_sang)  { $filledFields.Add("Chuyển sang: $($sepFormState.chuyen_sang) -> $($sepFormState.bo_phan_nhan)") }
  else { $missingFields.Add("Chuyển sang CPSPBH (Điều phối)") }

  if ($sepFormState.kiem_tra)     { $filledFields.Add("NV Kiểm tra: $($sepFormState.kiem_tra)") } else { $missingFields.Add("NV Kiểm tra (S03054)") }
  if ($sepFormState.thu_ngan)     { $filledFields.Add("NV Thu ngân: $($sepFormState.thu_ngan)") } else { $missingFields.Add("NV Thu ngân") }
  if ($sepFormState.quan_ly)      { $filledFields.Add("NV Quản lý: $($sepFormState.quan_ly)") }   else { $missingFields.Add("NV Quản lý") }

  $missingFields.Add("Đính kèm hình ảnh / video tiếp nhận trước khi bấm Lưu")
}

$outputObj = [ordered]@{
  ok                 = $true
  mode               = $mode
  timestamp          = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
  resolvedPackage    = $resolvedPackage
  packageReason      = $pkgReason
  suggestedPackage   = $suggestedPackage
  suggestedPkgReason = $suggestedPkgReason
  resolvedError      = $resolvedError
  autoStaff       = $autoStaff
  customer        = $customer
  matchedPurchase = $matchedPurchase
  requiresProductChoice = $requiresProductChoice
  purchases       = @($purchases)
  previousSos     = @($prevSos)
  sepFormState    = $sepFormState
  filledFields    = $filledFields
  missingFields   = $missingFields
  logs            = $logs
}

$jsonOut = $outputObj | ConvertTo-Json -Depth 8
[System.IO.File]::WriteAllText($OutJsonPath, $jsonOut, [System.Text.UTF8Encoding]::new($false))
Write-Output "INTAKE_OK | mode=$mode | pkg=$resolvedPackage | err=$resolvedError | filled=$($filledFields.Count) | missing=$($missingFields.Count)"
