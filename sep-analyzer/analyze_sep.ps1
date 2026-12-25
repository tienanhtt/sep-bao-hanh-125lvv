param(
  [string]$LarkJsonPath,
  [string]$OutJsonPath,
  [string]$OutTextPath,
  [string]$OutDir,
  [string]$OutLarkSoPath,
  [string]$ShiftLabel = 'ĐẦU CA',
  [string]$AsOfDate,
  [int]$RefreshMonthsBack = 0,
  [switch]$ClearSoAndImei,
  [switch]$UpdateState,
  [switch]$CheckOnly
)

$ErrorActionPreference = 'Stop'

if ($CheckOnly) {
  $p = Get-Process -Name 'SEP.Shell' -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($p) { Write-Output "SEP_RUNNING (PID=$($p.Id))"; exit 0 }
  else { Write-Output "SEP_NOT_RUNNING"; exit 2 }
}

# Vietnam statutory public holidays (2025-2027)
$vnHolidays = @(
  '2025-01-01','2025-01-27','2025-01-28','2025-01-29','2025-01-30','2025-01-31',
  '2025-04-07','2025-04-30','2025-05-01','2025-09-01','2025-09-02',
  '2026-01-01','2026-02-16','2026-02-17','2026-02-18','2026-02-19','2026-02-20',
  '2026-04-26','2026-04-27','2026-04-30','2026-05-01','2026-09-02','2026-09-03',
  '2027-01-01','2027-02-05','2027-02-06','2027-02-07','2027-02-08','2027-02-09','2027-02-10',
  '2027-04-16','2027-04-30','2027-05-01','2027-05-03','2027-09-02','2027-09-03'
)
$holidaySet = New-Object 'System.Collections.Generic.HashSet[string]'
foreach ($h in $vnHolidays) { [void]$holidaySet.Add($h) }

function Get-BusinessDays([datetime]$startDate, [datetime]$endDate) {
  $s = $startDate.Date; $e = $endDate.Date
  if ($e -eq $s) { return 0 }
  $sign = 1
  if ($e -lt $s) { $tmp = $s; $s = $e; $e = $tmp; $sign = -1 }
  $days = 0; $cur = $s.AddDays(1)
  while ($cur -le $e) {
    if ($cur.DayOfWeek -ne [DayOfWeek]::Saturday -and $cur.DayOfWeek -ne [DayOfWeek]::Sunday -and -not $holidaySet.Contains($cur.ToString('yyyy-MM-dd'))) {
      $days++
    }
    $cur = $cur.AddDays(1)
  }
  return ($days * $sign)
}

function Parse-AnyDate([string]$s) {
  if ([string]::IsNullOrWhiteSpace($s)) { return $null }
  $t = $s.Trim()
  foreach ($f in @('yyyy-MM-dd', 'dd/MM/yy HH:mm', 'dd/MM/yyyy HH:mm', 'dd/MM/yyyy', 'dd/MM/yy', 'dd-MM-yyyy HH:mm')) {
    $dt = [datetime]::MinValue
    if ([datetime]::TryParseExact($t, $f, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::None, [ref]$dt)) {
      return $dt
    }
  }
  return $null
}

function Test-HasFaultOrRepairInfo([string]$s) {
  if ([string]::IsNullOrWhiteSpace($s)) { return $false }
  $t = ($s -replace "[\r\n]+", ' ').Trim()
  if ($t -in @('.', '-', 'x', 'X', '...')) { return $false }
  $stripped = $t
  $stripped = $stripped -replace '(?i)\b(ngày\s*)?\d{1,2}[./-]\d{1,2}([./-]\d{2,4})?\b', ' '
  $stripped = $stripped -replace '(?i)\b(gửi\s*hãng|gửi\s*dell|gửi\s*asus|gửi\s*lenovo|gửi\s*apple|gửi\s*samsung|gửi\s*xiaomi|gửi\s*ttbh|gửi\s*đtv|gửi\s*dtv|gửi\s*cares(\s*\d+\w*)?|tđl|tdl|bhmr|chưa\s*rơi|bảo\s*hành|bh|đtv|dtv)\b', ' '
  $stripped = ($stripped -replace '[\s\-–—_.,:;()/]+', '').Trim()
  return ($stripped.Length -ge 3)
}

function Format-Card($rec, [string]$extraNote, [string]$statusPrefix) {
  $sn = if ($rec.imei -and $rec.imei -notin @('.','x','X')) { $rec.imei } else { '(Chưa có S/N)' }
  $sp = if ($rec.san_pham) { $rec.san_pham } else { '(Chưa có tên SP)' }
  $loai = if ($rec.loai_bh) { $rec.loai_bh } else { 'Bảo hành' }
  $detail = $rec.ket_qua_sua
  if ([string]::IsNullOrWhiteSpace($detail)) { $detail = $rec.ghi_chu_pbh }
  if ([string]::IsNullOrWhiteSpace($detail)) { $detail = "$($rec.trang_thai) | $($rec.vi_tri)" }
  if ($extraNote) {
    if ($detail -and $detail -ne $extraNote) { $detail = "$detail | PBH: $extraNote" }
    else { $detail = $extraNote }
  }
  if ($statusPrefix) { $detail = "[$statusPrefix] $detail" }
  $lines = @(
    $rec.so,
    $sn,
    $sp,
    $loai,
    $detail,
    "ngày tiếp nhận $($rec.ngay_tn) - hẹn $($rec.hen_khach) | KH: $($rec.ten_khach) ($($rec.sdt))"
  )
  return ($lines -join "`r`n")
}

if ($RefreshMonthsBack -gt 0) {
  Add-Type -AssemblyName System.Windows.Forms
}

$code = @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

public class SepFastEngine {
    public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr hWndParent, EnumWindowsProc lpEnumFunc, IntPtr lParam);
    [DllImport("user32.dll")] public static extern IntPtr GetParent(IntPtr hWnd);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr hWnd, StringBuilder lpClassName, int nMaxCount);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern void SwitchToThisWindow(IntPtr hWnd, bool fAltTab);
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
        Thread.Sleep(50);
        mouse_event(MOUSEEVENTF_LEFTDOWN, 0, 0, 0, UIntPtr.Zero);
        Thread.Sleep(35);
        mouse_event(MOUSEEVENTF_LEFTUP, 0, 0, 0, UIntPtr.Zero);
    }

    public static IntPtr FindTuNgayLabel(IntPtr mainHwnd) {
        IntPtr fallback = IntPtr.Zero;
        IntPtr visibleFound = IntPtr.Zero;
        EnumChildWindows(mainHwnd, (h, l) => {
            var t = new StringBuilder(128); GetWindowText(h, t, 128);
            if (t.ToString() == "Từ ngày") {
                if (IsWindowVisible(h)) { visibleFound = h; return false; }
                if (fallback == IntPtr.Zero) fallback = h;
            }
            return true;
        }, IntPtr.Zero);
        return visibleFound != IntPtr.Zero ? visibleFound : fallback;
    }

    public static bool EnsureTiepNhanOpen(IntPtr mainHwnd) {
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        if (IsIconic(mainHwnd)) ShowWindow(mainHwnd, 3);
        IntPtr tu = FindTuNgayLabel(mainHwnd);
        if (tu != IntPtr.Zero && IsWindowVisible(tu)) return true;

        SwitchToThisWindow(mainHwnd, true);
        SetForegroundWindow(mainHwnd);
        Thread.Sleep(250);
        IntPtr nav = IntPtr.Zero;
        EnumChildWindows(mainHwnd, (h, l) => {
            var t = new StringBuilder(128); GetWindowText(h, t, 128);
            if (t.ToString() == "navBar") { nav = h; return false; }
            return true;
        }, IntPtr.Zero);
        if (nav != IntPtr.Zero) {
            object o;
            if (AccessibleObjectFromWindow(nav, 0xFFFFFFFC, ref iid, out o) == 0 && o != null) {
                var a = (Accessibility.IAccessible)o; int n = a.accChildCount; var k = new object[n]; int g = 0;
                AccessibleChildren(a, 0, n, k, out g);
                for (int i = 0; i < g; i++) {
                    var ka = k[i] as Accessibility.IAccessible;
                    if (ka != null && (ka.get_accName(0) ?? "") == "BẢO HÀNH") {
                        ka.accDoDefaultAction(0);
                        Thread.Sleep(300);
                        break;
                    }
                }
            }
        }
        RECT mainRect; GetWindowRect(mainHwnd, out mainRect);
        IntPtr dichVu = IntPtr.Zero;
        EnumChildWindows(mainHwnd, (h, l) => {
            if (!IsWindowVisible(h)) return true;
            var t = new StringBuilder(128); GetWindowText(h, t, 128);
            RECT r; GetWindowRect(h, out r);
            if (t.ToString() == "Dịch vụ" && (r.Left - mainRect.Left) < 260) { dichVu = h; return false; }
            return true;
        }, IntPtr.Zero);
        if (dichVu == IntPtr.Zero) return false;
        RECT dvRect; GetWindowRect(dichVu, out dvRect);
        ClickAt(dvRect.Left + 80, dvRect.Bottom + 20);
        for (int wait = 0; wait < 20; wait++) {
            Thread.Sleep(250);
            tu = FindTuNgayLabel(mainHwnd);
            if (tu != IntPtr.Zero && IsWindowVisible(tu)) return true;
        }
        return false;
    }

    public static string GetAccValue(IntPtr hwnd) {
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        object o;
        if (AccessibleObjectFromWindow(hwnd, 0xFFFFFFFC, ref iid, out o) == 0 && o != null) {
            try { return ((Accessibility.IAccessible)o).get_accValue(0) ?? ""; } catch {}
        }
        return "";
    }

    public static IntPtr[] FindFilterPickers(IntPtr mainHwnd, out List<IntPtr> editBoxes) {
        editBoxes = new List<IntPtr>();
        IntPtr tu = FindTuNgayLabel(mainHwnd);
        if (tu == IntPtr.Zero) return new IntPtr[0];
        IntPtr parent = GetParent(tu);
        RECT tuRect; GetWindowRect(tu, out tuRect);
        var pickers = new List<KeyValuePair<int, IntPtr>>();
        var edits = new List<IntPtr>();
        EnumChildWindows(parent, (h, l) => {
            var cls = new StringBuilder(256); GetClassName(h, cls, 256);
            string c = cls.ToString();
            RECT r; GetWindowRect(h, out r);
            if (c.Contains("SysDateTimePick32")) pickers.Add(new KeyValuePair<int, IntPtr>(r.Left, h));
            else if (c.Contains(".EDIT.") && Math.Abs(r.Top - tuRect.Top) <= 10) edits.Add(h);
            return true;
        }, IntPtr.Zero);
        pickers.Sort((a, b) => a.Key.CompareTo(b.Key));
        editBoxes = edits;
        var arr = new IntPtr[pickers.Count];
        for (int i = 0; i < pickers.Count; i++) arr[i] = pickers[i].Value;
        return arr;
    }

    public static RECT GetRect(IntPtr h) { RECT r; GetWindowRect(h, out r); return r; }
    public static void ClearEdit(IntPtr h) { SendMessage(h, WM_SETTEXT, IntPtr.Zero, ""); }

    public static bool ClickLamMoi(IntPtr mainHwnd) {
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        IntPtr cmdBar = IntPtr.Zero;
        EnumChildWindows(mainHwnd, (h, l) => {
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

    public static IntPtr FindWarrantyGrid(IntPtr mainHwnd) {
        IntPtr found = IntPtr.Zero;
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        EnumChildWindows(mainHwnd, (h, l) => {
            if (found != IntPtr.Zero) return false;
            RECT r; GetWindowRect(h, out r);
            if ((r.Right - r.Left) < 500 || (r.Bottom - r.Top) < 300) return true;
            object obj;
            if (AccessibleObjectFromWindow(h, 0xFFFFFFFC, ref iid, out obj) == 0 && obj != null) {
                var acc = (Accessibility.IAccessible)obj;
                int n = 0; try { n = acc.accChildCount; } catch {}
                if (n >= 5 && n <= 12) {
                    var kids = new object[n]; int got = 0;
                    if (AccessibleChildren(acc, 0, n, kids, out got) == 0) {
                        for (int i = 0; i < got; i++) {
                            var ka = kids[i] as Accessibility.IAccessible;
                            if (ka != null) {
                                string nm = ""; try { nm = ka.get_accName(0) ?? ""; } catch {}
                                int kc = 0; try { kc = ka.accChildCount; } catch {}
                                if (nm == "Vùng Tiêu đề đầu" && kc >= 50) { found = h; return false; }
                            }
                        }
                    }
                }
            }
            return true;
        }, IntPtr.Zero);
        return found;
    }

    // Fast path: reads entire row via 1 COM call (get_accValue(0)) when column count matches;
    // falls back to cell-level AccessibleChildren only for rows whose text contains ';'.
    public static List<string[]> ReadColumnsFast(IntPtr gridHwnd, int[] colIndices) {
        var rows = new List<string[]>();
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        object obj;
        if (AccessibleObjectFromWindow(gridHwnd, 0xFFFFFFFC, ref iid, out obj) != 0 || obj == null) return rows;
        var acc = (Accessibility.IAccessible)obj;
        int n = acc.accChildCount;
        var kids = new object[n]; int got = 0;
        AccessibleChildren(acc, 0, n, kids, out got);

        Accessibility.IAccessible dataAcc = null;
        int expectedCols = 0;
        for (int i = 0; i < got; i++) {
            var ka = kids[i] as Accessibility.IAccessible;
            if (ka == null) continue;
            string nm = ""; try { nm = ka.get_accName(0) ?? ""; } catch {}
            if (nm == "Vùng Tiêu đề đầu") { try { expectedCols = ka.accChildCount; } catch {} }
            if (nm == "Vùng Dữ liệu") { dataAcc = ka; }
        }
        if (dataAcc == null) return rows;

        int rc = dataAcc.accChildCount;
        var rk = new object[rc]; int rgot = 0;
        AccessibleChildren(dataAcc, 0, rc, rk, out rgot);
        int maxIdx = 0;
        foreach (int idx in colIndices) if (idx > maxIdx) maxIdx = idx;

        for (int r = 0; r < rgot; r++) {
            var ra = rk[r] as Accessibility.IAccessible;
            if (ra == null) continue;
            var vals = new string[colIndices.Length];
            bool fastOk = false;
            if (expectedCols > maxIdx) {
                string rowStr = "";
                try { rowStr = ra.get_accValue(0) ?? ""; } catch {}
                if (rowStr.Length > 0) {
                    string[] parts = rowStr.Split(';');
                    if (parts.Length == expectedCols) {
                        for (int k = 0; k < colIndices.Length; k++) {
                            vals[k] = parts[colIndices[k]].Trim();
                        }
                        fastOk = true;
                    }
                }
            }
            if (!fastOk) {
                int cc = 0; try { cc = ra.accChildCount; } catch {}
                int need = Math.Min(cc, maxIdx + 1);
                var ck = new object[need]; int cgot = 0;
                AccessibleChildren(ra, 0, need, ck, out cgot);
                for (int k = 0; k < colIndices.Length; k++) {
                    int idx = colIndices[k];
                    string cv = "";
                    if (idx < cgot) {
                        var ca = ck[idx] as Accessibility.IAccessible;
                        if (ca != null) { try { cv = ca.get_accValue(0) ?? ""; } catch {} }
                    }
                    vals[k] = cv.Trim();
                }
            }
            rows.Add(vals);
        }
        return rows;
    }
}
"@

Add-Type -TypeDefinition $code -ReferencedAssemblies @('Accessibility.dll')

$proc = Get-Process -Name 'SEP.Shell' -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $proc) { throw 'SEP.Shell is not running on desktop.' }

# Optional unified refresh (avoids running a 2nd PowerShell/C# compile)
if ($RefreshMonthsBack -gt 0) {
  $okOpen = [SepFastEngine]::EnsureTiepNhanOpen($proc.MainWindowHandle)
  if ($okOpen) {
    $editBoxes = New-Object 'System.Collections.Generic.List[IntPtr]'
    $pickers = [SepFastEngine]::FindFilterPickers($proc.MainWindowHandle, [ref]$editBoxes)
    $toDt = Get-Date
    $fromDt = $toDt.AddMonths(-$RefreshMonthsBack)
    if ($pickers.Count -ge 1) {
      $fromHwnd = $pickers[0]
      $targetFromStr = $fromDt.ToString('dd/MM/yyyy')
      $curFromStr = [SepFastEngine]::GetAccValue($fromHwnd)
      if ($curFromStr -ne $targetFromStr) {
        [SepFastEngine]::SwitchToThisWindow($proc.MainWindowHandle, $true)
        [SepFastEngine]::SetForegroundWindow($proc.MainWindowHandle) | Out-Null
        Start-Sleep -Milliseconds 120
        $r = [SepFastEngine]::GetRect($fromHwnd)
        [SepFastEngine]::ClickAt($r.Left + 14, $r.Top + ($r.Bottom - $r.Top) / 2)
        Start-Sleep -Milliseconds 100
        [System.Windows.Forms.SendKeys]::SendWait("$($fromDt.ToString('dd')){RIGHT}$($fromDt.ToString('MM')){RIGHT}$($fromDt.ToString('yyyy'))")
        Start-Sleep -Milliseconds 150
      }
    }
    if ($ClearSoAndImei) {
      foreach ($eb in $editBoxes) { [SepFastEngine]::ClearEdit($eb) }
    }
    [SepFastEngine]::ClickLamMoi($proc.MainWindowHandle) | Out-Null
    Start-Sleep -Milliseconds 2500
  } else {
    Write-Warning 'Could not foreground/activate tab Tiếp nhận — falling back to reading existing SEP grid.'
  }
}

$grid = [SepFastEngine]::FindWarrantyGrid($proc.MainWindowHandle)
if ($grid -eq [IntPtr]::Zero) { throw 'Could not find SEP Warranty Grid. Ensure Bảo hành tab is open in SEP.' }

$SHOP_LOC = 'CPS-HCM-Q09-125LVV:T.tân'
$PBH_LOC  = 'Phòng bảo hành CellphoneS:Đ.phối'
$TRANSIT_TO_SHOP = "$PBH_LOC -> $SHOP_LOC"
$TARGET_STATUSES = @('Đang tiếp nhận', 'Đang sửa', 'Đang điều phối')

# Exact verified visual cell indices:
# 0=TT, 2=IMEI, 3=NgayTN, 4=HenKhach, 5=SO, 6=SDT, 7=TenKH, 8=KetQuaSua, 9=SanPham,
# 10=ViTri, 11=TrangThai, 25=MoTaTN, 26=LoaiBH, 53=NgayChuyen, 54=DaTraKhach,
# 76=NgayTTBHTra, 77=NgayShopNhan, 88=GhiChuPBH
$cols = [int[]]@(0, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 25, 26, 53, 54, 76, 77, 88)
$rawRows = [SepFastEngine]::ReadColumnsFast($grid, $cols)
$today = if ($AsOfDate) { [datetime]::Parse($AsOfDate) } else { Get-Date }

# Load Lark PBH_125LVV_HCM items
$larkBySo = @{}
$larkSec2 = @()
if ($LarkJsonPath -and (Test-Path $LarkJsonPath)) {
  $lark = Get-Content $LarkJsonPath -Raw -Encoding utf8 | ConvertFrom-Json
  foreach ($item in $lark.items) {
    $k = $item.so.ToUpper()
    $larkBySo[$k] = $item
    if ($item.section -eq 2) { $larkSec2 += $item }
  }
}

# Load Zalo notification state
$statePath = 'C:\Users\ASUS\.gemini\antigravity\scratch\sep-analyzer\zalo_state.json'
$prevSeen = New-Object 'System.Collections.Generic.HashSet[string]'
$hasPrevState = $false
if (Test-Path $statePath) {
  $hasPrevState = $true
  $st = Get-Content $statePath -Raw -Encoding utf8 | ConvertFrom-Json
  foreach ($s in $st.seen_pbh_dphoi) { if ($s) { [void]$prevSeen.Add($s.ToUpper()) } }
}

# Load PBH form state to skip SOs already marked as having processing info
$pbhFormStatePath = 'C:\Users\ASUS\.gemini\antigravity\scratch\sep-analyzer\pbh_form_state.json'
$skipFormSoSet = New-Object 'System.Collections.Generic.HashSet[string]'
if (Test-Path $pbhFormStatePath) {
  $fst = Get-Content $pbhFormStatePath -Raw -Encoding utf8 | ConvertFrom-Json
  if ($fst) {
    foreach ($prop in $fst.PSObject.Properties) {
      if ($prop.Value -and $prop.Value.status -eq 'already_has_info_skip') {
        [void]$skipFormSoSet.Add($prop.Name.ToUpper())
      }
    }
  }
}

$records = @()
$bySo = @{}
$currentAtPbh = @()

foreach ($r in $rawRows) {
  $so = $r[4]
  if ([string]::IsNullOrWhiteSpace($so)) { continue }
  $soKey = $so.ToUpper()

  $ngayTnDt = Parse-AnyDate $r[2]
  $henKhachDt = Parse-AnyDate $r[3]
  $bizDays = if ($ngayTnDt) { Get-BusinessDays $ngayTnDt $today } else { $null }
  $calDays = if ($ngayTnDt) { [int][Math]::Floor(($today.Date - $ngayTnDt.Date).TotalDays) } else { $null }
  $bizToDue = if ($henKhachDt) { Get-BusinessDays $today $henKhachDt } else { $null }

  $loaiBh = $r[12]
  $moTaTn = $r[11]
  $isShortSla = ($loaiBh -match '(?i)thẩm định|1 đổi 1|1-1|rv-rn|đổi mới') -or ($moTaTn -match '(?i)thẩm định|1 đổi 1|5\s*[-–]\s*7\s*ngày')
  $slaWarn = if ($isShortSla) { 5 } else { 11 }
  $slaMax  = if ($isShortSla) { 7 } else { 14 }
  $missingInfoThreshold = if ($isShortSla) { 5 } else { 7 }

  $viTri = $r[9]
  $trangThai = $r[10]
  $daTraKhach = ($r[14] -eq 'Đã đánh dấu')
  $ghiChuPbh = $r[17]
  $inTargetStatus = ($trangThai -in $TARGET_STATUSES)
  $hasLarkInfo = $larkBySo.ContainsKey($soKey)

  # SLA check (3 target statuses)
  $slaStatus = ''
  if ($inTargetStatus -and $null -ne $bizDays) {
    if ($null -ne $bizToDue -and $bizToDue -lt 0) {
      $slaStatus = "QUÁ HẸN KHÁCH trễ $([Math]::Abs($bizToDue)) ngày LV ($bizDays ngày LV)"
    } elseif ($bizDays -gt $slaMax) {
      $slaStatus = "QUÁ HẠN SLA ($bizDays/$slaMax ngày LV)"
    } elseif ($bizDays -ge $slaWarn) {
      $slaStatus = "SẮP ĐẾN HẠN SLA ($bizDays/$slaMax ngày LV)"
    } elseif ($null -ne $bizToDue -and $bizToDue -le 2) {
      $slaStatus = "SẮP ĐẾN HẸN KHÁCH còn $bizToDue ngày LV ($bizDays ngày LV)"
    }
  }

  # Message 2: Shop -> PBH >= 3 days, not yet at PBH_LOC and no info on Lark group
  $shopToPbhDelayed = $inTargetStatus -and ($viTri -ne $PBH_LOC) -and ($viTri -ne $TRANSIT_TO_SHOP) -and ($null -ne $calDays) -and ($calDays -ge 3) -and (-not $hasLarkInfo)

  # Message 1A: PBH -> Shop transit
  $inTransitBack = ($viTri -eq $TRANSIT_TO_SHOP) -and ($trangThai -notin @('Đã hủy', 'Chờ xử lý kiểm kê'))
  $returnDateDt = $null
  $returnDateSrc = ''
  if ($inTransitBack) {
    if ($hasLarkInfo -and $larkBySo[$soKey].return_date) {
      $returnDateDt = Parse-AnyDate $larkBySo[$soKey].return_date
      $returnDateSrc = "Lark PBH báo chuyển về $($larkBySo[$soKey].return_date)"
    }
    if (-not $returnDateDt -and $r[15]) {
      $returnDateDt = Parse-AnyDate $r[15]
      $returnDateSrc = "Ngày TTBH trả $($r[15])"
    }
    if (-not $returnDateDt -and $r[13]) {
      $returnDateDt = Parse-AnyDate $r[13]
      $returnDateSrc = "Ngày chuyển $($r[13])"
    }
  }
  $daysInTransitBack = if ($returnDateDt) { [int][Math]::Floor(($today.Date - $returnDateDt.Date).TotalDays) } else { $null }
  $pbhToShopDelayed = $inTransitBack -and ($null -ne $daysInTransitBack) -and ($daysInTransitBack -ge 3)

  # Message 1B: Already received at shop > 3 days not delivered to customer
  $shopRecvDt = Parse-AnyDate $r[16]
  $daysSinceShopRecv = if ($shopRecvDt) { [int][Math]::Floor(($today.Date - $shopRecvDt.Date).TotalDays) } else { $null }
  $isAtShopPostRepair = ($viTri -eq $SHOP_LOC -or $viTri -like "$SHOP_LOC -> *T.ngân*") -and ($trangThai -notin @('Đã hủy', 'Chờ xử lý kiểm kê')) -and (-not $daTraKhach) -and ($ghiChuPbh -notmatch '(?i)KHÁCH BỎ KHÔNG NHẬN LẠI')
  $shopRecvNotReturnedOver3d = $isAtShopPostRepair -and ($null -ne $daysSinceShopRecv) -and ($daysSinceShopRecv -gt 3)

  # Message 3 extras: Zalo update & Ask PBH >= 10d
  $atPbhNow = $inTargetStatus -and ($viTri -eq $PBH_LOC)
  if ($atPbhNow) { $currentAtPbh += $soKey }
  $zaloNew = $atPbhNow -and (
    ($hasPrevState -and -not $prevSeen.Contains($soKey)) -or
    (-not $hasPrevState -and $null -ne $calDays -and $calDays -le 4)
  )
  $askPbh10d = $inTargetStatus -and ($null -ne $calDays) -and ($calDays -ge 10)

  # Submit-ready SO list (>7d or >5d biz days AND missing repair info)
  $hasSepRepairInfo = Test-HasFaultOrRepairInfo $r[7]
  $hasLarkRepairUpdate = $hasLarkInfo -and ($larkBySo[$soKey].section -eq 2 -or ($larkBySo[$soKey].note -and $larkBySo[$soKey].note -notmatch '(?i)ngoại quan'))
  $needLarkSoFollowup = $inTargetStatus -and ($viTri -ne $TRANSIT_TO_SHOP) -and ($viTri -ne $SHOP_LOC) -and ($null -ne $bizDays) -and ($bizDays -gt $missingInfoThreshold) -and (-not $hasSepRepairInfo) -and (-not $hasLarkRepairUpdate) -and (-not $skipFormSoSet.Contains($soKey))

  $rec = [pscustomobject]@{
    tt = $r[0]; so = $so; imei = $r[1]; ngay_tn = $r[2]; hen_khach = $r[3]
    sdt = $r[5]; ten_khach = $r[6]; ket_qua_sua = $r[7]; san_pham = $r[8]
    vi_tri = $viTri; trang_thai = $trangThai; loai_bh = $loaiBh; ghi_chu_pbh = $ghiChuPbh
    ngay_ttbh_tra = $r[15]; ngay_shop_nhan = $r[16]
    in_target_status = $inTargetStatus
    business_days = $bizDays; calendar_days = $calDays; biz_days_to_due = $bizToDue
    sla_status = $slaStatus
    shop_to_pbh_delayed = $shopToPbhDelayed
    in_transit_back = $inTransitBack; days_in_transit_back = $daysInTransitBack; return_date_src = $returnDateSrc
    pbh_to_shop_delayed = $pbhToShopDelayed
    shop_recv_over_3d = $shopRecvNotReturnedOver3d; days_since_shop_recv = $daysSinceShopRecv
    at_pbh_now = $atPbhNow; zalo_new = $zaloNew; ask_pbh_10d = $askPbh10d
    need_lark_so_followup = $needLarkSoFollowup
  }
  $records += $rec
  $bySo[$soKey] = $rec
}

if ($UpdateState) {
  $allSeen = New-Object 'System.Collections.Generic.HashSet[string]'
  foreach ($s in $prevSeen) { [void]$allSeen.Add($s) }
  foreach ($s in $currentAtPbh) { [void]$allSeen.Add($s) }
  @{ updated_at = $today.ToString('yyyy-MM-dd HH:mm'); seen_pbh_dphoi = @($allSeen | Sort-Object) } |
    ConvertTo-Json -Depth 3 | Out-File -FilePath $statePath -Encoding utf8
}

$targetOrders = @($records | Where-Object { $_.in_target_status })
$pbhToShopDelayedList = @($records | Where-Object { $_.pbh_to_shop_delayed })
$normalReturning = @($records | Where-Object { $_.in_transit_back -and -not $_.pbh_to_shop_delayed })
$shopRecvOver3dList = @($records | Where-Object { $_.shop_recv_over_3d })
$shopToPbhList = @($targetOrders | Where-Object { $_.shop_to_pbh_delayed })
$slaList = @($targetOrders | Where-Object { -not [string]::IsNullOrWhiteSpace($_.sla_status) })
$askPbhList = @($targetOrders | Where-Object { $_.ask_pbh_10d })
$zaloList = @($targetOrders | Where-Object { $_.zalo_new })
$larkSoFollowupList = @($targetOrders | Where-Object { $_.need_lark_so_followup } | ForEach-Object { $_.so })

$dateStr = $today.ToString('dd/MM/yyyy')

# --- MESSAGE 1 ---
$sb1 = New-Object System.Text.StringBuilder
[void]$sb1.AppendLine("📦 [1/3] SO ĐÃ XỬ LÝ & CHUYỂN VỀ SHOP ($ShiftLabel — $dateStr)")
[void]$sb1.AppendLine("")
if ($pbhToShopDelayedList.Count -gt 0) {
  [void]$sb1.AppendLine("⚠️ SO chuyển về chưa xử lý (≥ 3 ngày chưa đổi về $SHOP_LOC):")
  foreach ($r in $pbhToShopDelayedList) {
    [void]$sb1.AppendLine((Format-Card $r '' "SO chuyển về chưa xử lý — $($r.days_in_transit_back) ngày ($($r.return_date_src))"))
    [void]$sb1.AppendLine("")
  }
}
if ($shopRecvOver3dList.Count -gt 0) {
  [void]$sb1.AppendLine("⚠️ ĐÃ NHẬN VỀ SHOP QUÁ 3 NGÀY CHƯA HOÀN TẤT TRẢ KHÁCH:")
  foreach ($r in $shopRecvOver3dList) {
    [void]$sb1.AppendLine((Format-Card $r '' "ĐÃ NHẬN $($r.days_since_shop_recv) NGÀY CHƯA TRẢ KHÁCH — Ngày SHOP nhận $($r.ngay_shop_nhan)"))
    [void]$sb1.AppendLine("")
  }
}
if ($normalReturning.Count -gt 0) {
  [void]$sb1.AppendLine("🚚 Đang chuyển về shop (1–2 ngày):")
  foreach ($r in $normalReturning) {
    $dTxt = if ($null -ne $r.days_in_transit_back) { "Đang chuyển về ngày thứ $($r.days_in_transit_back) — $($r.return_date_src)" } else { "Đang chuyển về shop" }
    [void]$sb1.AppendLine((Format-Card $r '' $dTxt))
    [void]$sb1.AppendLine("")
  }
}
$listed1 = New-Object 'System.Collections.Generic.HashSet[string]'
foreach ($r in ($pbhToShopDelayedList + $shopRecvOver3dList + $normalReturning)) { [void]$listed1.Add($r.so.ToUpper()) }
foreach ($it in $larkSec2) {
  $k = $it.so.ToUpper()
  if ($bySo.ContainsKey($k) -and -not $listed1.Contains($k) -and $bySo[$k].trang_thai -notin @('Đã hủy','Chờ xử lý kiểm kê')) {
    [void]$sb1.AppendLine((Format-Card $bySo[$k] $it.note "PBH báo chuyển về — SEP: $($bySo[$k].trang_thai) | $($bySo[$k].vi_tri)"))
    [void]$sb1.AppendLine("")
    [void]$listed1.Add($k)
  }
}
if ($listed1.Count -eq 0) {
  [void]$sb1.AppendLine("✅ Không có SO chuyển về chưa xử lý hoặc tồn quá 3 ngày chưa trả khách.")
}
$msg1 = $sb1.ToString().Trim()

# --- MESSAGE 2 ---
$sb2 = New-Object System.Text.StringBuilder
[void]$sb2.AppendLine("🚚 [2/3] CẢNH BÁO SHOP → PBH ≥ 3 NGÀY CHƯA CẬP NHẬT PBH ($ShiftLabel — $dateStr)")
[void]$sb2.AppendLine("")
if ($shopToPbhList.Count -eq 0) {
  [void]$sb2.AppendLine("✅ Không có đơn nào gửi quá 3 ngày mà PBH chưa tiếp nhận.")
} else {
  foreach ($r in $shopToPbhList) {
    [void]$sb2.AppendLine((Format-Card $r '' "ĐÃ $($r.calendar_days) NGÀY CHƯA SANG PBH:Đ.PHỐI ($($r.vi_tri))"))
    [void]$sb2.AppendLine("")
  }
}
$msg2 = $sb2.ToString().Trim()

# --- MESSAGE 3 ---
$sb3 = New-Object System.Text.StringBuilder
[void]$sb3.AppendLine("⏰ [3/3] CẢNH BÁO HẠN BẢO HÀNH (trừ T7, CN & lễ VN) ($ShiftLabel — $dateStr)")
[void]$sb3.AppendLine("Đang theo dõi: $($targetOrders.Count) đơn (Đang tiếp nhận / Đang sửa / Đang điều phối)")
[void]$sb3.AppendLine("")
if ($slaList.Count -eq 0) {
  [void]$sb3.AppendLine("✅ Không có đơn sắp đến hạn hoặc trễ hẹn.")
  [void]$sb3.AppendLine("")
} else {
  foreach ($r in $slaList) {
    [void]$sb3.AppendLine((Format-Card $r '' $r.sla_status))
    [void]$sb3.AppendLine("")
  }
}
if ($askPbhList.Count -gt 0) {
  [void]$sb3.AppendLine("📞 NHẮC BÁO PBH XIN THÔNG TIN (gửi ≥ 10 ngày):")
  foreach ($r in $askPbhList) {
    [void]$sb3.AppendLine((Format-Card $r '' "ĐÃ GỬI $($r.calendar_days) NGÀY ($($r.business_days) ngày LV) — HỎI PBH"))
    [void]$sb3.AppendLine("")
  }
}
if ($zaloList.Count -gt 0) {
  [void]$sb3.AppendLine("💬 NHẮC NHẮN ZALO CẬP NHẬT KHÁCH (mới sang '$PBH_LOC'):")
  foreach ($r in $zaloList) {
    [void]$sb3.AppendLine((Format-Card $r '' "MỚI SANG PBH:Đ.PHỐI — NHẮN ZALO KHÁCH"))
    [void]$sb3.AppendLine("")
  }
}
[void]$sb3.AppendLine("📝 SO ĐỦ ĐIỀU KIỆN CẦN SUBMIT HỎI THÔNG TIN PBH (>7 ngày LV BH thường / >5 ngày LV 1 đổi 1, thẩm định, RV-RN — chưa có thông tin xử lý):")
if ($larkSoFollowupList.Count -eq 0) {
  [void]$sb3.AppendLine("✅ Không có SO nào cần submit hỏi thông tin thêm.")
} else {
  foreach ($soCode in $larkSoFollowupList) {
    [void]$sb3.AppendLine($soCode)
  }
  [void]$sb3.AppendLine("Link form tra cứu: https://dieuphuc.sg.larksuite.com/share/base/form/shrlgkk3ydH9NmkBPfgHdp4MSFb")
}
$msg3 = $sb3.ToString().Trim()

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
if ($OutDir) {
  New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
  [System.IO.File]::WriteAllText((Join-Path $OutDir 'msg1_chuyen_ve.txt'), $msg1, $utf8NoBom)
  [System.IO.File]::WriteAllText((Join-Path $OutDir 'msg2_shop_to_pbh.txt'), $msg2, $utf8NoBom)
  [System.IO.File]::WriteAllText((Join-Path $OutDir 'msg3_han_bao_hanh.txt'), $msg3, $utf8NoBom)
}
if ($OutTextPath) {
  [System.IO.File]::WriteAllText($OutTextPath, ($msg1 + "`r`n`r`n---`r`n`r`n" + $msg2 + "`r`n`r`n---`r`n`r`n" + $msg3), $utf8NoBom)
}
if ($OutLarkSoPath) {
  [System.IO.File]::WriteAllText($OutLarkSoPath, ($larkSoFollowupList -join "`r`n").Trim(), $utf8NoBom)
}
if ($OutJsonPath) {
  [pscustomobject]@{
    as_of = $today.ToString('yyyy-MM-dd HH:mm')
    target_count = $targetOrders.Count
    pbh_to_shop_delayed = $pbhToShopDelayedList.Count
    shop_recv_over_3d = $shopRecvOver3dList.Count
    normal_returning = $normalReturning.Count
    shop_to_pbh_delayed = $shopToPbhList.Count
    sla_alerts = $slaList.Count
    ask_pbh_10d = $askPbhList.Count
    zalo_new = $zaloList.Count
    lark_so_followup = $larkSoFollowupList
  } | ConvertTo-Json -Depth 4 | Out-File -FilePath $OutJsonPath -Encoding utf8
}

Write-Output "OK | target=$($targetOrders.Count) | pbhToShopDelay=$($pbhToShopDelayedList.Count) | shopRecvOver3d=$($shopRecvOver3dList.Count) | normalReturning=$($normalReturning.Count) | shopToPbhDelay=$($shopToPbhList.Count) | sla=$($slaList.Count) | ask10d=$($askPbhList.Count) | zaloNew=$($zaloList.Count) | submitReady=$($larkSoFollowupList.Count) [$($larkSoFollowupList -join ', ')]"
