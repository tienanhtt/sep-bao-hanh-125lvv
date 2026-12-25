param(
  [string]$CoursesUrl = 'https://dieuphuc.sg.larksuite.com/app/SyJ1blMYoaTeeMs6Va2lTt5Zgzc?pageId=pgeqKolSeTNfy8wg',
  [string]$OutPath = 'C:\Users\ASUS\.gemini\antigravity\scratch\sep-analyzer\chrome_courses_report.txt',
  [long]$TargetHwnd = 0,
  [switch]$Reload
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class ChromeWinHelper {
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int X, int Y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint dwFlags, int dx, int dy, int dwData, UIntPtr dwExtraInfo);
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
}
"@

function Get-ChromeWindows {
  $all = @(Get-Process -Name 'chrome' -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 })
  if ($TargetHwnd -ne 0) {
    return @($all | Where-Object { $_.MainWindowHandle.ToInt64() -eq $TargetHwnd })
  }
  return $all
}

function Find-CoursesTab($chromeProcs) {
  $tabCond = New-Object System.Windows.Automation.PropertyCondition(
    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
    [System.Windows.Automation.ControlType]::TabItem
  )
  foreach ($c in $chromeProcs) {
    $root = [System.Windows.Automation.AutomationElement]::FromHandle($c.MainWindowHandle)
    $tabs = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, $tabCond)
    $activeTab = $null
    $courseTab = $null
    foreach ($t in $tabs) {
      $nm = $t.Current.Name
      if ([string]::IsNullOrWhiteSpace($nm)) { continue }
      try {
        $sel = $t.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
        if ($sel -and $sel.Current.IsSelected) { $activeTab = $t }
      } catch {}
      if ($nm -like '*TRAINING INTELLIGENCE HUB*' -or $nm -like '*Khóa học của tôi*') {
        $courseTab = $t
      }
    }
    if ($courseTab) {
      return [pscustomobject]@{ Process = $c; Root = $root; CourseTab = $courseTab; PrevTab = $activeTab }
    }
  }
  return $null
}

function Get-DocNodes($root) {
  $docCond = New-Object System.Windows.Automation.PropertyCondition(
    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
    [System.Windows.Automation.ControlType]::Document
  )
  $docs = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, $docCond)
  foreach ($d in $docs) {
    if ($d.Current.Name -like '*TRAINING INTELLIGENCE HUB*' -or $d.Current.Name -like '*Khóa học*') {
      return $d
    }
  }
  if ($docs.Count -gt 0) { return $docs[0] }
  return $null
}

function Get-DocTextList($doc) {
  $all = $doc.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
  $list = New-Object 'System.Collections.Generic.List[string]'
  for ($i = 0; $i -lt $all.Count; $i++) {
    $nm = $all[$i].Current.Name
    if ([string]::IsNullOrWhiteSpace($nm)) { continue }
    $clean = ($nm -replace '\s+', ' ').Trim()
    if ($clean.Length -ge 1) {
      $list.Add($clean)
    }
  }
  return $list
}

function Invoke-TabHeader($doc, [string]$label, [int]$occurrenceIndex = 0) {
  $cond = New-Object System.Windows.Automation.PropertyCondition(
    [System.Windows.Automation.AutomationElement]::NameProperty,
    $label
  )
  $matches = $doc.FindAll([System.Windows.Automation.TreeScope]::Descendants, $cond)
  if ($matches.Count -le $occurrenceIndex) { return $false }
  $el = $matches[$occurrenceIndex]
  $walker = [System.Windows.Automation.TreeWalker]::ControlViewWalker
  $cur = $el
  for ($depth = 0; $depth -lt 4 -and $cur -ne $null; $depth++) {
    try {
      $inv = $cur.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern)
      if ($inv) {
        $inv.Invoke()
        return $true
      }
    } catch {}
    $cur = $walker.GetParent($cur)
  }
  return $false
}

function Extract-Between($lines, [string]$startMarker, [string[]]$endMarkers, [int]$startOccurrence = 0) {
  $foundOcc = 0
  $startIdx = -1
  for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -eq $startMarker) {
      if ($foundOcc -eq $startOccurrence) { $startIdx = $i + 1; break }
      $foundOcc++
    }
  }
  if ($startIdx -lt 0) { return @() }
  $res = New-Object 'System.Collections.Generic.List[string]'
  $seen = New-Object 'System.Collections.Generic.HashSet[string]'
  for ($i = $startIdx; $i -lt $lines.Count; $i++) {
    $val = $lines[$i]
    if ($endMarkers -contains $val) { break }
    if ($val -in @('Thời gian', 'Google Map', 'Xem chi tiết', 'Tương tác', 'Thêm bản ghi', 'Lọc', 'Sắp xếp')) { continue }
    if ($val.Length -ge 2 -and $seen.Add($val)) {
      $res.Add($val)
    }
  }
  return @($res)
}

$prevFg = [ChromeWinHelper]::GetForegroundWindow()
$chromes = Get-ChromeWindows
$openedNewTab = $false
$found = $null

if ($chromes.Count -gt 0) {
  $found = Find-CoursesTab $chromes
}

if (-not $found) {
  # Open Courses URL directly in Chrome PC using the user's logged-in profile
  Start-Process 'chrome.exe' -ArgumentList $CoursesUrl
  $openedNewTab = $true
  for ($w = 0; $w -lt 18; $w++) {
    Start-Sleep -Seconds 1
    $chromes = Get-ChromeWindows
    if ($chromes.Count -gt 0) {
      $found = Find-CoursesTab $chromes
      if ($found) {
        $docCheck = Get-DocNodes $found.Root
        if ($docCheck) {
          $txtCheck = Get-DocTextList $docCheck
          if ($txtCheck -contains 'LỚP HỌC ĐƯỢC ĐĂNG KÝ' -or $txtCheck -contains 'CÁC LỚP ĐÀO TẠO') {
            break
          }
        }
      }
    }
  }
}

if (-not $found) {
  Write-Output 'CHROME_COURSES_NOT_LOADED'
  exit 2
}

# Select Courses tab silently
try {
  $sel = $found.CourseTab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
  if ($sel -and -not $sel.Current.IsSelected) {
    $sel.Select()
    Start-Sleep -Milliseconds 700
  }
} catch {}

# Optional reload via Chrome toolbar Reload button (silent UIA Invoke)
if ($Reload -and -not $openedNewTab) {
  $btnCond = New-Object System.Windows.Automation.PropertyCondition(
    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
    [System.Windows.Automation.ControlType]::Button
  )
  $btns = $found.Root.FindAll([System.Windows.Automation.TreeScope]::Descendants, $btnCond)
  foreach ($b in $btns) {
    $bn = $b.Current.Name
    if ($bn -in @('Reload', 'Tải lại', 'Reload this page', 'Tải lại trang này')) {
      try {
        $b.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
        Start-Sleep -Seconds 6
      } catch {}
      break
    }
  }
}

$doc = $null
for ($dw = 0; $dw -lt 6; $dw++) {
  $doc = Get-DocNodes $found.Root
  if ($doc) { break }
  Start-Sleep -Seconds 1
}
if (-not $doc) {
  Write-Output 'CHROME_COURSES_NO_DOC'
  exit 3
}

# Ensure lazy-loaded sections ("CÁC LỚP ĐÀO TẠO" & "CÁC LỚP HỌC E-LEARNING") are rendered
$linesInit = Get-DocTextList $doc
if (-not ($linesInit -contains 'CÁC LỚP ĐÀO TẠO') -or -not ($linesInit -contains 'CÁC LỚP HỌC E-LEARNING')) {
  # Try silent ScrollIntoView on bottom anchor first
  foreach ($anchor in @('LỊCH THAM GIA ĐÀO TẠO', 'Lark Base')) {
    $el = $doc.FindFirst([System.Windows.Automation.TreeScope]::Descendants, (New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::NameProperty, $anchor)))
    if ($el) {
      try {
        $si = $el.GetCurrentPattern([System.Windows.Automation.ScrollItemPattern]::Pattern)
        if ($si) { $si.ScrollIntoView(); Start-Sleep -Seconds 1 }
      } catch {}
    }
  }
  $linesInit = Get-DocTextList $doc
  if (-not ($linesInit -contains 'CÁC LỚP ĐÀO TẠO')) {
    # Silent UIA ScrollPattern fallback (never steals focus or moves mouse)
    try {
      $sp = $doc.GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern)
      if ($sp -and $sp.Current.VerticallyScrollable) {
        for ($k = 0; $k -lt 5; $k++) {
          $sp.Scroll([System.Windows.Automation.ScrollAmount]::NoAmount, [System.Windows.Automation.ScrollAmount]::LargeIncrement)
          Start-Sleep -Milliseconds 300
        }
        Start-Sleep -Seconds 1
        $linesInit = Get-DocTextList $doc
      }
    } catch {}
  }
}

# 1. Read General Info & Registered Courses
$fullName = ''; $empId = ''; $completedCount = ''
for ($i = 0; $i -lt $linesInit.Count - 1; $i++) {
  if ($linesInit[$i] -eq 'Họ và tên' -and -not $fullName) { $fullName = $linesInit[$i+1] }
  if ($linesInit[$i] -eq 'Mã nhân viên' -and -not $empId) { $empId = $linesInit[$i+1] }
  if ($linesInit[$i] -eq 'Tổng lớp học đã hoàn thành' -and -not $completedCount) { $completedCount = $linesInit[$i+1] }
}
$registered = Extract-Between $linesInit 'Tỷ lệ tham gia' @('LỚP HỌC ĐƯỢC ĐĂNG KÝ', 'LỊCH THAM GIA ĐÀO TẠO') 0

# 2. CÁC LỚP ĐÀO TẠO -> Đang diễn ra
[void](Invoke-TabHeader $doc 'Đang diễn ra' 0)
Start-Sleep -Milliseconds 1200
$linesOngoing = Get-DocTextList $doc
$trainingOngoing = Extract-Between $linesOngoing 'Đã hoàn thành' @('CÁC LỚP ĐÀO TẠO', 'CÁC LỚP HỌC E-LEARNING') 0

# 3. CÁC LỚP ĐÀO TẠO -> Vắng tham gia
[void](Invoke-TabHeader $doc 'Vắng tham gia' 0)
Start-Sleep -Milliseconds 1500
$linesAbsent = Get-DocTextList $doc
$trainingAbsent = Extract-Between $linesAbsent 'Đã hoàn thành' @('CÁC LỚP ĐÀO TẠO', 'CÁC LỚP HỌC E-LEARNING') 0

# Reset CÁC LỚP ĐÀO TẠO back to Đang diễn ra
[void](Invoke-TabHeader $doc 'Đang diễn ra' 0)

# 4. CÁC LỚP HỌC E-LEARNING -> Đang diễn ra
$elearnOngoing = @()
$elearnFailed = @()
if ($linesInit -contains 'CÁC LỚP HỌC E-LEARNING') {
  [void](Invoke-TabHeader $doc 'Đang diễn ra' 1)
  Start-Sleep -Milliseconds 1200
  $linesElOngoing = Get-DocTextList $doc
  $elearnOngoing = Extract-Between $linesElOngoing 'Đã hoàn thành' @('LỊCH THAM GIA ĐÀO TẠO APPLE THÁNG 12', 'Thêm bản ghi', 'Lọc', 'Do') 1

  [void](Invoke-TabHeader $doc 'Không đạt' 0)
  Start-Sleep -Milliseconds 1500
  $linesElFailed = Get-DocTextList $doc
  $elearnFailed = Extract-Between $linesElFailed 'Đã hoàn thành' @('LỊCH THAM GIA ĐÀO TẠO APPLE THÁNG 12', 'Thêm bản ghi', 'Lọc', 'Do') 1

  # Reset E-Learning back to Đang diễn ra
  [void](Invoke-TabHeader $doc 'Đang diễn ra' 1)
}

# Restore user's previously active tab & foreground window
if ($found.PrevTab -and $found.PrevTab -ne $found.CourseTab) {
  try {
    $prevSel = $found.PrevTab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
    if ($prevSel) { $prevSel.Select() }
  } catch {}
}
if ($prevFg -ne [IntPtr]::Zero -and $prevFg -ne $found.Process.MainWindowHandle) {
  try { [void][ChromeWinHelper]::SetForegroundWindow($prevFg) } catch {}
}

$nowStr = (Get-Date).ToString('dd/MM/yyyy HH:mm:ss')
$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine("=== KHÓA HỌC CỦA TÔI (CHROME PC — $nowStr) ===")
[void]$sb.AppendLine("Tài khoản: $fullName ($empId) | Tổng lớp hoàn thành: $completedCount")
[void]$sb.AppendLine("")
[void]$sb.AppendLine("[LỚP HỌC ĐƯỢC ĐĂNG KÝ]")
if ($registered.Count -eq 0) { [void]$sb.AppendLine("- (Không có)") } else { foreach ($x in $registered) { [void]$sb.AppendLine("- $x") } }
[void]$sb.AppendLine("")
[void]$sb.AppendLine("[CÁC LỚP ĐÀO TẠO — ĐANG DIỄN RA / SẮP DIỄN RA]")
if ($trainingOngoing.Count -eq 0) { [void]$sb.AppendLine("- (Không có)") } else { foreach ($x in $trainingOngoing) { [void]$sb.AppendLine("- $x") } }
[void]$sb.AppendLine("")
[void]$sb.AppendLine("[CÁC LỚP ĐÀO TẠO — VẮNG THAM GIA]")
if ($trainingAbsent.Count -eq 0) { [void]$sb.AppendLine("- (Không có)") } else { foreach ($x in $trainingAbsent) { [void]$sb.AppendLine("- $x") } }
[void]$sb.AppendLine("")
[void]$sb.AppendLine("[CÁC LỚP HỌC E-LEARNING — ĐANG DIỄN RA]")
if ($elearnOngoing.Count -eq 0) { [void]$sb.AppendLine("- (Không có)") } else { foreach ($x in $elearnOngoing) { [void]$sb.AppendLine("- $x") } }
[void]$sb.AppendLine("")
[void]$sb.AppendLine("[CÁC LỚP HỌC E-LEARNING — KHÔNG ĐẠT]")
if ($elearnFailed.Count -eq 0) { [void]$sb.AppendLine("- (Không có)") } else { foreach ($x in $elearnFailed) { [void]$sb.AppendLine("- $x") } }

[System.IO.File]::WriteAllText($OutPath, $sb.ToString().Trim(), [System.Text.UTF8Encoding]::new($false))
Write-Output ("COURSES_CHROME_OK | registered={0} | ongoing={1} | absent={2} | elearn_ongoing={3} | elearn_failed={4} | out={5}" -f $registered.Count, $trainingOngoing.Count, $trainingAbsent.Count, $elearnOngoing.Count, $elearnFailed.Count, $OutPath)
