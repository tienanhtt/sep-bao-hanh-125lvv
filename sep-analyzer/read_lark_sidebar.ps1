param(
  [string]$OutPath = 'C:\Users\ASUS\.gemini\antigravity\scratch\sep-analyzer\lark_desktop_sidebar.txt'
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes

Add-Type -TypeDefinition @"
using System; using System.Text; using System.Collections.Generic; using System.Runtime.InteropServices;
public class LarkSbHelper {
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

$hwnds = [LarkSbHelper]::GetRenderHwnds($lark.MainWindowHandle)
if ($hwnds.Count -eq 0) { Write-Output 'LARK_NO_WEBVIEW'; exit 3 }

$sbRoot = [System.Windows.Automation.AutomationElement]::FromHandle($hwnds[0])
$all = $sbRoot.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
$lines = New-Object 'System.Collections.Generic.List[string]'
for ($i = 0; $i -lt $all.Count; $i++) {
  $n = $all[$i].Current.Name
  if (-not [string]::IsNullOrWhiteSpace($n)) {
    $t = $n.Trim()
    if ($t.Length -ge 2) { $lines.Add($t) }
  }
}
$uniq = $lines | Select-Object -Unique
[System.IO.File]::WriteAllLines($OutPath, $uniq, [System.Text.UTF8Encoding]::new($false))
Write-Output ("LARK_SIDEBAR_OK | items={0} | out={1}" -f $uniq.Count, $OutPath)
