param(
  [string]$ShiftLabel = 'KIỂM TRA THỦ CÔNG'
)

$ErrorActionPreference = 'Stop'
$scriptDir = $PSScriptRoot
$tgScript = 'C:\Users\ASUS\.gemini\antigravity\scratch\telegram-notifier\send_telegram.ps1'
$readLark = Join-Path $scriptDir 'read_lark_pbh.ps1'
$refreshSep = Join-Path $scriptDir 'sep_refresh_warranty.ps1'
$analyzeSep = Join-Path $scriptDir 'analyze_sep.ps1'
$syncAppSep = Join-Path $scriptDir 'sync_app_sep.ps1'
$pbhCache = Join-Path $scriptDir 'lark_pbh_cache.json'
$doiLoiCache = Join-Path $scriptDir 'lark_doi_loi_cache.json'

# 1. Read both Lark Desktop groups directly (ZERO browser, ZERO AI tokens)
$larkRunning = $null -ne (Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match '^Lark$|^Feishu$' -and $_.MainWindowHandle -ne 0 } | Select-Object -First 1)
if ($larkRunning -and (Test-Path $readLark)) {
  try { & $readLark -GroupName 'PBH_125LVV_HCM' -CachePath $pbhCache | Out-Null } catch {}
  try { & $readLark -GroupName '125LVV _ NHẬP CŨ - ĐỔI LỖI' -CachePath $doiLoiCache | Out-Null } catch {}
}

# 2. Refresh SEP Warranty tab (auto-open/login if closed, clear filter panel, 12 months)
& $refreshSep -MonthsBack 12 -ClearSoAndImei | Out-Null

# 3. Generate the 3 Telegram shift digest files via analyze_sep.ps1
$outDir = Join-Path $scriptDir 'manual_work_out'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
$analyzeOut = & $analyzeSep -LarkJsonPath $pbhCache -OutDir $outDir -ShiftLabel $ShiftLabel -UpdateState 2>&1 | Out-String

# 4. Sync latest snapshot to Firestore for App PC & Android
$syncOut = & $syncAppSep -ShiftLabel $ShiftLabel 2>&1 | Out-String

# 5. Send 3 messages to Telegram
$m1 = Join-Path $outDir 'msg1_chuyen_ve.txt'
$m2 = Join-Path $outDir 'msg2_shop_to_pbh.txt'
$m3 = Join-Path $outDir 'msg3_han_bao_hanh.txt'
$files = @($m1, $m2, $m3) | Where-Object { Test-Path $_ }
if ($files.Count -gt 0 -and (Test-Path $tgScript)) {
  & $tgScript -FilePaths $files | Out-Null
}

Write-Output "WORK_CHECK_OK | sent=$($files.Count) | $($syncOut.Trim() -replace '[\r\n]+', ' | ')"
