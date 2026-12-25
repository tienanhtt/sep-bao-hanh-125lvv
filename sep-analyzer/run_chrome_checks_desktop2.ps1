param(
  [string]$CoursesUrl = 'https://dieuphuc.sg.larksuite.com/app/SyJ1blMYoaTeeMs6Va2lTt5Zgzc?pageId=pgeqKolSeTNfy8wg',
  [string]$HaraWorksUrl = 'https://tasks.haraworks.vn/deploy/doing',
  [string]$ScriptDir = 'C:\Users\ASUS\.gemini\antigravity\scratch\sep-analyzer',
  [string]$BotProfileDir = 'C:\Users\ASUS\AppData\Local\SepBotChromeProfile',
  [switch]$LoginMode
)

$ErrorActionPreference = 'Stop'

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public class BotChromeWin {
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter, int X, int Y, int cx, int cy, uint uFlags);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr hWnd, uint Msg, IntPtr wParam, IntPtr lParam);
  public static readonly IntPtr HWND_BOTTOM = new IntPtr(1);
  public const uint SWP_NOACTIVATE = 0x0010;
  public const uint WM_CLOSE = 0x0010;
}
"@

New-Item -ItemType Directory -Force -Path $BotProfileDir | Out-Null

$chromeExe = 'C:\Program Files\Google\Chrome\Application\chrome.exe'
if (-not (Test-Path $chromeExe)) { $chromeExe = 'chrome.exe' }

# LoginMode: open the isolated bot profile visibly on screen so user can sign in once to Lark & HaraWorks
if ($LoginMode) {
  $argsLogin = @(
    "--user-data-dir=$BotProfileDir",
    '--no-first-run',
    '--no-default-browser-check',
    '--window-position=120,60',
    '--window-size=1280,860',
    $CoursesUrl,
    $HaraWorksUrl
  )
  Start-Process $chromeExe -ArgumentList $argsLogin
  Write-Output "BOT_CHROME_LOGIN_OPENED | profile=$BotProfileDir"
  exit 0
}

function Get-BotChromeProcess {
  $botPids = @(Get-CimInstance Win32_Process -Filter "name='chrome.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like "*SepBotChromeProfile*" -and $_.CommandLine -notmatch '--type=' } |
    Select-Object -ExpandProperty ProcessId)
  foreach ($pidItem in $botPids) {
    $p = Get-Process -Id $pidItem -ErrorAction SilentlyContinue
    if ($p -and $p.MainWindowHandle -ne 0) { return $p }
  }
  return $null
}

$prevFg = [BotChromeWin]::GetForegroundWindow()

# Mark previous bot session as cleanly exited so Chrome NEVER shows "Restore pages?" bubble on screen
$prefPath = Join-Path $BotProfileDir 'Default\Preferences'
if (Test-Path $prefPath) {
  try {
    $rawPref = Get-Content $prefPath -Raw -Encoding utf8
    $fixedPref = $rawPref -replace '"exit_type"\s*:\s*"Crashed"', '"exit_type":"Normal"' -replace '"exited_cleanly"\s*:\s*false', '"exited_cleanly":true'
    if ($fixedPref -ne $rawPref) {
      [System.IO.File]::WriteAllText($prefPath, $fixedPref, [System.Text.UTF8Encoding]::new($false))
    }
  } catch {}
}

# Launch completely isolated Chrome process (separate profile, PID, window & Preferences)
$argsRun = @(
  "--user-data-dir=$BotProfileDir",
  '--force-renderer-accessibility',
  '--disable-features=CalculateNativeWinOcclusion',
  '--disable-session-crashed-bubble',
  '--hide-crash-restore-bubble',
  '--no-first-run',
  '--no-default-browser-check',
  '--window-position=-2400,100',
  '--window-size=1280,900',
  $CoursesUrl,
  $HaraWorksUrl
)
Start-Process $chromeExe -ArgumentList $argsRun

$botProc = $null
for ($w = 0; $w -lt 24; $w++) {
  Start-Sleep -Milliseconds 500
  $botProc = Get-BotChromeProcess
  if ($botProc) { break }
}

if (-not $botProc) {
  Write-Output 'BOT_CHROME_START_FAILED'
  exit 2
}

$botHwnd = $botProc.MainWindowHandle
[void][BotChromeWin]::SetWindowPos($botHwnd, [BotChromeWin]::HWND_BOTTOM, -2400, 100, 1280, 900, [BotChromeWin]::SWP_NOACTIVATE)
if ($prevFg -ne [IntPtr]::Zero -and $prevFg -ne $botHwnd) {
  [void][BotChromeWin]::SetForegroundWindow($prevFg)
}

# Wait for both tabs to load
Start-Sleep -Seconds 7

try {
  # Only inspect THIS isolated bot window handle — NEVER touches user's normal Chrome
  & powershell -ExecutionPolicy Bypass -File (Join-Path $ScriptDir 'check_courses_chrome.ps1') -TargetHwnd $botHwnd.ToInt64()
  & powershell -ExecutionPolicy Bypass -File (Join-Path $ScriptDir 'check_haraworks_chrome.ps1') -TargetHwnd $botHwnd.ToInt64()
} finally {
  # Close ONLY the isolated bot Chrome window (never affects user's Chrome)
  if ($botHwnd -ne [IntPtr]::Zero) {
    [void][BotChromeWin]::PostMessage($botHwnd, [BotChromeWin]::WM_CLOSE, [IntPtr]::Zero, [IntPtr]::Zero)
  }
}

Write-Output ("ISOLATED_BOT_CHROME_DONE | pid={0} | hwnd={1}" -f $botProc.Id, $botHwnd.ToInt64())
