param(
  [string]$GroupName = 'PBH_125LVV_HCM',
  [string]$CachePath = 'C:\Users\ASUS\.gemini\antigravity\scratch\sep-analyzer\lark_pbh_cache.json',
  [int]$RetentionDays = 30,
  [switch]$SilentOnly
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes
Add-Type -AssemblyName System.Windows.Forms

Add-Type -TypeDefinition @"
using System;
using System.Text;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Threading;
public class LarkWinHelper {
  public delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr p, EnumProc cb, IntPtr l);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassName(IntPtr h, StringBuilder sb, int n);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int nCmdShow);
  [DllImport("user32.dll")] public static extern void SwitchToThisWindow(IntPtr h, bool fAltTab);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
  public static List<IntPtr> GetVisibleRenderHwnds(IntPtr main) {
    var res = new List<IntPtr>();
    EnumChildWindows(main, (h, l) => {
      if (!IsWindowVisible(h)) return true;
      var c = new StringBuilder(128); GetClassName(h, c, 128);
      if (c.ToString() == "Chrome_RenderWidgetHostHWND") res.Add(h);
      return true;
    }, IntPtr.Zero);
    return res;
  }
  public static void ClickAt(int x, int y) {
    SetCursorPos(x, y);
    Thread.Sleep(40);
    mouse_event(0x0002, 0, 0, 0, UIntPtr.Zero);
    Thread.Sleep(30);
    mouse_event(0x0004, 0, 0, 0, UIntPtr.Zero);
  }
}
"@

[LarkWinHelper]::SetProcessDPIAware() | Out-Null
$lark = Get-Process | Where-Object { $_.ProcessName -match '^Lark$|^Feishu$' -and $_.MainWindowHandle -ne 0 } | Select-Object -First 1
if (-not $lark) {
  Write-Output 'LARK_NOT_RUNNING'
  exit 2
}

$mainHwnd = $lark.MainWindowHandle
if ([LarkWinHelper]::IsIconic($mainHwnd)) {
  [LarkWinHelper]::ShowWindow($mainHwnd, 9) | Out-Null
  Start-Sleep -Milliseconds 300
}

$renderHwnds = [LarkWinHelper]::GetVisibleRenderHwnds($mainHwnd)
if ($renderHwnds.Count -eq 0) {
  Write-Output 'LARK_NO_WEBVIEW'
  exit 3
}

# Step 1: Check silently in background if $GroupName is ALREADY open in the active chat pane (zero focus steal!)
$sidebarHwnd = $renderHwnds[0]
$alreadyOpen = $false
if ($renderHwnds.Count -ge 2) {
  $preRoot = [System.Windows.Automation.AutomationElement]::FromHandle($renderHwnds[-1])
  $preAll = $preRoot.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
  $lim = [Math]::Min($preAll.Count, 25)
  for ($i = 0; $i -lt $lim; $i++) {
    $pnm = $preAll[$i].Current.Name
    if ($pnm -and $pnm.Trim() -eq $GroupName) { $alreadyOpen = $true; break }
  }
}

# Only invoke Quick Search if $GroupName is NOT already the active chat AND not in -SilentOnly mode
if (-not $alreadyOpen -and -not $SilentOnly) {
  [LarkWinHelper]::SwitchToThisWindow($mainHwnd, $true)
  [LarkWinHelper]::SetForegroundWindow($mainHwnd) | Out-Null
  Start-Sleep -Milliseconds 250
  $mainRoot = [System.Windows.Automation.AutomationElement]::FromHandle($mainHwnd)
  $searchCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::NameProperty, 'Search (Ctrl＋K)')
  $searchBtn = $mainRoot.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $searchCond)
  if ($searchBtn) {
    try { $searchBtn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() } catch {}
  } else {
    [System.Windows.Forms.SendKeys]::SendWait('^k')
  }
  Start-Sleep -Milliseconds 500
  # Use Clipboard + Ctrl+V so Vietnamese characters (Nhập cũ - Đổi lỗi) never get mangled by SendKeys
  for ($r = 0; $r -lt 5; $r++) {
    try { [System.Windows.Forms.Clipboard]::SetDataObject($GroupName, $true, 5, 80); break } catch { Start-Sleep -Milliseconds 100 }
  }
  Start-Sleep -Milliseconds 80
  [System.Windows.Forms.SendKeys]::SendWait('^a^v')
  Start-Sleep -Milliseconds 1100
  [System.Windows.Forms.SendKeys]::SendWait('{ENTER}')
  Start-Sleep -Milliseconds 1500
}

# Step 2: Read the active chat pane ($renderHwnds[-1]) — including 2 PageUp scrolls to capture recent history
$renderHwnds = [LarkWinHelper]::GetVisibleRenderHwnds($mainHwnd)
$chatHwnd = $renderHwnds[-1]
$chatTexts = New-Object 'System.Collections.Generic.List[string]'
$seenLines = New-Object 'System.Collections.Generic.HashSet[string]'
if ($chatHwnd -and $chatHwnd -ne $sidebarHwnd) {
  $hasGroupHeader = $false
  $readPaneOnce = {
    $rRoot = [System.Windows.Automation.AutomationElement]::FromHandle($chatHwnd)
    $rAll = $rRoot.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
    $localBuf = New-Object 'System.Collections.Generic.List[string]'
    $hdrOk = $false
    for ($idx = 0; $idx -lt $rAll.Count; $idx++) {
      $nm = $rAll[$idx].Current.Name
      if ([string]::IsNullOrWhiteSpace($nm)) { continue }
      $t = $nm.Trim()
      if ($idx -lt 25 -and $t -eq $GroupName) { $hdrOk = $true }
      $localBuf.Add($t)
    }
    return [pscustomobject]@{ HeaderOk = $hdrOk; Lines = $localBuf }
  }

  $pass0 = & $readPaneOnce
  if ($pass0.HeaderOk) {
    $hasGroupHeader = $true
    foreach ($ln in $pass0.Lines) { if ($seenLines.Add($ln)) { $chatTexts.Add($ln) } }
    if (-not $SilentOnly) {
      $cr = New-Object LarkWinHelper+RECT
      if ([LarkWinHelper]::GetWindowRect($chatHwnd, [ref]$cr)) {
        [LarkWinHelper]::ClickAt([int]($cr.Left + ($cr.Right - $cr.Left) / 2), [int]($cr.Top + ($cr.Bottom - $cr.Top) / 2))
        Start-Sleep -Milliseconds 200
        for ($pg = 0; $pg -lt 2; $pg++) {
          [System.Windows.Forms.SendKeys]::SendWait('{PGUP}')
          Start-Sleep -Milliseconds 600
          $passUp = & $readPaneOnce
          foreach ($ln in $passUp.Lines) { if ($seenLines.Add($ln)) { $chatTexts.Add($ln) } }
        }
        [System.Windows.Forms.SendKeys]::SendWait('{END}')
      }
    }
  }
}

if ($chatTexts.Count -eq 0) {
  Write-Output 'LARK_CHAT_EMPTY_OR_GROUP_NOT_OPEN'
  exit 4
}

# Step 3: Parse SO updates from extracted chat text lines
$soRegex = [regex]'SO\.125LVV\.\d{2}\.\d{2}\.\d{6}'
$retDateRegex = [regex]'CHUYỂN VỀ SHOP NGÀY\s*(\d{2}/\d{2}/\d{4})'
$snRegex = [regex]'(?:SN|S/N|Serial)\s*[:\-]?\s*([A-Z0-9]{6,20})'

$nowIso = (Get-Date).ToString('yyyy-MM-ddTHH:mm:ss+07:00')
$nowShort = (Get-Date).ToString('yyyy-MM-dd HH:mm')
$parsedMap = @{}
$currentReturnDate = $null
$returnWindow = 0

for ($i = 0; $i -lt $chatTexts.Count; $i++) {
  $line = $chatTexts[$i]
  $rm = $retDateRegex.Match($line)
  if ($rm.Success) {
    $parts = $rm.Groups[1].Value.Split('/')
    $currentReturnDate = "$($parts[2])-$($parts[1])-$($parts[0])"
    $returnWindow = 25
    continue
  }
  if ($returnWindow -gt 0) { $returnWindow-- } else { $currentReturnDate = $null }

  $matches = $soRegex.Matches($line)
  if ($matches.Count -eq 0) { continue }

  # Gather short context window around this line (next 4 lines)
  $ctxLines = @($line)
  for ($j = 1; $j -le 4 -and ($i + $j) -lt $chatTexts.Count; $j++) {
    $nxt = $chatTexts[$i + $j]
    if ($soRegex.IsMatch($nxt) -and -not $currentReturnDate) { break }
    if ($nxt.Length -le 220) { $ctxLines += $nxt }
  }
  $ctx = ($ctxLines -join ' | ')
  $sn = ''
  $snm = $snRegex.Match($ctx)
  if ($snm.Success) { $sn = $snm.Groups[1].Value }

  foreach ($m in $matches) {
    $so = $m.Value
    $sec = if ($currentReturnDate) { 2 } else { 1 }
    $note = if ($currentReturnDate) {
      "PBH chuyển về shop ngày $($currentReturnDate.Split('-')[2])/$($currentReturnDate.Split('-')[1])/$($currentReturnDate.Split('-')[0])"
    } else {
      $clean = ($ctx -replace '\s+', ' ').Trim()
      if ($clean.Length -gt 180) { $clean.Substring(0, 180) } else { $clean }
    }
    $item = [ordered]@{
      section = $sec
      so      = $so
      sn      = $sn
      time    = $nowShort
      note    = $note
    }
    if ($currentReturnDate) { $item['return_date'] = $currentReturnDate }
    $parsedMap[$so] = $item
  }
}

# Step 4: Merge into lark_pbh_cache.json with 30-day retention
$cache = $null
if (Test-Path -LiteralPath $CachePath) {
  $cache = Get-Content -LiteralPath $CachePath -Raw -Encoding UTF8 | ConvertFrom-Json
}
$existingBySo = [ordered]@{}
if ($cache -and $cache.items) {
  $cutoff = (Get-Date).AddDays(-$RetentionDays)
  foreach ($it in $cache.items) {
    $keep = $true
    if ($it.time) {
      try {
        $dt = [datetime]::Parse($it.time)
        if ($dt -lt $cutoff) { $keep = $false }
      } catch {}
    }
    if ($keep -and $it.so) {
      $existingBySo[$it.so] = $it
    }
  }
}

$added = 0; $updated = 0
foreach ($so in $parsedMap.Keys) {
  $newIt = $parsedMap[$so]
  if ($existingBySo.Contains($so)) {
    $old = $existingBySo[$so]
    # Preserve return_date and sn if already known and new one is empty
    if (-not $newIt.Contains('return_date') -and $old.PSObject.Properties['return_date'] -and $old.return_date) {
      $newIt['return_date'] = $old.return_date
      $newIt['section'] = 2
    }
    if ([string]::IsNullOrWhiteSpace($newIt['sn']) -and $old.PSObject.Properties['sn'] -and $old.sn) {
      $newIt['sn'] = $old.sn
    }
    $existingBySo[$so] = [pscustomobject]$newIt
    $updated++
  } else {
    $existingBySo[$so] = [pscustomobject]$newIt
    $added++
  }
}

$lastMarker = if ($parsedMap.Count -gt 0) {
  $lastSo = ($parsedMap.Keys | Select-Object -Last 1)
  "$lastSo (Lark Desktop $nowShort)"
} elseif ($cache -and $cache.last_message_marker) {
  $cache.last_message_marker
} else {
  "Lark Desktop $nowShort"
}

$outObj = [ordered]@{
  retention_days      = $RetentionDays
  last_checked_at     = $nowIso
  last_message_marker = $lastMarker
  items               = @($existingBySo.Values)
}

$json = $outObj | ConvertTo-Json -Depth 6
[System.IO.File]::WriteAllText($CachePath, $json, [System.Text.UTF8Encoding]::new($false))
Write-Output ("LARK_DESKTOP_OK | parsed={0} | added={1} | updated={2} | total_cache={3}" -f $parsedMap.Count, $added, $updated, $existingBySo.Count)
