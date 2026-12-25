param(
  [string]$ReplySender = '',
  [string]$ReplyText = 'Hiện tại mình đang bận / ngoài ca làm việc, bạn vui lòng liên hệ quản lý hoặc kỹ thuật khác đang trong ca hỗ trợ nhé!',
  [string]$StatePath = 'C:\Users\ASUS\.gemini\antigravity\scratch\sep-analyzer\lark_dm_state.json',
  [string]$OutDetailPath = 'C:\Users\ASUS\.gemini\antigravity\scratch\sep-analyzer\lark_dm_unread_detail.txt'
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes
Add-Type -AssemblyName System.Windows.Forms

Add-Type -TypeDefinition @"
using System; using System.Text; using System.Collections.Generic; using System.Runtime.InteropServices; using System.Threading;
public class LarkDmDesk {
  public delegate bool EP(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr p, EP cb, IntPtr l);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassName(IntPtr h, StringBuilder sb, int n);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int nCmdShow);
  [DllImport("user32.dll")] public static extern void SwitchToThisWindow(IntPtr h, bool fAltTab);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
  public static List<IntPtr> GetRenderHwnds(IntPtr m) {
    var r = new List<IntPtr>();
    EnumChildWindows(m, (h, l) => {
      if (!IsWindowVisible(h)) return true;
      var c = new StringBuilder(128); GetClassName(h, c, 128);
      if (c.ToString() == "Chrome_RenderWidgetHostHWND") r.Add(h);
      return true;
    }, IntPtr.Zero);
    return r;
  }
  public static void ClickAt(int x, int y) {
    SetCursorPos(x, y); Thread.Sleep(40);
    mouse_event(0x0002, 0, 0, 0, UIntPtr.Zero); Thread.Sleep(30);
    mouse_event(0x0004, 0, 0, 0, UIntPtr.Zero);
  }
}
"@

[LarkDmDesk]::SetProcessDPIAware() | Out-Null
$lark = Get-Process | Where-Object { $_.ProcessName -match '^Lark$|^Feishu$' -and $_.MainWindowHandle -ne 0 } | Select-Object -First 1
if (-not $lark) { Write-Output 'LARK_NOT_RUNNING'; exit 2 }
$mainHwnd = $lark.MainWindowHandle

$hwnds = [LarkDmDesk]::GetRenderHwnds($mainHwnd)
if ($hwnds.Count -eq 0) { Write-Output 'LARK_NO_WEBVIEW'; exit 3 }

# Mode 1: Reply to a specific sender directly inside Lark Desktop
if (-not [string]::IsNullOrWhiteSpace($ReplySender)) {
  if ([LarkDmDesk]::IsIconic($mainHwnd)) { [LarkDmDesk]::ShowWindow($mainHwnd, 9) | Out-Null; Start-Sleep -Milliseconds 250 }
  $mainRoot = [System.Windows.Automation.AutomationElement]::FromHandle($mainHwnd)
  $searchCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::NameProperty, 'Search (Ctrl＋K)')
  $searchBtn = $mainRoot.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $searchCond)
  if ($searchBtn) {
    try { $searchBtn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() } catch {}
    Start-Sleep -Milliseconds 400
    [System.Windows.Forms.Clipboard]::SetText($ReplySender)
    [System.Windows.Forms.SendKeys]::SendWait('^v')
    Start-Sleep -Milliseconds 800
    [System.Windows.Forms.SendKeys]::SendWait('{ENTER}')
    Start-Sleep -Milliseconds 1000
    # Focus message input and paste Vietnamese reply safely
    [System.Windows.Forms.Clipboard]::SetText($ReplyText)
    [System.Windows.Forms.SendKeys]::SendWait('^v')
    Start-Sleep -Milliseconds 250
    [System.Windows.Forms.SendKeys]::SendWait('{ENTER}')
    Start-Sleep -Milliseconds 400
    Write-Output ("LARK_DESKTOP_REPLIED | sender={0}" -f $ReplySender)
    exit 0
  } else {
    Write-Output 'LARK_SEARCH_BTN_NOT_FOUND'
    exit 4
  }
}

# Mode 2: Background read-only scan for unread personal DMs in Lark Desktop sidebar
$sbRoot = [System.Windows.Automation.AutomationElement]::FromHandle($hwnds[0])
$all = $sbRoot.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)

$unreadHits = New-Object 'System.Collections.Generic.List[string]'
for ($i = 0; $i -lt $all.Count; $i++) {
  $n = $all[$i].Current.Name
  if ([string]::IsNullOrWhiteSpace($n)) { continue }
  $t = $n.Trim()
  if ($t -match '^\d{1,2}$' -or $t -match 'unread|chưa đọc') {
    $ctx = @()
    for ($j = [Math]::Max(0, $i - 3); $j -le [Math]::Min($all.Count - 1, $i + 2); $j++) {
      $cn = $all[$j].Current.Name
      if ($cn -and $cn.Trim().Length -ge 2) { $ctx += $cn.Trim() }
    }
    $joined = ($ctx | Select-Object -Unique) -join ' | '
    if ($joined -notmatch 'PBH_125LVV|125LVV _|ORDER_|KHO TỔNG|NỘI BỘ|HỖ TRỢ THÔNG TIN|\[CPS\]|\[IT-|BOT|Assistant|Announcement') {
      $unreadHits.Add($joined)
    }
  }
}

$uniq = @($unreadHits | Select-Object -Unique)
[System.IO.File]::WriteAllLines($OutDetailPath, $uniq, [System.Text.UTF8Encoding]::new($false))
if ($uniq.Count -eq 0) {
  Write-Output 'NO_UNREAD_DMS'
} else {
  Write-Output ("UNREAD_DMS_FOUND | count={0} | out={1}" -f $uniq.Count, $OutDetailPath)
}
