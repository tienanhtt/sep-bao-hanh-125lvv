param(
  [string]$LarkJsonPath,
  [string]$OutJsonPath,
  [string]$OutTextPath,
  [string]$OutDir,
  [string]$OutLarkSoPath,
  [string]$ShiftLabel = 'ĐẦU CA',
  [string]$AsOfDate,
  [switch]$UpdateState,
  [switch]$CheckStock
)

$ErrorActionPreference = 'Stop'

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

$code = @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public class SepReaderV4 {
    public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr hWndParent, EnumWindowsProc lpEnumFunc, IntPtr lParam);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr hWnd, System.Text.StringBuilder lpString, int nMaxCount);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [DllImport("oleacc.dll")] public static extern int AccessibleObjectFromWindow(IntPtr hwnd, uint id, ref Guid iid, [MarshalAs(UnmanagedType.Interface)] out object ppvObject);
    [DllImport("oleacc.dll")] public static extern int AccessibleChildren(Accessibility.IAccessible paccContainer, int iChildStart, int cChildren, [Out] object[] rgvarChildren, out int pcObtained);

    public static IntPtr FindMainWindow(int pid) {
        IntPtr best = IntPtr.Zero;
        EnumWindows((h, l) => {
            uint wpid = 0; GetWindowThreadProcessId(h, out wpid);
            if ((int)wpid != pid) return true;
            var sb = new System.Text.StringBuilder(256); GetWindowText(h, sb, 256);
            if (sb.ToString().IndexOf("SEP -", StringComparison.OrdinalIgnoreCase) >= 0) { best = h; return false; }
            return true;
        }, IntPtr.Zero);
        return best;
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
                                if (nm == "Vùng Tiêu đề đầu" && kc >= 70 && kc <= 110) {
                                    var hk = new object[Math.Min(kc, 12)]; int hg = 0;
                                    AccessibleChildren(ka, 0, hk.Length, hk, out hg);
                                    bool isWarranty = false;
                                    for (int c = 0; c < hg; c++) {
                                        var ca = hk[c] as Accessibility.IAccessible;
                                        string cn = ca != null ? (ca.get_accName(0) ?? "") : "";
                                        if (cn == "IMEI" || cn == "Ngày TN" || cn == "Mã lỗi đầu vào") { isWarranty = true; break; }
                                    }
                                    if (isWarranty) { found = h; return false; }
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

    public static List<string[]> ReadColumns(IntPtr gridHwnd, int[] colIndices) {
        var rows = new List<string[]>();
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        object obj;
        if (AccessibleObjectFromWindow(gridHwnd, 0xFFFFFFFC, ref iid, out obj) != 0 || obj == null) return rows;
        var acc = (Accessibility.IAccessible)obj;
        int n = acc.accChildCount;
        var kids = new object[n]; int got = 0;
        AccessibleChildren(acc, 0, n, kids, out got);

        Accessibility.IAccessible dataAcc = null;
        for (int i = 0; i < got; i++) {
            var ka = kids[i] as Accessibility.IAccessible;
            if (ka == null) continue;
            string nm = ""; try { nm = ka.get_accName(0) ?? ""; } catch {}
            if (nm == "Vùng Dữ liệu") { dataAcc = ka; break; }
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
            int cc = 0; try { cc = ra.accChildCount; } catch {}
            int need = Math.Min(cc, maxIdx + 1);
            var ck = new object[need]; int cgot = 0;
            AccessibleChildren(ra, 0, need, ck, out cgot);
            var vals = new string[colIndices.Length];
            for (int k = 0; k < colIndices.Length; k++) {
                int idx = colIndices[k];
                string cv = "";
                if (idx < cgot) {
                    var ca = ck[idx] as Accessibility.IAccessible;
                    if (ca != null) { try { cv = ca.get_accValue(0) ?? ""; } catch {} }
                }
                vals[k] = cv.Trim();
            }
            rows.Add(vals);
        }
        return rows;
    }
}
"@

Add-Type -TypeDefinition $code -ReferencedAssemblies @('Accessibility.dll')

$proc = Get-Process -Name 'SEP.Shell' -ErrorAction SilentlyContinue | Sort-Object StartTime -Descending | Select-Object -First 1
if (-not $proc) { throw 'SEP.Shell is not running on desktop.' }
$sepHwnd = [SepReaderV4]::FindMainWindow($proc.Id)
if ($sepHwnd -eq [IntPtr]::Zero) { $sepHwnd = $proc.MainWindowHandle }
$grid = [SepReaderV4]::FindWarrantyGrid($sepHwnd)
if ($grid -eq [IntPtr]::Zero) { throw 'Could not find SEP Warranty Grid. Ensure Bảo hành tab is open in SEP.' }

$SHOP_LOC = 'CPS-HCM-Q09-125LVV:T.tân'
$PBH_LOC  = 'Phòng bảo hành CellphoneS:Đ.phối'
$TRANSIT_TO_SHOP = "$PBH_LOC -> $SHOP_LOC"
$TARGET_STATUSES = @('Đang tiếp nhận', 'Đang sửa', 'Đang điều phối')

# Exact verified visual cell indices:
# 0=TT, 2=IMEI, 3=NgayTN, 4=HenKhach, 5=SO, 6=SDT, 7=TenKH, 8=KetQuaSua, 9=SanPham,
# 10=ViTri, 11=TrangThai, 20=MaHang, 26=MoTaTN, 27=LoaiBH, 51=NgayXuatBan, 53=NgayChuyen, 54=DaTraKhach,
# 76=NgayTTBHTra, 77=NgayShopNhan, 88=GhiChuPBH
$cols = [int[]]@(0, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 26, 27, 51, 53, 54, 76, 77, 88, 20)
$rawRows = [SepReaderV4]::ReadColumns($grid, $cols)
$today = if ($AsOfDate) { [datetime]::Parse($AsOfDate) } else { Get-Date }

# Load Lark PBH_125LVV_HCM + 125LVV _ NHẬP CŨ - ĐỔI LỖI directly from Lark Desktop cache — ZERO web browser / ZERO AI tokens
$larkDesktopCache = Join-Path $PSScriptRoot 'lark_pbh_cache.json'
$larkDoiLoiCache  = Join-Path $PSScriptRoot 'lark_doi_loi_cache.json'
$larkLegacyCache  = Join-Path $PSScriptRoot 'lark_pbh_latest.json'
$readLarkScript   = Join-Path $PSScriptRoot 'read_lark_pbh.ps1'
$larkRunning = $null -ne (Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match '^Lark$|^Feishu$' -and $_.MainWindowHandle -ne 0 } | Select-Object -First 1)
if (-not $LarkJsonPath -or -not (Test-Path $LarkJsonPath)) {
  $cacheStale = (-not (Test-Path $larkDesktopCache)) -or (((Get-Date) - (Get-Item $larkDesktopCache).LastWriteTime).TotalMinutes -gt 30)
  if ($cacheStale -and $larkRunning -and (Test-Path $readLarkScript)) {
    try { & $readLarkScript -GroupName 'PBH_125LVV_HCM' -CachePath $larkDesktopCache | Out-Null } catch {}
  }
  if (Test-Path $larkDesktopCache) { $LarkJsonPath = $larkDesktopCache }
  elseif (Test-Path $larkLegacyCache) { $LarkJsonPath = $larkLegacyCache }
}
$doiLoiStale = (-not (Test-Path $larkDoiLoiCache)) -or (((Get-Date) - (Get-Item $larkDoiLoiCache).LastWriteTime).TotalMinutes -gt 30)
if ($doiLoiStale -and $larkRunning -and (Test-Path $readLarkScript)) {
  try { & $readLarkScript -GroupName '125LVV _ NHẬP CŨ - ĐỔI LỖI' -CachePath $larkDoiLoiCache | Out-Null } catch {}
}
$larkDoiLoiBySo = @{}
if (Test-Path $larkDoiLoiCache) {
  try {
    $dl = Get-Content $larkDoiLoiCache -Raw -Encoding utf8 | ConvertFrom-Json
    foreach ($dItem in $dl.items) {
      if ($dItem.so) { $larkDoiLoiBySo[$dItem.so.ToUpper()] = $dItem }
    }
  } catch {}
}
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
$scriptDir = $PSScriptRoot
$statePath = Join-Path $scriptDir 'zalo_state.json'
$prevSeen = New-Object 'System.Collections.Generic.HashSet[string]'
$hasPrevState = $false
if (Test-Path $statePath) {
  $hasPrevState = $true
  $st = Get-Content $statePath -Raw -Encoding utf8 | ConvertFrom-Json
  foreach ($s in $st.seen_pbh_dphoi) { if ($s) { [void]$prevSeen.Add($s.ToUpper()) } }
}

# Load PBH form state to skip SOs already marked as having processing info
$pbhFormStatePath = Join-Path $scriptDir 'pbh_form_state.json'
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
  # Nhóm 2 (5-7 ngày LV): Bảo hành 1 đổi 1; Bảo hành RV-RN (chưa rơi); Thẩm định
  # Nhóm 1 (7-14 ngày LV): Bảo hành hãng; Sửa chữa dịch vụ; Bảo hành
  $isShortSla = ($loaiBh -match '(?i)thẩm định|1 đổi 1|1-1|rv-rn|đổi mới') -or ($moTaTn -match '(?i)thẩm định|1 đổi 1|5\s*[-–]\s*7\s*ngày')
  $slaWarn = if ($isShortSla) { 5 } else { 11 }
  $slaMax  = if ($isShortSla) { 7 } else { 14 }
  $missingInfoThreshold = if ($isShortSla) { 5 } else { 7 }

  $viTri = $r[9]
  $trangThai = $r[10]
  $ngayXuatBan = $r[13]
  $daTraKhach = ($r[15] -eq 'Đã đánh dấu')
  $ghiChuPbh = $r[18]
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

  # Message 1A: PBH -> Shop transit (still "Phòng bảo hành CellphoneS:Đ.phối -> CPS-HCM-Q09-125LVV:T.tân")
  $inTransitBack = ($viTri -eq $TRANSIT_TO_SHOP) -and ($trangThai -notin @('Đã hủy', 'Chờ xử lý kiểm kê'))
  $returnDateDt = $null
  $returnDateSrc = ''
  if ($inTransitBack) {
    if ($hasLarkInfo -and $larkBySo[$soKey].return_date) {
      $returnDateDt = Parse-AnyDate $larkBySo[$soKey].return_date
      $returnDateSrc = "Lark PBH báo chuyển về $($larkBySo[$soKey].return_date)"
    }
    if (-not $returnDateDt -and $r[16]) {
      $returnDateDt = Parse-AnyDate $r[16]
      $returnDateSrc = "Ngày TTBH trả $($r[16])"
    }
    if (-not $returnDateDt -and $r[14]) {
      $returnDateDt = Parse-AnyDate $r[14]
      $returnDateSrc = "Ngày chuyển $($r[14])"
    }
  }
  $daysInTransitBack = if ($returnDateDt) { [int][Math]::Floor(($today.Date - $returnDateDt.Date).TotalDays) } else { $null }
  $pbhToShopDelayed = $inTransitBack -and ($null -ne $daysInTransitBack) -and ($daysInTransitBack -ge 3)

  # Message 1B: Already received at shop (vi_tri starts with CPS-HCM-Q09-125LVV:T.tân, NOT in-transit to PBH),
  # has Ngày SHOP nhận [77], > 3 days since Ngày SHOP nhận, and NOT yet delivered to customer (c54 unchecked, not Cancelled/InventoryHold/Abandoned)
  $shopRecvDt = Parse-AnyDate $r[17]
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

  # Lark self-DM SO follow-up (>7d or >5d biz days AND missing repair info)
  $hasSepRepairInfo = Test-HasFaultOrRepairInfo $r[7]
  $larkSubmittedAt = ''
  if ($hasLarkInfo) {
    $lItem = $larkBySo[$soKey]
    $lNoteStr = if ($lItem.note) { [string]$lItem.note } else { '' }
    if ($lItem.submitted_at) {
      $larkSubmittedAt = [string]$lItem.submitted_at
    } elseif ($lNoteStr -match '(?i)ĐÃ TÌM THẤY THÔNG TIN|THÔNG TIN SO:|Thời gian record:') {
      if ($lNoteStr -match 'Thời gian record:\s*(\d{2}:\d{2})(?::\d{2})?\s*(\d{2}/\d{2})') {
        $larkSubmittedAt = "$($Matches[2]) $($Matches[1])"
      } elseif ($lItem.time -and ([string]$lItem.time) -match '(\d{4})-(\d{2})-(\d{2})\s+(\d{2}:\d{2})') {
        $larkSubmittedAt = "$($Matches[3])/$($Matches[2]) $($Matches[4])"
      } elseif ($lItem.time) {
        $larkSubmittedAt = [string]$lItem.time
      } else {
        $larkSubmittedAt = 'Group PBH'
      }
    }
  }
  $hasLarkRepairUpdate = $hasLarkInfo -and ($larkBySo[$soKey].section -eq 2 -or ($larkBySo[$soKey].note -and $larkBySo[$soKey].note -notmatch '(?i)ngoại quan|đã hỏi|đã submit'))
  $needLarkSoFollowup = $inTargetStatus -and ($viTri -ne $TRANSIT_TO_SHOP) -and ($viTri -ne $SHOP_LOC) -and ($null -ne $bizDays) -and ($bizDays -gt $missingInfoThreshold) -and (-not $hasSepRepairInfo) -and (-not $hasLarkRepairUpdate) -and (-not $skipFormSoSet.Contains($soKey))

  $rawLarkNote = if ($hasLarkInfo -and $larkBySo[$soKey].note) { [string]$larkBySo[$soKey].note } else { '' }
  $hasDoiLoiGroup = $larkDoiLoiBySo.ContainsKey($soKey)
  if ($hasDoiLoiGroup) {
    $dlNote = "[Nhập cũ - Đổi lỗi] $($larkDoiLoiBySo[$soKey].note)"
    $rawLarkNote = if ($rawLarkNote) { "$rawLarkNote | $dlNote" } else { $dlNote }
  }
  $exCheckNorm = (("$($r[7]) $ghiChuPbh $rawLarkNote").Normalize([System.Text.NormalizationForm]::FormC)) -replace "[\u200B\u200C]", ""
  $hasExchangeInfoOnLark = $hasDoiLoiGroup -or ($exCheckNorm.ToLowerInvariant() -match '(shop\s*(test\s*lại\s*đúng\s*lỗi\s*)?đổi\s*mới|đổi\s*mới\s*(cho\s*khách|tại\s*shop)|thông\s*tin\s*đổi\s*lỗi\s*từ\s*pbh|chờ\s*đổi\s*lỗi|yêu\s*cầu\s*shop\s*đổi)')
  $exchangeNotCompletedSep = $hasExchangeInfoOnLark -and ($trangThai -ne 'Hoàn thành') -and (-not $daTraKhach)
  if ($exchangeNotCompletedSep) {
    $warnPrefix = '⚠️ ĐÃ CÓ THÔNG TIN ĐỔI LỖI TRÊN LARK — CHƯA HOÀN THÀNH TRÊN SEP!'
    $rawLarkNote = if ($rawLarkNote) { "$warnPrefix | $rawLarkNote" } else { $warnPrefix }
  }

  $rec = [pscustomobject]@{
    tt = $r[0]; so = $so; imei = $r[1]; ngay_tn = $r[2]; hen_khach = $r[3]
    sdt = $r[5]; ten_khach = $r[6]; ket_qua_sua = $r[7]; san_pham = $r[8]; ma_hang = $r[19]
    vi_tri = $viTri; trang_thai = $trangThai; mo_ta_tn = $moTaTn; loai_bh = $loaiBh; ghi_chu_pbh = $ghiChuPbh
    ngay_xuat_ban = $ngayXuatBan; ngay_chuyen = $r[14]; da_tra_khach = $daTraKhach
    ngay_ttbh_tra = $r[16]; ngay_shop_nhan = $r[17]
    lark_return_date = if ($hasLarkInfo -and $larkBySo[$soKey].return_date) { $larkBySo[$soKey].return_date } else { '' }
    lark_note = $rawLarkNote
    lark_submitted_at = $larkSubmittedAt
    exchange_not_completed_sep = $exchangeNotCompletedSep
    has_lark_info = $hasLarkInfo
    has_lark_repair_update = $hasLarkRepairUpdate
    skip_form_followup = $skipFormSoSet.Contains($soKey)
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

# --- MESSAGE 1: SO đã xử lý & chuyển về shop chưa nhận / đã nhận quá 3 ngày chưa trả khách ---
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

# Include any Lark sec2 items still present on SEP that weren't listed above (ignore items absent from SEP = already completed)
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

# --- MESSAGE 2: CẢNH BÁO SHOP → PBH ≥ 3 NGÀY CHƯA CẬP NHẬT PBH ---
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

# --- MESSAGE 3: CẢNH BÁO HẠN BẢO HÀNH (trừ T7, CN & lễ VN) + nhắc PBH 10 ngày & Zalo ---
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

# Export active SO snapshot for Android app & auto-sync to Firestore if configured
$exchangePattern = '(?i)(shop\s*(test\s*lại\s*đúng\s*lỗi\s*)?đổi\s*mới|đổi\s*mới\s*(cho\s*khách|tại\s*shop)|thông\s*tin\s*đổi\s*lỗi\s*từ\s*pbh|chờ\s*đổi\s*lỗi|yêu\s*cầu\s*shop\s*đổi)'
$stockCachePath = Join-Path $scriptDir 'stock_cache_latest.json'
$stockByKey = @{}

# Always load last cached stock results so normal syncs preserve stock info without touching SEP stock tabs
if (Test-Path $stockCachePath) {
  try {
    $cachedObj = Get-Content $stockCachePath -Raw -Encoding utf8 | ConvertFrom-Json
    if ($cachedObj) { foreach ($p in $cachedObj.PSObject.Properties) { $stockByKey[$p.Name] = $p.Value } }
  } catch {}
} elseif (Test-Path (Join-Path $scriptDir 'sep_android_latest.json')) {
  try {
    $prevOrders = Get-Content (Join-Path $scriptDir 'sep_android_latest.json') -Raw -Encoding utf8 | ConvertFrom-Json
    foreach ($po in $prevOrders) {
      if ($po.stock_status) {
        $pk = if ($po.ma_hang) { "$($po.ma_hang.Trim())|$($po.san_pham.Trim())" } else { "$($po.san_pham)".Trim() }
        if ($pk) {
          $stockByKey[$pk] = [pscustomobject]@{
            stock_status = $po.stock_status; stock_shop_qty = [int]$po.stock_shop_qty
            stock_matched_sku = [string]$po.stock_matched_sku
            stock_sn_list = "$($po.stock_sn_list)"; stock_other_shops = "$($po.stock_other_shops)"
          }
        }
      }
    }
  } catch {}
}

$exchangeQueries = @()
foreach ($r in $records) {
  $comb = (("$($r.ket_qua_sua) $($r.ghi_chu_pbh) $($r.lark_note)").Normalize([System.Text.NormalizationForm]::FormC)) -replace "[\u200B\u200C]", ""
  if ($comb.ToLowerInvariant() -match $exchangePattern -and -not [string]::IsNullOrWhiteSpace($r.san_pham)) {
    $qKey = if (-not [string]::IsNullOrWhiteSpace($r.ma_hang)) { "$($r.ma_hang.Trim())|$($r.san_pham.Trim())" } else { $r.san_pham.Trim() }
    $exchangeQueries += $qKey
  }
}

# Only run SEP stock check when explicitly requested (-CheckStock) via the "Check tồn kho" button
$stockScript = Join-Path $scriptDir 'check_sep_stock.ps1'
if ($CheckStock -and $exchangeQueries.Count -gt 0 -and (Test-Path $stockScript)) {
  try {
    $stockJson = & $stockScript -ProductNames $exchangeQueries -AutoOpenTabs
    if ($stockJson -and $stockJson.Trim().StartsWith('{')) {
      $parsedStock = $stockJson | ConvertFrom-Json
      foreach ($p in $parsedStock.PSObject.Properties) { $stockByKey[$p.Name] = $p.Value }
      [System.IO.File]::WriteAllText($stockCachePath, ($stockByKey | ConvertTo-Json -Depth 4), $utf8NoBom)
    }
  } catch {
    Write-Warning "Stock check skipped: $($_.Exception.Message)"
  }
}

# Load 48h stock-request log from Lark group "125LVV _ ĐƠN HÀNG" (lark_don_hang_latest.json)
$larkDonHangPath = Join-Path $scriptDir 'lark_don_hang_latest.json'
$donHangRequests = @()
if (Test-Path $larkDonHangPath) {
  try {
    $dhObj = Get-Content $larkDonHangPath -Raw -Encoding utf8 | ConvertFrom-Json
    if ($dhObj -and $dhObj.requests) {
      $donHangRequests = @($dhObj.requests)
    }
  } catch {}
}

$androidOrders = @($records | Where-Object {
  $_.in_target_status -or $_.in_transit_back -or (
    (-not $_.da_tra_khach) -and
    ($_.trang_thai -notin @('Đã hủy', 'Chờ xử lý kiểm kê')) -and
    ($_.ghi_chu_pbh -notmatch '(?i)KHÁCH BỎ KHÔNG NHẬN LẠI') -and
    ($_.trang_thai -eq 'Hoàn thành' -or $_.vi_tri -eq $SHOP_LOC -or $_.vi_tri -like "$SHOP_LOC -> *T.ngân*")
  )
} | ForEach-Object {
  $lookupKey = if (-not [string]::IsNullOrWhiteSpace($_.ma_hang)) { "$($_.ma_hang.Trim())|$($_.san_pham.Trim())" } else { "$($_.san_pham)".Trim() }
  $stInfo = if ($lookupKey -and $stockByKey.ContainsKey($lookupKey)) { $stockByKey[$lookupKey] } else { $null }
  $soUpper = "$($_.so)".Trim().ToUpper()
  $skuUpper = "$($_.ma_hang)".Trim().ToUpper()
  $matchedDonHang = $null
  foreach ($dh in $donHangRequests) {
    $dhSo = "$($dh.so)".Trim().ToUpper()
    $dhSku = "$($dh.ma_hang)".Trim().ToUpper()
    if ($dhSo -eq $soUpper -and (!$dhSku -or $dhSku -eq $skuUpper)) {
      $matchedDonHang = $dh
      break
    }
  }
  $reqByText = if ($matchedDonHang) {
    $snd = if ($matchedDonHang.sender) { $matchedDonHang.sender } else { 'Shop 125LVV' }
    $tm  = if ($matchedDonHang.time) { " • $($matchedDonHang.time)" } else { '' }
    "$snd$tm (Lark ĐƠN HÀNG)"
  } else { '' }
  $ackText = ''
  if ($matchedDonHang -and $matchedDonHang.ack_by) {
    $ackTm = if ($matchedDonHang.ack_time) { " • $($matchedDonHang.ack_time)" } else { '' }
    $ackDetail = if ($matchedDonHang.ack_ycc) { " • $($matchedDonHang.ack_ycc)" } else { '' }
    $ackText = "$($matchedDonHang.ack_by) đã nhận$ackDetail$ackTm"
  }
  [pscustomobject]@{
    so = $_.so; tt = $_.tt; imei = $_.imei; ngay_tn = $_.ngay_tn; hen_khach = $_.hen_khach
    sdt = $_.sdt; ten_khach = $_.ten_khach; ket_qua_sua = $_.ket_qua_sua; san_pham = $_.san_pham; ma_hang = $_.ma_hang
    vi_tri = $_.vi_tri; trang_thai = $_.trang_thai; mo_ta_tn = $_.mo_ta_tn; loai_bh = $_.loai_bh
    ghi_chu_pbh = $_.ghi_chu_pbh; ngay_xuat_ban = $_.ngay_xuat_ban; ngay_chuyen = $_.ngay_chuyen; da_tra_khach = $_.da_tra_khach
    ngay_ttbh_tra = $_.ngay_ttbh_tra; ngay_shop_nhan = $_.ngay_shop_nhan; zalo_new = $_.zalo_new
    return_date_src = $_.return_date_src; lark_return_date = $_.lark_return_date; lark_note = $_.lark_note
    lark_submitted_at = $_.lark_submitted_at
    exchange_not_completed_sep = [bool]$_.exchange_not_completed_sep
    has_lark_info = $_.has_lark_info; has_lark_repair_update = $_.has_lark_repair_update
    skip_form_followup = $_.skip_form_followup
    stock_status = if ($stInfo) { [string]$stInfo.stock_status } else { '' }
    stock_matched_sku = if ($stInfo) { [string]$stInfo.stock_matched_sku } else { '' }
    stock_shop_qty = if ($stInfo) { [int]$stInfo.stock_shop_qty } else { 0 }
    stock_sn_list = if ($stInfo) { [string]$stInfo.stock_sn_list } else { '' }
    stock_other_shops = if ($stInfo) { [string]$stInfo.stock_other_shops } else { '' }
    stock_requested_by = $reqByText
    stock_ack = $ackText
  }
})
# Preserve source-message links from the local Lark Desktop reader.
$mergeLark = Join-Path $scriptDir 'merge_lark_results.ps1'
if (Test-Path -LiteralPath $mergeLark) {
  $androidOrders = @(& $mergeLark -Orders $androidOrders -CachePaths @($larkDesktopCache, $larkDoiLoiCache))
}
$androidJsonPath = Join-Path $scriptDir 'sep_android_latest.json'
$sdtWorkerPath = Join-Path $scriptDir 'check_missing_sdt.ps1'
if ($androidOrders.Count -gt 0 -and (Test-Path -LiteralPath $sdtWorkerPath)) {
  try {
    & $sdtWorkerPath -Orders $androidOrders -GridHwnd $grid -PreviousOrdersJsonPath $androidJsonPath
  } catch {
    Write-Warning "Không hoàn tất kiểm tra SĐT trên Tiếp nhận: $($_.Exception.Message)"
  }
}
$androidJsonContent = if ($androidOrders.Count -eq 0) { '[]' } elseif ($androidOrders.Count -eq 1) { "[$($androidOrders[0] | ConvertTo-Json -Depth 4 -Compress)]" } else { $androidOrders | ConvertTo-Json -Depth 4 -Compress }
[System.IO.File]::WriteAllText($androidJsonPath, $androidJsonContent, $utf8NoBom)

# Check stock arrival for requested/waiting Shop Exchange SOs -> notify via Telegram once when IN_SHOP
$reqStatePath = Join-Path $scriptDir 'stock_request_state.json'
$prevStockPath = Join-Path $scriptDir 'prev_stock_state.json'
$tgScript = 'C:\Users\ASUS\.gemini\antigravity\scratch\telegram-notifier\send_telegram.ps1'

$reqStateMap = @{}
if (Test-Path $reqStatePath) {
  try {
    $rsObj = Get-Content $reqStatePath -Raw -Encoding utf8 | ConvertFrom-Json
    if ($rsObj) { foreach ($p in $rsObj.PSObject.Properties) { $reqStateMap[$p.Name.ToUpper()] = $p.Value } }
  } catch {}
}
$prevStockMap = @{}
if (Test-Path $prevStockPath) {
  try {
    $psObj = Get-Content $prevStockPath -Raw -Encoding utf8 | ConvertFrom-Json
    if ($psObj) { foreach ($p in $psObj.PSObject.Properties) { $prevStockMap[$p.Name.ToUpper()] = [string]$p.Value } }
  } catch {}
}

$arrivedAlerts = @()
$nextStockMap = @{}
foreach ($ao in $androidOrders) {
  if ([string]::IsNullOrWhiteSpace($ao.stock_status)) { continue }
  $soK = $ao.so.ToUpper()
  $nextStockMap[$soK] = $ao.stock_status
  if ($ao.stock_status -eq 'IN_SHOP' -and $ao.stock_shop_qty -gt 0) {
    $reqEntry = if ($reqStateMap.ContainsKey($soK)) { $reqStateMap[$soK] } else { $null }
    $wasRequestedAndPending = ($null -ne $reqEntry) -and (-not [bool]$reqEntry.notified_arrived)
    $prevSt = if ($prevStockMap.ContainsKey($soK)) { $prevStockMap[$soK] } else { '' }
    $transitionedToInShop = ($prevSt -in @('OTHER_SHOPS', 'OUT_OF_STOCK'))
    if ($wasRequestedAndPending -or $transitionedToInShop) {
      $reqInfo = if ($reqEntry -and $reqEntry.requested_at) { "`n• Đã xin hàng lúc: $($reqEntry.requested_at) ($($reqEntry.region_label))" } else { '' }
      $arrivedAlerts += "✅ HÀNG ĐỔI MỚI ĐÃ VỀ SHOP 125LVV!`n• Số SO: $($ao.so)`n• Sản phẩm: $($ao.san_pham) (Mã: $($ao.ma_hang))`n• Khả dụng tại 125LVV: $($ao.stock_shop_qty)$reqInfo`n→ Có thể đổi mới & trả khách ngay!"
      if ($reqEntry) {
        $reqEntry | Add-Member -NotePropertyName 'notified_arrived' -NotePropertyValue $true -Force
      }
    }
  }
}

if ($nextStockMap.Count -gt 0) {
  [System.IO.File]::WriteAllText($prevStockPath, ($nextStockMap | ConvertTo-Json -Depth 3), $utf8NoBom)
}
if ($reqStateMap.Count -gt 0) {
  [System.IO.File]::WriteAllText($reqStatePath, ($reqStateMap | ConvertTo-Json -Depth 4), $utf8NoBom)
}
if ($arrivedAlerts.Count -gt 0 -and (Test-Path $tgScript)) {
  try {
    $tgMsg = $arrivedAlerts -join "`n`n"
    & $tgScript -Message $tgMsg | Out-Null
  } catch {
    Write-Warning "Telegram stock-arrival alert failed: $($_.Exception.Message)"
  }
}

$firestoreSyncScript = Join-Path $scriptDir 'sync_sep_to_firestore.ps1'
$firestoreConfigPath = Join-Path $scriptDir 'firebase_sync_config.json'
if ((Test-Path $firestoreSyncScript) -and (Test-Path $firestoreConfigPath)) {
  try {
    $syncOut = & $firestoreSyncScript -OrdersJsonPath $androidJsonPath -ShiftLabel $ShiftLabel -ConfigPath $firestoreConfigPath
    if ($syncOut) { Write-Output $syncOut }
  } catch {
    Write-Warning "Firestore sync failed (Telegram report unaffected): $($_.Exception.Message)"
  }
}

Write-Output "OK | target=$($targetOrders.Count) | pbhToShopDelay=$($pbhToShopDelayedList.Count) | shopRecvOver3d=$($shopRecvOver3dList.Count) | normalReturning=$($normalReturning.Count) | shopToPbhDelay=$($shopToPbhList.Count) | sla=$($slaList.Count) | ask10d=$($askPbhList.Count) | zaloNew=$($zaloList.Count) | larkSoFollowup=$($larkSoFollowupList.Count) [$($larkSoFollowupList -join ', ')]"
