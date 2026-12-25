param(
  [string[]]$TabKeywords = @('Khóa học', 'Training', 'HaraWorks', 'deploy', 'Lark'),
  [string]$OutPath = 'C:\Users\ASUS\.gemini\antigravity\scratch\sep-analyzer\chrome_tabs_text.txt'
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes

$chromes = Get-Process -Name 'chrome' -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 }
if (-not $chromes) {
  Write-Output 'CHROME_NOT_RUNNING'
  exit 2
}

$tabCond = New-Object System.Windows.Automation.PropertyCondition(
  [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
  [System.Windows.Automation.ControlType]::TabItem
)
$docCond = New-Object System.Windows.Automation.PropertyCondition(
  [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
  [System.Windows.Automation.ControlType]::Document
)

$output = New-Object 'System.Collections.Generic.List[string]'
$matchedCount = 0

foreach ($c in $chromes) {
  $root = [System.Windows.Automation.AutomationElement]::FromHandle($c.MainWindowHandle)
  $tabs = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, $tabCond)
  foreach ($tab in $tabs) {
    $tName = $tab.Current.Name
    if ([string]::IsNullOrWhiteSpace($tName)) { continue }
    $hit = $false
    foreach ($kw in $TabKeywords) {
      if ($tName -like "*$kw*") { $hit = $true; break }
    }
    if (-not $hit) { continue }

    # Select tab silently via UIA SelectionItemPattern (does NOT steal foreground focus!)
    try {
      $sel = $tab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
      if ($sel) { $sel.Select(); Start-Sleep -Milliseconds 500 }
    } catch {}

    $doc = $root.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $docCond)
    if ($doc) {
      $matchedCount++
      $output.Add("=== TAB: $tName ===")
      $nodes = $doc.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
      $seen = New-Object 'System.Collections.Generic.HashSet[string]'
      $limit = [Math]::Min($nodes.Count, 800)
      for ($i = 0; $i -lt $limit; $i++) {
        $n = $nodes[$i].Current.Name
        if (-not [string]::IsNullOrWhiteSpace($n)) {
          $clean = ($n -replace '\s+', ' ').Trim()
          if ($clean.Length -ge 3 -and $seen.Add($clean)) {
            $output.Add($clean)
          }
        }
      }
      $output.Add("")
    }
  }
}

if ($matchedCount -eq 0) {
  Write-Output 'CHROME_NO_MATCHING_TABS'
  exit 3
}

[System.IO.File]::WriteAllLines($OutPath, $output, [System.Text.UTF8Encoding]::new($false))
Write-Output ("CHROME_BG_OK | tabs={0} | lines={1} | out={2}" -f $matchedCount, $output.Count, $OutPath)
