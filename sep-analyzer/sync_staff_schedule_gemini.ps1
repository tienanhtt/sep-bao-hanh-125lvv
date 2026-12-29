param(
  [string]$GeminiScheduleUrl = 'https://gemini.google.com/app/cffdd3c4d37f3f67',
  [string]$OutScheduleJson = 'C:\Users\ASUS\.gemini\antigravity\scratch\sep-warranty-pc\weekly_staff_schedule.json',
  [switch]$ForceAskGemini
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes
Add-Type -AssemblyName System.Windows.Forms

Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Threading;

public class GeminiUiaInput {
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
  [DllImport("user32.dll", SetLastError=true)] public static extern uint SendInput(uint nInputs, INPUT[] pInputs, int cbSize);
  [StructLayout(LayoutKind.Sequential)] public struct INPUT { public uint type; public INPUTUNION U; }
  [StructLayout(LayoutKind.Explicit)] public struct INPUTUNION { [FieldOffset(0)] public MOUSEINPUT mi; [FieldOffset(0)] public KEYBDINPUT ki; }
  [StructLayout(LayoutKind.Sequential)] public struct MOUSEINPUT { public int dx, dy; public uint mouseData, dwFlags, time; public IntPtr dwExtraInfo; }
  [StructLayout(LayoutKind.Sequential)] public struct KEYBDINPUT { public ushort wVk, wScan; public uint dwFlags, time; public IntPtr dwExtraInfo; }

  public static void ClickAt(int x, int y) {
    SetCursorPos(x, y); Thread.Sleep(45);
    mouse_event(2, 0, 0, 0, UIntPtr.Zero); Thread.Sleep(35);
    mouse_event(4, 0, 0, 0, UIntPtr.Zero);
  }
  public static void SendText(string s) {
    var list = new List<INPUT>(s.Length * 2);
    foreach (char c in s) {
      var d = new INPUT { type = 1 }; d.U.ki.wScan = (ushort)c; d.U.ki.dwFlags = 4;
      var u = new INPUT { type = 1 }; u.U.ki.wScan = (ushort)c; u.U.ki.dwFlags = 6;
      list.Add(d); list.Add(u);
    }
    SendInput((uint)list.Count, list.ToArray(), Marshal.SizeOf(typeof(INPUT)));
  }
}
"@

$chromes = @(Get-Process -Name 'chrome' -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 })
if ($chromes.Count -eq 0) {
  # Auto-open Chrome to the Gemini schedule conversation if Chrome is closed
  Start-Process 'chrome.exe' -ArgumentList $GeminiScheduleUrl
  Start-Sleep -Seconds 5
  $chromes = @(Get-Process -Name 'chrome' -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 })
}
if ($chromes.Count -eq 0) { throw "Không thể mở Google Chrome để kiểm tra Lịch làm việc cá nhân tuần." }

$tabCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::TabItem)
$docCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Document)

$targetProc = $null
$targetRoot = $null
$geminiTab  = $null

foreach ($c in $chromes) {
  $r = [System.Windows.Automation.AutomationElement]::FromHandle($c.MainWindowHandle)
  $tabs = $r.FindAll([System.Windows.Automation.TreeScope]::Descendants, $tabCond)
  foreach ($t in $tabs) {
    $nm = $t.Current.Name
    if ($nm -like '*Lịch làm việc cá nhân tuần*' -or $nm -like '*Gemini*') {
      $targetProc = $c; $targetRoot = $r; $geminiTab = $t
      if ($nm -like '*Lịch làm việc cá nhân tuần*') { break }
    }
  }
  if ($geminiTab -and $geminiTab.Current.Name -like '*Lịch làm việc cá nhân tuần*') { break }
}

if (-not $geminiTab) {
  Start-Process 'chrome.exe' -ArgumentList $GeminiScheduleUrl
  Start-Sleep -Seconds 5
  $chromes = @(Get-Process -Name 'chrome' -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 })
  foreach ($c in $chromes) {
    $r = [System.Windows.Automation.AutomationElement]::FromHandle($c.MainWindowHandle)
    $tabs = $r.FindAll([System.Windows.Automation.TreeScope]::Descendants, $tabCond)
    foreach ($t in $tabs) {
      if ($t.Current.Name -like '*Lịch làm việc*' -or $t.Current.Name -like '*Gemini*') {
        $targetProc = $c; $targetRoot = $r; $geminiTab = $t; break
      }
    }
  }
}

if (-not $targetRoot) { throw "Không tìm thấy tab Gemini trên Chrome." }

try {
  $sel = $geminiTab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
  if ($sel) { $sel.Select(); Start-Sleep -Milliseconds 600 }
} catch {}

$doc = $targetRoot.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $docCond)
if ($doc -and $doc.Current.Name -notlike '*Lịch làm việc cá nhân tuần*') {
  $linkCond = New-Object System.Windows.Automation.AndCondition(
    (New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Hyperlink)),
    (New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::NameProperty, 'Lịch làm việc cá nhân tuần'))
  )
  $lnk = $doc.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $linkCond)
  if ($lnk) {
    $lnk.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    Start-Sleep -Seconds 2
    $doc = $targetRoot.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $docCond)
  }
}

function Read-GeminiJsonBlock($docEl) {
  $nodes = $docEl.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
  $texts = New-Object 'System.Collections.Generic.List[string]'
  for ($i = 0; $i -lt $nodes.Count; $i++) {
    $n = $nodes[$i].Current.Name
    if (-not [string]::IsNullOrWhiteSpace($n)) { $texts.Add($n) }
  }
  $joined = $texts -join "`n"
  # Look for the latest SEP_STAFF_SCHEDULE_JSON marker in chat text (3 closing braces: inner day, days, root)
  $matches = [regex]::Matches($joined, '(?s)\{\s*"sep_staff_schedule"\s*:\s*true\s*,\s*"days"\s*:\s*\{(?:[^{}]|\{[^{}]*\})*\}\s*\}')
  if ($matches.Count -gt 0) {
    for ($mi = $matches.Count - 1; $mi -ge 0; $mi--) {
      $rawJson = $matches[$mi].Value
      if ($rawJson -notlike '*dd/MM/yyyy*') {
        try { return ($rawJson | ConvertFrom-Json) } catch {}
      }
    }
  }
  return $null
}

$parsed = if (-not $ForceAskGemini) { Read-GeminiJsonBlock $doc } else { $null }

if (-not $parsed) {
  # Ask Gemini in 'Lịch làm việc cá nhân tuần' to extract the 4 staff schedules from the latest uploaded schedule image!
  $editCond = New-Object System.Windows.Automation.AndCondition(
    (New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Edit)),
    (New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::NameProperty, 'Nhập câu lệnh cho Gemini'))
  )
  $promptBox = $doc.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $editCond)
  if (-not $promptBox) { throw "Không tìm thấy ô nhập câu hỏi trong chat Lịch làm việc cá nhân tuần." }

  $hwnd = $targetProc.MainWindowHandle
  if ([GeminiUiaInput]::IsIconic($hwnd)) { [void][GeminiUiaInput]::ShowWindow($hwnd, 9); Start-Sleep -Milliseconds 300 }
  [void][GeminiUiaInput]::SetForegroundWindow($hwnd)
  Start-Sleep -Milliseconds 250

  $rc = $promptBox.Current.BoundingRectangle
  [GeminiUiaInput]::ClickAt([int]($rc.Left + 40), [int]($rc.Top + $rc.Height / 2))
  Start-Sleep -Milliseconds 200

  $prompt = 'Từ ảnh lịch làm việc tuần mới nhất đã gửi ở trên, hãy đọc ca làm từng ngày của 4 nhân sự: Ngô Việc Liên / Việt Liên (S11879), Trình Thị Mỹ Duyên / Mỹ Duyên (S05518), Lê Văn Tuấn / Tuấn (S10364), Quách Lê Anh Thi / Anh Thi / Thi (S01552). Chỉ trả lời DUY NHẤT 1 khối JSON thuần trên 1 dòng (không giải thích thêm) theo mẫu: {"sep_staff_schedule":true,"days":{"dd/MM/yyyy":{"S11879":"8-15 hoặc 15-22 hoặc FULL hoặc OFF","S05518":"...","S10364":"...","S01552":"..."}}}'
  [GeminiUiaInput]::SendText($prompt)
  Start-Sleep -Milliseconds 300
  [System.Windows.Forms.SendKeys]::SendWait('{ENTER}')

  # Poll up to 28s for Gemini to output the JSON block
  for ($w = 0; $w -lt 14; $w++) {
    Start-Sleep -Seconds 2
    $doc = $targetRoot.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $docCond)
    if ($doc) {
      $allNodes = $doc.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
      $buf = New-Object System.Text.StringBuilder
      for ($i = [Math]::Max(0, $allNodes.Count - 160); $i -lt $allNodes.Count; $i++) {
        $nm = $allNodes[$i].Current.Name
        if ($nm -and $nm -notlike '*Chỉ trả lời DUY NHẤT*') { [void]$buf.AppendLine($nm) }
      }
      $chunk = $buf.ToString()
      $m = [regex]::Match($chunk, '(?s)\{\s*"sep_staff_schedule"\s*:\s*true\s*,\s*"days"\s*:\s*\{(?:[^{}]|\{[^{}]*\})*\}\s*\}')
      if ($m.Success -and $m.Value -notlike '*dd/MM/yyyy*') {
        try {
          $parsed = $m.Value | ConvertFrom-Json
          if ($parsed -and $parsed.days) { break }
        } catch {}
      }
    }
  }
}

if (-not $parsed -or -not $parsed.days) {
  # Dump tail text for debugging if format differed
  $doc = $targetRoot.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $docCond)
  $allNodes = $doc.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
  $tail = @()
  for ($i = [Math]::Max(0, $allNodes.Count - 80); $i -lt $allNodes.Count; $i++) {
    if ($allNodes[$i].Current.Name) { $tail += ($allNodes[$i].Current.Name -replace '\s+',' ').Trim() }
  }
  throw ("Chưa đọc được JSON lịch ca từ Gemini. Nội dung cuối: " + (($tail | Select-Object -Unique | Select-Object -Last 12) -join ' | '))
}

$outObj = [ordered]@{
  updatedAt = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
  source    = 'Gemini - Lịch làm việc cá nhân tuần'
  days      = $parsed.days
}
$jsonStr = $outObj | ConvertTo-Json -Depth 6
[System.IO.File]::WriteAllText($OutScheduleJson, $jsonStr, [System.Text.UTF8Encoding]::new($false))
Write-Output "SCHEDULE_SYNC_OK | out=$OutScheduleJson"
