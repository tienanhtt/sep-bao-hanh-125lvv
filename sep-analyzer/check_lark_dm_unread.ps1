param(
  [string]$OutPath = 'C:\Users\ASUS\.gemini\antigravity\scratch\sep-analyzer\lark_dm_unread_check.txt'
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes

Add-Type -TypeDefinition @"
using System; using System.Text; using System.Collections.Generic; using System.Runtime.InteropServices;
public class LarkDmGate {
  public delegate bool EP(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr p, EP cb, IntPtr l);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassName(IntPtr h, StringBuilder sb, int n);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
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
}
"@

$lark = Get-Process | Where-Object { $_.ProcessName -match '^Lark$|^Feishu$' -and $_.MainWindowHandle -ne 0 } | Select-Object -First 1
if (-not $lark) { Write-Output 'LARK_NOT_RUNNING'; exit 2 }

$hwnds = [LarkDmGate]::GetRenderHwnds($lark.MainWindowHandle)
if ($hwnds.Count -eq 0) { Write-Output 'LARK_NO_WEBVIEW'; exit 3 }

# Read left sidebar silently in background (zero focus steal)
$sbRoot = [System.Windows.Automation.AutomationElement]::FromHandle($hwnds[0])
$all = $sbRoot.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)

$unreadHits = New-Object 'System.Collections.Generic.List[string]'
for ($i = 0; $i -lt $all.Count; $i++) {
  $n = $all[$i].Current.Name
  if ([string]::IsNullOrWhiteSpace($n)) { continue }
  $t = $n.Trim()
  # Look for unread badge numbers (1-99) next to personal DM names (skip known group/bot keywords)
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
[System.IO.File]::WriteAllLines($OutPath, $uniq, [System.Text.UTF8Encoding]::new($false))
if ($uniq.Count -eq 0) {
  Write-Output 'NO_UNREAD_DMS'
} else {
  Write-Output ("POSSIBLE_UNREAD_DMS | count={0} | out={1}" -f $uniq.Count, $OutPath)
}
