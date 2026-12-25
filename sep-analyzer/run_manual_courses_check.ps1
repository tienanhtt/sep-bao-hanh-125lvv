$ErrorActionPreference = 'Stop'
$scriptDir = $PSScriptRoot
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$tgScript  = 'C:\Users\ASUS\.gemini\antigravity\scratch\telegram-notifier\send_telegram.ps1'

$desktop2Script  = Join-Path $scriptDir 'run_chrome_checks_desktop2.ps1'
$coursesReport   = Join-Path $scriptDir 'chrome_courses_report.txt'
$haraworksReport = Join-Path $scriptDir 'chrome_haraworks_report.txt'

# Run unified Desktop-2 off-screen Chrome check (Courses + HaraWorks 2-step confirm, skip Lark)
$runOut = & powershell -NoProfile -ExecutionPolicy Bypass -File $desktop2Script 2>&1 | Out-String

$sb = New-Object System.Text.StringBuilder
$nowStr = (Get-Date).ToString('dd/MM/yyyy HH:mm')
[void]$sb.AppendLine("🎓 KIỂM TRA KHÓA HỌC & HARAWORKS THỦ CÔNG ($nowStr)")
[void]$sb.AppendLine("")

if (Test-Path $coursesReport) {
  $txt = (Get-Content $coursesReport -Raw -Encoding utf8).Trim()
  if ($txt.Length -gt 1600) { $txt = $txt.Substring(0, 1600) + '...' }
  [void]$sb.AppendLine("📚 1. KHÓA HỌC CỦA TÔI:")
  [void]$sb.AppendLine($txt)
  [void]$sb.AppendLine("")
}

if (Test-Path $haraworksReport) {
  $txt = (Get-Content $haraworksReport -Raw -Encoding utf8).Trim()
  if ($txt.Length -gt 1600) { $txt = $txt.Substring(0, 1600) + '...' }
  [void]$sb.AppendLine("📌 2. CHƯƠNG TRÌNH HARAWORKS:")
  [void]$sb.AppendLine($txt)
}

$summaryPath = Join-Path $scriptDir 'manual_courses_summary.txt'
[System.IO.File]::WriteAllText($summaryPath, $sb.ToString().Trim(), $utf8NoBom)

if (Test-Path $tgScript) {
  & $tgScript -FilePath $summaryPath | Out-Null
}

Write-Output "COURSES_CHECK_OK | sent=1 | time=$nowStr | $($runOut.Trim() -replace '[\r\n]+', ' | ')"
