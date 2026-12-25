$ErrorActionPreference = 'Stop'
$scriptDir = $PSScriptRoot
$logPath = Join-Path $scriptDir 'auto_sync.log'
$analyzeScript = Join-Path $scriptDir 'analyze_sep.ps1'
$refreshScript = Join-Path $scriptDir 'sep_refresh_warranty.ps1'

function Write-SyncLog([string]$msg) {
  $line = "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] $msg"
  Add-Content -Path $logPath -Value $line -Encoding utf8
  # Trim log to last 60 lines
  try {
    $lines = Get-Content -Path $logPath -Encoding utf8
    if ($lines.Count -gt 60) {
      $lines | Select-Object -Last 60 | Set-Content -Path $logPath -Encoding utf8
    }
  } catch {}
}

try {
  $sepProc = Get-Process -Name 'SEP.Shell' -ErrorAction SilentlyContinue | Select-Object -First 1
  $needRefresh = $false

  if (-not $sepProc) {
    $needRefresh = $true
  } else {
    try {
      $out = & $analyzeScript -ShiftLabel 'AUTO' 2>&1 | Out-String
      if ($out -match 'FIRESTORE_SYNC_OK') {
        Write-SyncLog ($out.Trim() -replace "[\r\n]+", ' | ')
        exit 0
      } else {
        $needRefresh = $true
      }
    } catch {
      $needRefresh = $true
    }
  }

  if ($needRefresh) {
    Write-SyncLog "Triggering SEP refresh / auto-login..."
    & $refreshScript -MonthsBack 12 -ClearSoAndImei 2>&1 | Out-Null
    Start-Sleep -Seconds 3
    $out2 = & $analyzeScript -ShiftLabel 'AUTO' 2>&1 | Out-String
    Write-SyncLog ($out2.Trim() -replace "[\r\n]+", ' | ')
  }
} catch {
  Write-SyncLog "ERROR: $($_.Exception.Message)"
}
