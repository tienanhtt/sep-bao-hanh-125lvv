param(
  [Parameter(Mandatory = $true)]
  [string[]]$ProductNames,
  [switch]$AutoOpenTabs
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms

$code = @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

public class SepStockAuto {
    public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr hWndParent, EnumWindowsProc lpEnumFunc, IntPtr lParam);
    [DllImport("user32.dll")] public static extern IntPtr GetParent(IntPtr hWnd);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr hWnd, StringBuilder lpClassName, int nMaxCount);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);
    [DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId();
    [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint idAttach, uint idAttachTo, bool fAttach);
    [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int X, int Y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint dwFlags, uint dx, uint dy, uint dwData, UIntPtr dwExtraInfo);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr hWnd, uint Msg, IntPtr wParam, string lParam);
    [DllImport("oleacc.dll")] public static extern int AccessibleObjectFromWindow(IntPtr hwnd, uint id, ref Guid iid, [MarshalAs(UnmanagedType.Interface)] out object ppvObject);
    [DllImport("oleacc.dll")] public static extern int AccessibleChildren(Accessibility.IAccessible paccContainer, int iChildStart, int cChildren, [Out] object[] rgvarChildren, out int pcObtained);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }

    const uint WM_SETTEXT = 0x000C;
    const uint MOUSEEVENTF_LEFTDOWN = 0x0002;
    const uint MOUSEEVENTF_LEFTUP   = 0x0004;

    public class GridInfo {
        public IntPtr Hwnd;
        public string Kind; // "SHOP" or "V2"
        public bool Visible;
        public string[] Headers;
    }

    public static void ClickAt(int x, int y) {
        SetCursorPos(x, y);
        Thread.Sleep(60);
        mouse_event(MOUSEEVENTF_LEFTDOWN, 0, 0, 0, UIntPtr.Zero);
        Thread.Sleep(40);
        mouse_event(MOUSEEVENTF_LEFTUP, 0, 0, 0, UIntPtr.Zero);
    }

    public static void ForceForeground(IntPtr mainHwnd) {
        if (IsIconic(mainHwnd)) ShowWindow(mainHwnd, 3);
        keybd_event(0x12, 0, 0, UIntPtr.Zero);
        keybd_event(0x12, 0, 2, UIntPtr.Zero);
        IntPtr fg = GetForegroundWindow();
        uint dummy; uint fgT = (fg != IntPtr.Zero) ? GetWindowThreadProcessId(fg, out dummy) : 0;
        uint curT = GetCurrentThreadId();
        bool att = false;
        try {
            if (fgT != 0 && fgT != curT) att = AttachThreadInput(fgT, curT, true);
            BringWindowToTop(mainHwnd);
            SetForegroundWindow(mainHwnd);
        } finally { if (att) AttachThreadInput(fgT, curT, false); }
        Thread.Sleep(220);
    }

    public static IntPtr FindMainWindow(int pid) {
        IntPtr best = IntPtr.Zero;
        EnumWindows((h, l) => {
            uint wpid = 0; GetWindowThreadProcessId(h, out wpid);
            if ((int)wpid != pid) return true;
            var sb = new StringBuilder(256); GetWindowText(h, sb, 256);
            if (sb.ToString().IndexOf("SEP -", StringComparison.OrdinalIgnoreCase) >= 0) { best = h; return false; }
            return true;
        }, IntPtr.Zero);
        return best;
    }

    public static List<GridInfo> FindStockGrids(IntPtr mainHwnd) {
        var found = new List<GridInfo>();
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        EnumChildWindows(mainHwnd, (h, l) => {
            RECT r; GetWindowRect(h, out r);
            if ((r.Right - r.Left) < 400 || (r.Bottom - r.Top) < 200) return true;
            object o;
            if (AccessibleObjectFromWindow(h, 0xFFFFFFFC, ref iid, out o) == 0 && o != null) {
                var a = (Accessibility.IAccessible)o;
                int n = 0; try { n = a.accChildCount; } catch {}
                if (n >= 4 && n <= 14) {
                    var kids = new object[n]; int g = 0;
                    if (AccessibleChildren(a, 0, n, kids, out g) == 0) {
                        for (int i = 0; i < g; i++) {
                            var ka = kids[i] as Accessibility.IAccessible;
                            if (ka == null) continue;
                            string nm = ""; try { nm = ka.get_accName(0) ?? ""; } catch {}
                            if (nm == "Vùng Tiêu đề đầu") {
                                int hc = 0; try { hc = ka.accChildCount; } catch {}
                                if (hc >= 10) {
                                    var hk = new object[hc]; int hg = 0;
                                    AccessibleChildren(ka, 0, hc, hk, out hg);
                                    var hdrs = new string[hg];
                                    bool has125 = false, hasKd = false, hasTonKd = false;
                                    for (int c = 0; c < hg; c++) {
                                        var ca = hk[c] as Accessibility.IAccessible;
                                        string cn = ""; try { cn = ca != null ? (ca.get_accName(0) ?? "") : ""; } catch {}
                                        hdrs[c] = cn;
                                        if (cn.Contains("125LVV")) has125 = true;
                                        if (cn == "K.dụng" || cn == "Khả dụng") hasKd = true;
                                        if (cn == "Tồn khả dụng") hasTonKd = true;
                                    }
                                    if (hasTonKd && hc >= 20) {
                                        found.Add(new GridInfo { Hwnd = h, Kind = "V2", Visible = IsWindowVisible(h), Headers = hdrs });
                                    } else if (has125 && hasKd && hc <= 25) {
                                        found.Add(new GridInfo { Hwnd = h, Kind = "SHOP", Visible = IsWindowVisible(h), Headers = hdrs });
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

    public static bool ActivateExistingTab(IntPtr mainHwnd, string tabName) {
        ForceForeground(mainHwnd);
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
                    Accessibility.IAccessible tabMatch = FindTabAcc(bar, tabName, 0);
                    if (tabMatch != null) {
                        int tx=0, ty=0, tw=0, th=0;
                        try { tabMatch.accLocation(out tx, out ty, out tw, out th, 0); } catch {}
                        if (tw > 0 && th > 0) {
                            int mx = tx + tw / 2;
                            int my = ty + th / 2;
                            int clickX = r.Left + (int)Math.Round((double)(mx - bx) * (r.Right - r.Left) / bw);
                            int clickY = r.Top  + (int)Math.Round((double)(my - by) * (r.Bottom - r.Top) / bh);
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

    static Accessibility.IAccessible FindTabAcc(Accessibility.IAccessible a, string targetName, int depth) {
        if (a == null || depth > 3) return null;
        string nm = ""; int role = 0;
        try { nm = a.get_accName(0) ?? ""; } catch {}
        try { role = Convert.ToInt32(a.get_accRole(0)); } catch {}
        if (role == 37 && nm.Trim().Equals(targetName, StringComparison.OrdinalIgnoreCase)) return a;
        int cc = 0; try { cc = a.accChildCount; } catch {}
        if (cc <= 0) return null;
        int take = Math.Min(cc, 30);
        var k = new object[take]; int g = 0;
        if (AccessibleChildren(a, 0, take, k, out g) == 0) {
            for (int i = 0; i < g; i++) {
                var ka = k[i] as Accessibility.IAccessible;
                var found = FindTabAcc(ka, targetName, depth + 1);
                if (found != null) return found;
            }
        }
        return null;
    }

    public static bool EnsureTabOpen(IntPtr mainHwnd, string tabName) {
        if (ActivateExistingTab(mainHwnd, tabName)) return true;
        return OpenTonKhoMenuItem(mainHwnd, tabName);
    }

    public static void ClickLamMoi(IntPtr mainHwnd, int waitMs) {
        ForceForeground(mainHwnd);
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        bool clicked = false;
        EnumChildWindows(mainHwnd, (h, l) => {
            var t = new StringBuilder(128); GetWindowText(h, t, 128);
            if (t.ToString() == "Commands Bar") {
                object o;
                if (AccessibleObjectFromWindow(h, 0xFFFFFFFC, ref iid, out o) == 0 && o != null) {
                    var a = (Accessibility.IAccessible)o; int n = a.accChildCount; var k = new object[n]; int g = 0;
                    AccessibleChildren(a, 0, n, k, out g);
                    for (int i = 0; i < g; i++) {
                        var ka = k[i] as Accessibility.IAccessible;
                        if (ka != null && (ka.get_accName(0) ?? "") == "Làm mới") {
                            ka.accDoDefaultAction(0);
                            clicked = true;
                            break;
                        }
                    }
                }
                return false;
            }
            return true;
        }, IntPtr.Zero);
        if (!clicked) {
            System.Windows.Forms.SendKeys.SendWait("{F5}");
        }
        Thread.Sleep(waitMs);
    }

    public static bool ClearTopTenHang(IntPtr mainHwnd) {
        IntPtr labelHwnd = IntPtr.Zero;
        RECT labelRect = new RECT();
        EnumChildWindows(mainHwnd, (h, l) => {
            if (!IsWindowVisible(h)) return true;
            var t = new StringBuilder(128); GetWindowText(h, t, 128);
            if (t.ToString() == "Tên hàng") {
                RECT r; GetWindowRect(h, out r);
                if (r.Left >= 200 && r.Top >= 120 && r.Top <= 260) {
                    labelHwnd = h; labelRect = r; return false;
                }
            }
            return true;
        }, IntPtr.Zero);
        if (labelHwnd == IntPtr.Zero) return false;
        IntPtr parent = GetParent(labelHwnd);
        IntPtr editHwnd = IntPtr.Zero;
        int bestDist = 99999;
        EnumChildWindows(parent, (h, l) => {
            if (!IsWindowVisible(h)) return true;
            var cls = new StringBuilder(256); GetClassName(h, cls, 256);
            if (cls.ToString().IndexOf("EDIT", StringComparison.OrdinalIgnoreCase) >= 0) {
                RECT r; GetWindowRect(h, out r);
                if (Math.Abs(r.Top - labelRect.Top) <= 14 && r.Left >= labelRect.Right - 5) {
                    int d = r.Left - labelRect.Right;
                    if (d < bestDist) { bestDist = d; editHwnd = h; }
                }
            }
            return true;
        }, IntPtr.Zero);
        if (editHwnd == IntPtr.Zero) return false;
        SendMessage(editHwnd, WM_SETTEXT, IntPtr.Zero, "");
        Thread.Sleep(100);
        return true;
    }

    public static bool SetShopGridColumnFilter(IntPtr mainHwnd, IntPtr gridHwnd, string productName) {
        ForceForeground(mainHwnd);
        RECT r; GetWindowRect(gridHwnd, out r);
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        object o;
        if (AccessibleObjectFromWindow(gridHwnd, 0xFFFFFFFC, ref iid, out o) != 0 || o == null) return false;
        var a = (Accessibility.IAccessible)o;
        int gx=0, gy=0, gw=0, gh=0;
        try { a.accLocation(out gx, out gy, out gw, out gh, 0); } catch {}
        if (gw <= 0 || gh <= 0) return false;

        int cc = 0; try { cc = a.accChildCount; } catch {}
        var k = new object[cc]; int g = 0;
        if (AccessibleChildren(a, 0, cc, k, out g) != 0) return false;
        Accessibility.IAccessible filterRow = null;
        for (int i = 0; i < g; i++) {
            var ka = k[i] as Accessibility.IAccessible;
            if (ka == null) continue;
            string nm = ""; try { nm = ka.get_accName(0) ?? ""; } catch {}
            if (nm == "Dòng Lọc" || nm == "Filter Row") { filterRow = ka; break; }
        }
        if (filterRow == null) return false;

        int fc = 0; try { fc = filterRow.accChildCount; } catch {}
        var fk = new object[fc]; int fg = 0;
        if (AccessibleChildren(filterRow, 0, fc, fk, out fg) != 0) return false;
        Accessibility.IAccessible tenHangCell = null;
        for (int i = 0; i < fg; i++) {
            var fa = fk[i] as Accessibility.IAccessible;
            if (fa == null) continue;
            string fn = ""; try { fn = fa.get_accName(0) ?? ""; } catch {}
            if (fn.IndexOf("Tên hàng", StringComparison.OrdinalIgnoreCase) >= 0) { tenHangCell = fa; break; }
        }
        if (tenHangCell == null && fg > 2) tenHangCell = fk[2] as Accessibility.IAccessible;
        if (tenHangCell == null) return false;

        int fx=0, fy=0, fw=0, fh=0;
        try { tenHangCell.accLocation(out fx, out fy, out fw, out fh, 0); } catch {}
        if (fw <= 0 || fh <= 0) return false;

        int mx = fx + fw / 2;
        int my = fy + fh / 2;
        int clickX = r.Left + (int)Math.Round((double)(mx - gx) * (r.Right - r.Left) / gw);
        int clickY = r.Top  + (int)Math.Round((double)(my - gy) * (r.Bottom - r.Top) / gh);
        ClickAt(clickX, clickY);
        Thread.Sleep(180);

        if (string.IsNullOrEmpty(productName)) {
            System.Windows.Forms.SendKeys.SendWait("^a{BACKSPACE}");
        } else {
            bool pasted = false;
            for (int rtry = 0; rtry < 6 && !pasted; rtry++) {
                try {
                    System.Windows.Forms.Clipboard.SetDataObject(productName, true, 5, 80);
                    pasted = true;
                } catch { Thread.Sleep(120); }
            }
            if (pasted) {
                Thread.Sleep(60);
                System.Windows.Forms.SendKeys.SendWait("^a^v");
            }
        }
        Thread.Sleep(450);
        return true;
    }

    public static bool OpenTonKhoMenuItem(IntPtr mainHwnd, string itemName) {
        ForceForeground(mainHwnd);
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        // 1. Click KHO HÀNG on navBar
        EnumChildWindows(mainHwnd, (h, l) => {
            var t = new StringBuilder(128); GetWindowText(h, t, 128);
            if (t.ToString() == "navBar") {
                object o;
                if (AccessibleObjectFromWindow(h, 0xFFFFFFFC, ref iid, out o) == 0 && o != null) {
                    var a = (Accessibility.IAccessible)o; int n = a.accChildCount; var k = new object[n]; int g = 0;
                    AccessibleChildren(a, 0, n, k, out g);
                    for (int i = 0; i < g; i++) {
                        var ka = k[i] as Accessibility.IAccessible;
                        if (ka != null && (ka.get_accName(0) ?? "") == "KHO HÀNG") {
                            ka.accDoDefaultAction(0);
                            Thread.Sleep(350);
                            break;
                        }
                    }
                }
                return false;
            }
            return true;
        }, IntPtr.Zero);

        // 2. Find "Tồn kho" header in left sidebar and ensure its submenu list below it is expanded
        IntPtr tonKhoHdr = IntPtr.Zero;
        EnumChildWindows(mainHwnd, (h, l) => {
            if (!IsWindowVisible(h)) return true;
            RECT r; GetWindowRect(h, out r);
            var t = new StringBuilder(128); GetWindowText(h, t, 128);
            if (r.Left < 240 && t.ToString() == "Tồn kho") { tonKhoHdr = h; return false; }
            return true;
        }, IntPtr.Zero);
        if (tonKhoHdr == IntPtr.Zero) return false;

        // Check if submenu item already accessible in any child right below Tồn kho
        for (int attempt = 0; attempt < 2; attempt++) {
            bool clicked = false;
            EnumChildWindows(mainHwnd, (h, l) => {
                if (!IsWindowVisible(h) || clicked) return true;
                RECT r; GetWindowRect(h, out r);
                if (r.Left < 240 && (r.Bottom - r.Top) >= 80 && (r.Right - r.Left) <= 240) {
                    object o;
                    if (AccessibleObjectFromWindow(h, 0xFFFFFFFC, ref iid, out o) == 0 && o != null) {
                        var a = (Accessibility.IAccessible)o;
                        int cc = 0; try { cc = a.accChildCount; } catch {}
                        if (cc >= 3 && cc <= 15) {
                            var k = new object[cc]; int g = 0;
                            if (AccessibleChildren(a, 0, cc, k, out g) == 0) {
                                for (int i = 0; i < g; i++) {
                                    var ka = k[i] as Accessibility.IAccessible;
                                    if (ka != null && (ka.get_accName(0) ?? "") == itemName) {
                                        int x=0,y=0,w=0,ht=0;
                                        try { ka.accLocation(out x, out y, out w, out ht, 0); } catch {}
                                        // Use logical window rect + relative offset to avoid DPI mismatch
                                        int rowH = (r.Bottom - r.Top) / Math.Max(1, g);
                                        int clickX = r.Left + 80;
                                        int clickY = r.Top + (i * rowH) + (rowH / 2);
                                        ClickAt(clickX, clickY);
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
            if (clicked) { Thread.Sleep(1200); return true; }
            // Expand Tồn kho header if not yet expanded
            RECT tr; GetWindowRect(tonKhoHdr, out tr);
            ClickAt(tr.Left + 80, tr.Top + 18);
            Thread.Sleep(400);
        }
        return false;
    }

    public static bool SetTenHangAndRefresh(IntPtr mainHwnd, string productName) {
        ForceForeground(mainHwnd);
        IntPtr labelHwnd = IntPtr.Zero;
        RECT labelRect = new RECT();
        EnumChildWindows(mainHwnd, (h, l) => {
            if (!IsWindowVisible(h)) return true;
            var t = new StringBuilder(128); GetWindowText(h, t, 128);
            if (t.ToString() == "Tên hàng") {
                RECT r; GetWindowRect(h, out r);
                if (r.Left >= 200 && r.Top >= 120 && r.Top <= 260) {
                    labelHwnd = h; labelRect = r; return false;
                }
            }
            return true;
        }, IntPtr.Zero);
        if (labelHwnd == IntPtr.Zero) return false;

        IntPtr parent = GetParent(labelHwnd);
        IntPtr editHwnd = IntPtr.Zero;
        int bestDist = 99999;
        EnumChildWindows(parent, (h, l) => {
            if (!IsWindowVisible(h)) return true;
            var cls = new StringBuilder(256); GetClassName(h, cls, 256);
            if (cls.ToString().IndexOf("EDIT", StringComparison.OrdinalIgnoreCase) >= 0) {
                RECT r; GetWindowRect(h, out r);
                if (Math.Abs(r.Top - labelRect.Top) <= 14 && r.Left >= labelRect.Right - 5) {
                    int d = r.Left - labelRect.Right;
                    if (d < bestDist) { bestDist = d; editHwnd = h; }
                }
            }
            return true;
        }, IntPtr.Zero);

        if (editHwnd == IntPtr.Zero) return false;
        SendMessage(editHwnd, WM_SETTEXT, IntPtr.Zero, productName);
        Thread.Sleep(200);

        // Click Làm mới on Commands Bar (fallback F5)
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        bool clicked = false;
        EnumChildWindows(mainHwnd, (h, l) => {
            var t = new StringBuilder(128); GetWindowText(h, t, 128);
            if (t.ToString() == "Commands Bar") {
                object o;
                if (AccessibleObjectFromWindow(h, 0xFFFFFFFC, ref iid, out o) == 0 && o != null) {
                    var a = (Accessibility.IAccessible)o; int n = a.accChildCount; var k = new object[n]; int g = 0;
                    AccessibleChildren(a, 0, n, k, out g);
                    for (int i = 0; i < g; i++) {
                        var ka = k[i] as Accessibility.IAccessible;
                        if (ka != null && (ka.get_accName(0) ?? "") == "Làm mới") {
                            ka.accDoDefaultAction(0);
                            clicked = true;
                            break;
                        }
                    }
                }
                return false;
            }
            return true;
        }, IntPtr.Zero);
        if (!clicked) {
            System.Windows.Forms.SendKeys.SendWait("{F5}");
        }
        Thread.Sleep(3500);
        return true;
    }

    public static bool SelectAllShopsInV2(IntPtr mainHwnd, int pid) {
        ForceForeground(mainHwnd);
        // Find visible "Kho hàng" label in V2 filter panel
        IntPtr khoLabel = IntPtr.Zero;
        RECT khoRect = new RECT();
        EnumChildWindows(mainHwnd, (h, l) => {
            if (!IsWindowVisible(h)) return true;
            var t = new StringBuilder(128); GetWindowText(h, t, 128);
            if (t.ToString() == "Kho hàng") {
                RECT r; GetWindowRect(h, out r);
                if (r.Left >= 200 && r.Top >= 110 && r.Top <= 240) {
                    khoLabel = h; khoRect = r; return false;
                }
            }
            return true;
        }, IntPtr.Zero);
        if (khoLabel == IntPtr.Zero) return false;

        // Find the dropdown control right beside "Kho hàng"
        IntPtr parent = GetParent(khoLabel);
        IntPtr comboHwnd = IntPtr.Zero;
        RECT comboRect = new RECT();
        int bestDist = 99999;
        EnumChildWindows(parent, (h, l) => {
            if (!IsWindowVisible(h) || h == khoLabel) return true;
            RECT r; GetWindowRect(h, out r);
            if (Math.Abs(r.Top - khoRect.Top) <= 14 && r.Left >= khoRect.Right - 5 && (r.Right - r.Left) >= 80) {
                int d = r.Left - khoRect.Right;
                if (d < bestDist) { bestDist = d; comboHwnd = h; comboRect = r; }
            }
            return true;
        }, IntPtr.Zero);
        if (comboHwnd == IntPtr.Zero) return false;

        // Click dropdown arrow at right end of Kho hàng control
        ClickAt(comboRect.Right - 10, comboRect.Top + (comboRect.Bottom - comboRect.Top) / 2);
        Thread.Sleep(550);

        // Find popup window belonging to SEP and check "Chọn/ Xoá tất cả" (2nd Chọn box in popup grid)
        IntPtr popupHwnd = IntPtr.Zero;
        EnumWindows((h, l) => {
            if (!IsWindowVisible(h) || h == mainHwnd) return true;
            uint wpid = 0; GetWindowThreadProcessId(h, out wpid);
            if ((int)wpid != pid) return true;
            RECT pr; GetWindowRect(h, out pr);
            var cls = new StringBuilder(128); GetClassName(h, cls, 128);
            if (cls.ToString().IndexOf("SysShadow", StringComparison.OrdinalIgnoreCase) >= 0) return true;
            if ((pr.Right - pr.Left) >= 200 && (pr.Bottom - pr.Top) >= 150 && pr.Top >= comboRect.Top) {
                popupHwnd = h;
                return false;
            }
            return true;
        }, IntPtr.Zero);

        if (popupHwnd != IntPtr.Zero) {
            Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
            bool handled = false;
            EnumChildWindows(popupHwnd, (ch, cl) => {
                if (!IsWindowVisible(ch) || handled) return true;
                RECT cr; GetWindowRect(ch, out cr);
                if ((cr.Right - cr.Left) < 300 || (cr.Bottom - cr.Top) < 150) return true;
                object po;
                if (AccessibleObjectFromWindow(ch, 0xFFFFFFFC, ref iid, out po) == 0 && po != null) {
                    var gridAcc = (Accessibility.IAccessible)po;
                    int gx=0, gy=0, gw=0, gh=0;
                    try { gridAcc.accLocation(out gx, out gy, out gw, out gh, 0); } catch {}
                    if (gw <= 0 || gh <= 0) return true;
                    int cc = 0; try { cc = gridAcc.accChildCount; } catch {}
                    if (cc < 2) return true;
                    var gk = new object[cc]; int gg = 0;
                    if (AccessibleChildren(gridAcc, 0, cc, gk, out gg) != 0) return true;
                    Accessibility.IAccessible hdrPanel = null;
                    Accessibility.IAccessible dataPanel = null;
                    for (int i = 0; i < gg; i++) {
                        var ga = gk[i] as Accessibility.IAccessible;
                        if (ga == null) continue;
                        string gn = ""; try { gn = ga.get_accName(0) ?? ""; } catch {}
                        if (gn == "Vùng Tiêu đề đầu" || gn == "Header Panel") hdrPanel = ga;
                        if (gn == "Vùng Dữ liệu" || gn == "Data Panel") dataPanel = ga;
                    }
                    if (hdrPanel != null && dataPanel != null && dataPanel.accChildCount > 0) {
                        int chonX = gx + 85, chonW = 90;
                        var hk = new object[Math.Min(hdrPanel.accChildCount, 8)]; int hg = 0;
                        if (AccessibleChildren(hdrPanel, 0, hk.Length, hk, out hg) == 0 && hg > 0) {
                            var h0 = hk[0] as Accessibility.IAccessible;
                            if (h0 != null) {
                                int hx=0, hy=0, hw=0, hh=0;
                                try { h0.accLocation(out hx, out hy, out hw, out hh, 0); if (hw > 0) { chonX = hx; chonW = hw; } } catch {}
                            }
                        }
                        var dk = new object[1]; int dg = 0;
                        if (AccessibleChildren(dataPanel, 0, 1, dk, out dg) == 0 && dg > 0) {
                            var row0 = dk[0] as Accessibility.IAccessible;
                            if (row0 != null) {
                                string rv = ""; try { rv = row0.get_accValue(0) ?? ""; } catch {}
                                int rx=0, ry=0, rw=0, rh=0;
                                try { row0.accLocation(out rx, out ry, out rw, out rh, 0); } catch {}
                                if (rv.StartsWith("Không được đánh dấu", StringComparison.OrdinalIgnoreCase) && rh > 0) {
                                    int mx = chonX + chonW / 2;
                                    int my = ry + rh / 2;
                                    int clickX = cr.Left + (int)Math.Round((double)(mx - gx) * (cr.Right - cr.Left) / gw);
                                    int clickY = cr.Top  + (int)Math.Round((double)(my - gy) * (cr.Bottom - cr.Top) / gh);
                                    ClickAt(clickX, clickY);
                                    Thread.Sleep(450);
                                }
                                handled = true;
                                return false;
                            }
                        }
                    }
                }
                return true;
            }, IntPtr.Zero);

            // Close dropdown by clicking combo arrow again
            ClickAt(comboRect.Right - 10, comboRect.Top + (comboRect.Bottom - comboRect.Top) / 2);
            Thread.Sleep(300);
            return handled;
        }
        return false;
    }

    static void FindChecks(Accessibility.IAccessible a, int d, List<Accessibility.IAccessible> res) {
        if (d > 5 || res.Count >= 6) return;
        string nm = ""; object role = null; int cc = 0;
        try { nm = a.get_accName(0) ?? ""; } catch {}
        try { role = a.get_accRole(0); } catch {}
        try { cc = a.accChildCount; } catch {}
        if ((role != null && role.ToString() == "44") || nm.Trim().Equals("Chọn", StringComparison.OrdinalIgnoreCase)) {
            res.Add(a);
        }
        if (cc <= 0) return;
        var k = new object[Math.Min(cc, 25)]; int g = 0;
        if (AccessibleChildren(a, 0, k.Length, k, out g) == 0) {
            for (int i = 0; i < g; i++) {
                var ka = k[i] as Accessibility.IAccessible;
                if (ka != null) FindChecks(ka, d + 1, res);
            }
        }
    }

    public static List<string[]> ReadRows(IntPtr gridHwnd, int[] colIndices) {
        var rows = new List<string[]>();
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        object o;
        if (AccessibleObjectFromWindow(gridHwnd, 0xFFFFFFFC, ref iid, out o) != 0 || o == null) return rows;
        var a = (Accessibility.IAccessible)o;
        int n = a.accChildCount; var kids = new object[n]; int g = 0;
        AccessibleChildren(a, 0, n, kids, out g);
        Accessibility.IAccessible dataAcc = null;
        for (int i = 0; i < g; i++) {
            var ka = kids[i] as Accessibility.IAccessible;
            if (ka != null && (ka.get_accName(0) ?? "") == "Vùng Dữ liệu") { dataAcc = ka; break; }
        }
        if (dataAcc == null) return rows;
        int rc = dataAcc.accChildCount;
        var rk = new object[rc]; int rg = 0;
        AccessibleChildren(dataAcc, 0, rc, rk, out rg);
        int maxIdx = 0; foreach (int idx in colIndices) if (idx > maxIdx) maxIdx = idx;
        for (int r = 0; r < rg; r++) {
            var ra = rk[r] as Accessibility.IAccessible;
            if (ra == null) continue;
            int cc = 0; try { cc = ra.accChildCount; } catch {}
            int need = Math.Min(cc, maxIdx + 1);
            var ck = new object[need]; int cg = 0;
            AccessibleChildren(ra, 0, need, ck, out cg);
            var vals = new string[colIndices.Length];
            for (int k = 0; k < colIndices.Length; k++) {
                int idx = colIndices[k];
                string cv = "";
                if (idx < cg) {
                    var ca = ck[idx] as Accessibility.IAccessible;
                    if (ca != null) { try { cv = ca.get_accValue(0) ?? ""; } catch {} }
                }
                vals[k] = cv.Trim();
            }
            rows.Add(vals);
        }
        return rows;
    }

    public static List<string[]> ReadAllCells(IntPtr gridHwnd, int maxCols) {
        var idx = new int[maxCols];
        for (int i = 0; i < maxCols; i++) idx[i] = i;
        return ReadRows(gridHwnd, idx);
    }
}
"@
Add-Type -TypeDefinition $code -ReferencedAssemblies @('Accessibility.dll', 'System.Windows.Forms.dll')

function Parse-IntQty([string]$s) {
  if ([string]::IsNullOrWhiteSpace($s)) { return 0 }
  $clean = ($s -replace '[^\d-]', '')
  $v = 0
  if ([int]::TryParse($clean, [ref]$v)) { return [Math]::Max(0, $v) }
  return 0
}

$proc = Get-Process -Name 'SEP.Shell' -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $proc) { Write-Output '{}'; exit 0 }
$sepMainHwnd = [SepStockAuto]::FindMainWindow($proc.Id)
if ($sepMainHwnd -eq [IntPtr]::Zero) { $sepMainHwnd = $proc.MainWindowHandle }

$internalColsRegex = '(?i)MUONMAY|THPK|KHO\.DC|EVENT|ONL|125LVV|^URL$|^TỔNG|^GIÁ|^MÃ|^TÊN'
$results = @{}
$uniqueProducts = @($ProductNames | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique)
if ($uniqueProducts.Count -eq 0) { Write-Output '{}'; exit 0 }

$parseQuery = {
  param([string]$entry)
  if ($entry -match '^([^|]+)\|(.+)$') {
    return [pscustomobject]@{ Key = $entry; Sku = $Matches[1].Trim().ToUpper(); Name = $Matches[2].Trim() }
  }
  return [pscustomobject]@{ Key = $entry; Sku = ''; Name = $entry.Trim() }
}

$matchShopRow = {
  param($rows, [string]$targetSku, [string]$targetName)
  $best = $null
  if (-not [string]::IsNullOrWhiteSpace($targetSku)) {
    # STRICT exact Mã hàng (SKU) match — prevents similar-name collisions (e.g. P.AK.99.B vs P.AK.101.B)
    foreach ($sr in $rows) {
      $rowSku = $sr[0].Trim().ToUpper()
      if ($rowSku -eq $targetSku) {
        if ($null -eq $best -or $sr[2] -match '(?i)^mới$') { $best = $sr }
      }
    }
    return $best
  }
  # Fallback to name match ONLY when no SKU was provided
  foreach ($sr in $rows) {
    $name = $sr[1].ToUpper()
    if ($name -eq $targetName) {
      if ($null -eq $best -or $sr[2] -match '(?i)^mới$') { $best = $sr }
    }
  }
  if ($null -eq $best) {
    foreach ($sr in $rows) {
      $name = $sr[1].ToUpper()
      if ($name.Length -ge 8 -and ($name.Contains($targetName) -or $targetName.Contains($name))) {
        if ($sr[2] -match '(?i)^mới$' -or $null -eq $best) { $best = $sr }
      }
    }
  }
  return $best
}

# =========================================================================
# PASS 1: Tồn kho hiện hành shop
# - Reuse existing tab if already open (NEVER spam duplicate tabs!)
# - Refresh ONCE from the start (Làm mới), then filter each product in
#   the grid's "Tên hàng" column filter row (Dòng Lọc) & match exact Mã hàng
# =========================================================================
$needV2List = @()
$shopTotalByKey = @{}

$grids = [SepStockAuto]::FindStockGrids($sepMainHwnd)
$shopGrid = $grids | Where-Object { $_.Kind -eq 'SHOP' } | Select-Object -First 1

if ($AutoOpenTabs) {
  [void][SepStockAuto]::EnsureTabOpen($sepMainHwnd, 'Tồn kho hiện hành shop')
  [void][SepStockAuto]::ClearTopTenHang($sepMainHwnd)
  [SepStockAuto]::ClickLamMoi($sepMainHwnd, 3800)
  $grids = [SepStockAuto]::FindStockGrids($sepMainHwnd)
  $shopGrid = $grids | Where-Object { $_.Kind -eq 'SHOP' -and $_.Visible } | Select-Object -First 1
  if (-not $shopGrid) { $shopGrid = $grids | Where-Object { $_.Kind -eq 'SHOP' } | Select-Object -First 1 }
}

if ($shopGrid) {
  foreach ($entry in $uniqueProducts) {
    $q = & $parseQuery $entry
    $normTarget = $q.Name.ToUpper()
    if ($AutoOpenTabs) {
      [void][SepStockAuto]::SetShopGridColumnFilter($sepMainHwnd, $shopGrid.Hwnd, $q.Name)
    }
    $shopRows = [SepStockAuto]::ReadRows($shopGrid.Hwnd, [int[]]@(1, 2, 3, 5, 6, 7))
    $bestShopRow = & $matchShopRow $shopRows $q.Sku $normTarget

    $shopAvailQty = if ($bestShopRow) { Parse-IntQty $bestShopRow[5] } else { 0 }
    $shopTotalQty = if ($bestShopRow) { Parse-IntQty $bestShopRow[4] } else { 0 }
    $shopTotalByKey[$q.Key] = $shopTotalQty

    if ($shopAvailQty -gt 0) {
      $results[$q.Key] = [pscustomobject]@{
        stock_status = 'IN_SHOP'
        stock_matched_sku = if ($q.Sku) { $bestShopRow[0].Trim().ToUpper() } else { '' }
        stock_shop_qty = $shopAvailQty
        stock_sn_list = ''
        stock_other_shops = ''
      }
    } else {
      $needV2List += $entry
    }
  }
  if ($AutoOpenTabs) {
    [void][SepStockAuto]::SetShopGridColumnFilter($sepMainHwnd, $shopGrid.Hwnd, '')
  }
} else {
  $needV2List = $uniqueProducts
}

# =========================================================================
# PASS 2: Tồn kho hiện hành V2 (ONLY for products with K.dụng == 0 at shop)
# - Reuse existing V2 tab if already open (NEVER spam duplicate tabs!)
# - FIRST: open "Kho hàng" -> tick "Chọn/ Xoá tất cả"
# - SECOND: enter product name in "Tên hàng" -> click Làm mới (F5)
# - Match STRICTLY by Mã hàng (col[1]) when SKU is available
# =========================================================================
if ($needV2List.Count -gt 0) {
  $v2AllShopsSelected = $false
  if ($AutoOpenTabs) {
    [void][SepStockAuto]::EnsureTabOpen($sepMainHwnd, 'Tồn kho hiện hành V2')
    $v2AllShopsSelected = [SepStockAuto]::SelectAllShopsInV2($sepMainHwnd, $proc.Id)
  }

  foreach ($entry in $needV2List) {
    $q = & $parseQuery $entry
    $normTarget = $q.Name.ToUpper()
    if ($AutoOpenTabs) {
      [void][SepStockAuto]::SetTenHangAndRefresh($sepMainHwnd, $q.Name)
    }
    $grids = [SepStockAuto]::FindStockGrids($sepMainHwnd)
    $v2Grid = $grids | Where-Object { $_.Kind -eq 'V2' -and $_.Visible } | Select-Object -First 1
    if (-not $v2Grid) { $v2Grid = $grids | Where-Object { $_.Kind -eq 'V2' } | Select-Object -First 1 }

    $otherShopsList = @()
    $v2TotalAvail = 0
    $v2Here = 0
    $verifiedV2Sku = ''
    $matchedV2 = $null
    if ($v2Grid) {
      $v2Rows = [SepStockAuto]::ReadAllCells($v2Grid.Hwnd, $v2Grid.Headers.Length)
      $matchedV2 = $null
      foreach ($vr in $v2Rows) {
        if ($vr.Length -lt 5) { continue }
        if (-not [string]::IsNullOrWhiteSpace($q.Sku)) {
          if ($vr[1].Trim().ToUpper() -eq $q.Sku) {
            $matchedV2 = $vr
            break
          }
        } else {
          $vName = $vr[2].ToUpper()
          if ($vName -eq $normTarget -or ($vName.Length -ge 8 -and ($vName.Contains($normTarget) -or $normTarget.Contains($vName)))) {
            $matchedV2 = $vr
            break
          }
        }
      }
      if ($matchedV2) {
        if ($q.Sku) { $verifiedV2Sku = $matchedV2[1].Trim().ToUpper() }
        $v2TotalAvail = Parse-IntQty $matchedV2[4]
        if ($v2TotalAvail -gt 0) {
          for ($ci = 5; $ci -lt [Math]::Min($matchedV2.Length, $v2Grid.Headers.Length); $ci++) {
            $qVal = Parse-IntQty $matchedV2[$ci]
            if ($qVal -gt 0) {
              $hName = $v2Grid.Headers[$ci]
              if ($hName -match '(?i)(?:^|[.\s_-])125LVV(?:$|[.\s_-])') {
                $v2Here = [Math]::Max($v2Here,$qVal)
              } elseif ($hName -notmatch $internalColsRegex) {
                $otherShopsList += "$hName ($qVal)"
              }
            }
          }
        }
      }
    }

    $shopTotalQty = if ($shopTotalByKey.ContainsKey($q.Key)) { $shopTotalByKey[$q.Key] } else { 0 }
    if ($v2Here -gt 0) {
      $results[$q.Key] = [pscustomobject]@{
        stock_status = 'IN_SHOP'
        stock_matched_sku = $verifiedV2Sku
        stock_shop_qty = $v2Here
        stock_sn_list = ''
        stock_other_shops = ''
      }
    } elseif ($v2TotalAvail -gt 0 -and $otherShopsList.Count -gt 0) {
      # Sort by proximity to CPS-HCM-Q09-125LVV (Thủ Đức / Q.9 / Q.2 -> TP.HCM -> Bình Dương / Đồng Nai / lân cận -> tỉnh khác)
      $sortedShops = @($otherShopsList | Sort-Object {
        $s = $_
        if ($s -match '(?i)^HCM\.(241DXH|18VVN|59QT|.*LVV|.*DXH|.*VVN|.*KVC|.*TND|.*NTD|.*XLHN|.*NXT|.*Q9|.*Q2|.*TD)') { "0_$s" }
        elseif ($s -match '(?i)^HCM\.') { "1_$s" }
        elseif ($s -match '(?i)^(BD|DON|LAN|BRV|TNI)\.') { "2_$s" }
        else { "3_$s" }
      })
      $topShops = ($sortedShops | Select-Object -First 8) -join ', '
      if ($sortedShops.Count -gt 8) { $topShops += " (+$($sortedShops.Count - 8) shop khác)" }
      $results[$q.Key] = [pscustomobject]@{
        stock_status = 'OTHER_SHOPS'
        stock_matched_sku = $verifiedV2Sku
        stock_shop_qty = 0
        stock_sn_list = ''
        stock_other_shops = $topShops
      }
    } else {
      $results[$q.Key] = [pscustomobject]@{
        stock_status = if ($matchedV2 -and $v2TotalAvail -eq 0) { 'OUT_OF_STOCK' } else { 'UNKNOWN' }
        stock_matched_sku = $verifiedV2Sku
        stock_shop_qty = 0
        stock_sn_list = ''
        stock_other_shops = if ($shopTotalQty -gt 0) { "Shop 125LVV tồn $shopTotalQty nhưng Khả dụng = 0 (đang bị giữ/đặt hàng)" } else { '' }
      }
    }
  }
}

$results | ConvertTo-Json -Depth 4 -Compress
