param(
  [Parameter(Mandatory = $true)]
  [string]$OrdersJsonPath,
  [string]$ShiftLabel = 'ĐẦU CA',
  [string]$ConfigPath = '',
  [switch]$AllowEmpty
)

$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($ConfigPath)) {
  $ConfigPath = Join-Path $PSScriptRoot 'firebase_sync_config.json'
}

if (-not (Test-Path $ConfigPath)) {
  Write-Warning "Firebase sync config not found at $ConfigPath. Skipping Firestore push."
  exit 0
}

if (-not (Test-Path $OrdersJsonPath)) {
  throw "Orders JSON not found: $OrdersJsonPath"
}

$cfg = Get-Content $ConfigPath -Raw -Encoding utf8 | ConvertFrom-Json
if ([string]::IsNullOrWhiteSpace($cfg.projectId) -or [string]::IsNullOrWhiteSpace($cfg.webApiKey)) {
  Write-Warning "Firebase projectId or webApiKey is empty in $ConfigPath. Skipping Firestore push."
  exit 0
}

$shopDocId = if ($cfg.shopDocId) { $cfg.shopDocId } else { 'CPS-HCM-Q09-125LVV' }
$ordersJson = [System.IO.File]::ReadAllText($OrdersJsonPath, [System.Text.Encoding]::UTF8).Trim()
if ([string]::IsNullOrWhiteSpace($ordersJson)) { $ordersJson = '[]' }
$ordersArr = $ordersJson | ConvertFrom-Json
$totalCount = if ($null -eq $ordersArr) { 0 } elseif ($ordersArr -is [System.Array]) { $ordersArr.Count } else { 1 }

# Safety guard: never wipe valid Firestore data when SEP returns 0 rows (e.g. home IP or unloaded tab)
if ($totalCount -eq 0 -and -not $AllowEmpty) {
  Write-Output "FIRESTORE_SYNC_SKIPPED | count=0 (giu nguyen du lieu cu tren dien thoai de tranh ghi de rong)"
  exit 0
}

# Optional Firebase Auth (Email/Password) to obtain ID token for locked-down Firestore Rules
$headers = @{}
if (-not [string]::IsNullOrWhiteSpace($cfg.syncEmail) -and -not [string]::IsNullOrWhiteSpace($cfg.syncPassword)) {
  $authUrl = "https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=$($cfg.webApiKey)"
  $authBody = @{
    email = $cfg.syncEmail
    password = $cfg.syncPassword
    returnSecureToken = $true
  } | ConvertTo-Json -Compress
  $authResp = Invoke-RestMethod -Method Post -Uri $authUrl -ContentType 'application/json' -Body $authBody
  if ($authResp.idToken) {
    $headers['Authorization'] = "Bearer $($authResp.idToken)"
  }
}

$pcName = $env:COMPUTERNAME
$fullLabel = if ($ShiftLabel -match [regex]::Escape($pcName)) { $ShiftLabel } else { "$ShiftLabel ($pcName)" }
if ($fullLabel.Length -gt 60) { $fullLabel = $fullLabel.Substring(0, 60) }

$updatedAt = (Get-Date).ToString('yyyy-MM-dd HH:mm')
$docPayload = @{
  fields = @{
    updatedAt  = @{ stringValue = $updatedAt }
    shiftLabel = @{ stringValue = $fullLabel }
    totalCount = @{ integerValue = "$totalCount" }
    ordersJson = @{ stringValue = $ordersJson }
  }
} | ConvertTo-Json -Depth 6 -Compress

$docUrl = "https://firestore.googleapis.com/v1/projects/$($cfg.projectId)/databases/(default)/documents/shops/$shopDocId"
$bytes = [System.Text.Encoding]::UTF8.GetBytes($docPayload)
try {
  $resp = Invoke-RestMethod -Method Patch -Uri $docUrl -Headers $headers -ContentType 'application/json; charset=utf-8' -Body $bytes
} catch {
  $errBody = ''
  if ($_.Exception.Response) {
    $rd = New-Object System.IO.StreamReader($_.Exception.Response.GetResponseStream())
    $errBody = $rd.ReadToEnd()
  }
  throw "Firestore PATCH failed: $($_.Exception.Message) | $errBody"
}

Write-Output "FIRESTORE_SYNC_OK | doc=shops/$shopDocId | count=$totalCount | label=$fullLabel | updatedAt=$updatedAt"
