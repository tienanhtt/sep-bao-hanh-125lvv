$ErrorActionPreference = 'Continue'
$baseDir  = 'C:\Users\ASUS\.gemini\antigravity\scratch\sep-analyzer'
$teleDir  = 'C:\Users\ASUS\.gemini\antigravity\scratch\telegram-notifier'
$outDir   = Join-Path $baseDir 'latest_run'
$logPath  = Join-Path $outDir 'last_run.log'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

$ts = (Get-Date).ToString('dd/MM/yyyy HH:mm')
$log = New-Object 'System.Collections.Generic.List[string]'
$log.Add("=== CHAY KIEM TRA CONG VIEC (0 TOKEN) — $ts ===")

# 1. Doc ngam Lark Desktop (khong chiem man hinh, khong mo trinh duyet)
try {
  $pbhOut = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $baseDir 'read_lark_pbh.ps1') -SilentOnly 2>&1 | Out-String
  $log.Add("Lark PBH: $($pbhOut.Trim())")
} catch {
  $log.Add("Lark PBH: SKIP ($($_.Exception.Message))")
}

try {
  $sbOut = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $baseDir 'read_lark_sidebar.ps1') 2>&1 | Out-String
  $log.Add("Lark Sidebar: $($sbOut.Trim())")
} catch {
  $log.Add("Lark Sidebar: SKIP ($($_.Exception.Message))")
}

# 2. Kiem tra & doc ngam SEP Desktop (khong chiem man hinh)
$sepCheck = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $baseDir 'analyze_sep.ps1') -CheckOnly 2>&1 | Out-String
$log.Add("SEP Check: $($sepCheck.Trim())")

if ($LASTEXITCODE -ne 0) {
  $warnFile = Join-Path $outDir 'sep_not_open.txt'
  [System.IO.File]::WriteAllText($warnFile, "⚠️ [$ts] SEP Desktop chưa mở trên máy PC nên chưa thể đối chiếu bảo hành. Bạn mở SEP rồi bấm lại nút 'Kiem Tra Cong Viec' nhé!", [System.Text.UTF8Encoding]::new($false))
  & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $teleDir 'send_telegram.ps1') -FilePath $warnFile 2>&1 | Out-Null
  $log.Add("Telegram: Sent SEP reminder.")
} else {
  $sepOut = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $baseDir 'analyze_sep.ps1') `
    -LarkJsonPath (Join-Path $baseDir 'lark_pbh_cache.json') `
    -OutDir $outDir `
    -ShiftLabel "THỦ CÔNG ($ts)" `
    -UpdateState 2>&1 | Out-String
  $log.Add("SEP Analyze: $($sepOut.Trim())")

  $m1 = Join-Path $outDir 'msg1_chuyen_ve.txt'
  $m2 = Join-Path $outDir 'msg2_shop_to_pbh.txt'
  $m3 = Join-Path $outDir 'msg3_han_bao_hanh.txt'
  if ((Test-Path $m1) -and (Test-Path $m2) -and (Test-Path $m3)) {
    $teleOut = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $teleDir 'send_telegram.ps1') -FilePaths "$m1,$m2,$m3" 2>&1 | Out-String
    $log.Add("Telegram: $($teleOut.Trim())")
  }
}

[System.IO.File]::WriteAllLines($logPath, $log, [System.Text.UTF8Encoding]::new($false))
Write-Output ($log -join "`n")
