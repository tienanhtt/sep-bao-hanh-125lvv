param(
  [string]$DeployUrl = 'https://tasks.haraworks.vn/deploy/doing',
  [string]$OutPath = 'C:\Users\ASUS\.gemini\antigravity\scratch\sep-analyzer\chrome_haraworks_report.txt',
  [string]$CheckpointPath = 'C:\Users\ASUS\.gemini\antigravity\scratch\sep-analyzer\lark_daily_checkpoint.json',
  [long]$TargetHwnd = 0,
  [switch]$Reload
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes

function Get-ChromeWindows {
  $all = @(Get-Process -Name 'chrome' -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 })
  if ($TargetHwnd -ne 0) {
    return @($all | Where-Object { $_.MainWindowHandle.ToInt64() -eq $TargetHwnd })
  }
  return $all
}

function Find-HaraWorksTab($chromeProcs) {
  $tabCond = New-Object System.Windows.Automation.PropertyCondition(
    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
    [System.Windows.Automation.ControlType]::TabItem
  )
  foreach ($c in $chromeProcs) {
    $root = [System.Windows.Automation.AutomationElement]::FromHandle($c.MainWindowHandle)
    $tabs = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, $tabCond)
    $activeTab = $null
    $hwTab = $null
    foreach ($t in $tabs) {
      $nm = $t.Current.Name
      if ([string]::IsNullOrWhiteSpace($nm)) { continue }
      try {
        $sel = $t.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
        if ($sel -and $sel.Current.IsSelected) { $activeTab = $t }
      } catch {}
      if ($nm -like '*Danh sách chương trình*' -or $nm -like '*HaraWorks*' -or $nm -like '*Triển khai*') {
        $hwTab = $t
      }
    }
    if ($hwTab) {
      return [pscustomobject]@{ Process = $c; Root = $root; HwTab = $hwTab; PrevTab = $activeTab }
    }
  }
  return $null
}

function Get-HaraWorksDoc($root) {
  $docCond = New-Object System.Windows.Automation.PropertyCondition(
    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
    [System.Windows.Automation.ControlType]::Document
  )
  $docs = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, $docCond)
  foreach ($d in $docs) {
    if ($d.Current.Name -like '*Danh sách chương trình*' -or $d.Current.Name -like '*HaraWorks*' -or $d.Current.Name -like '*Triển khai*') {
      return $d
    }
  }
  if ($docs.Count -gt 0) { return $docs[0] }
  return $null
}

function Invoke-ElementOrParent($el) {
  if (-not $el) { return $false }
  $walker = [System.Windows.Automation.TreeWalker]::ControlViewWalker
  $cur = $el
  for ($depth = 0; $depth -lt 4 -and $cur -ne $null; $depth++) {
    try {
      $tog = $cur.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern)
      if ($tog) { $tog.Toggle(); return $true }
    } catch {}
    try {
      $inv = $cur.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern)
      if ($inv) { $inv.Invoke(); return $true }
    } catch {}
    $cur = $walker.GetParent($cur)
  }
  return $false
}

function Go-BackToList($doc) {
  $linkCond = New-Object System.Windows.Automation.AndCondition(
    (New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Hyperlink)),
    (New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::NameProperty, 'Danh sách chương trình triển khai'))
  )
  $back = $doc.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $linkCond)
  if (-not $back) {
    $linkCond2 = New-Object System.Windows.Automation.AndCondition(
      (New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Hyperlink)),
      (New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::NameProperty, 'Danh Sách Chương Trình'))
    )
    $back = $doc.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $linkCond2)
  }
  if ($back) {
    [void](Invoke-ElementOrParent $back)
    Start-Sleep -Seconds 2
  }
}

# Load seen_inbox_titles from checkpoint if available
$seenInbox = New-Object 'System.Collections.Generic.HashSet[string]'
if ($CheckpointPath -and (Test-Path $CheckpointPath)) {
  try {
    $cp = Get-Content $CheckpointPath -Raw -Encoding utf8 | ConvertFrom-Json
    if ($cp -and $cp.seen_inbox_titles) {
      foreach ($t in $cp.seen_inbox_titles) {
        if (-not [string]::IsNullOrWhiteSpace($t)) { [void]$seenInbox.Add($t.Trim().ToLower()) }
      }
    }
  } catch {}
}

$chromes = Get-ChromeWindows
$found = $null
$openedNewTab = $false

if ($chromes.Count -gt 0) {
  $found = Find-HaraWorksTab $chromes
}

if (-not $found) {
  Start-Process 'chrome.exe' -ArgumentList $DeployUrl
  $openedNewTab = $true
  for ($w = 0; $w -lt 15; $w++) {
    Start-Sleep -Seconds 1
    $chromes = Get-ChromeWindows
    if ($chromes.Count -gt 0) {
      $found = Find-HaraWorksTab $chromes
      if ($found) {
        $docCheck = Get-HaraWorksDoc $found.Root
        if ($docCheck) {
          $nodes = $docCheck.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
          if ($nodes.Count -ge 40) { break }
        }
      }
    }
  }
}

if (-not $found) {
  Write-Output 'CHROME_HARAWORKS_NOT_LOADED'
  exit 2
}

# Select HaraWorks tab silently
try {
  $sel = $found.HwTab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
  if ($sel -and -not $sel.Current.IsSelected) {
    $sel.Select()
    Start-Sleep -Milliseconds 700
  }
} catch {}

# Optional reload via Chrome toolbar Reload button
if ($Reload -and -not $openedNewTab) {
  $btnCond = New-Object System.Windows.Automation.PropertyCondition(
    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
    [System.Windows.Automation.ControlType]::Button
  )
  $btns = $found.Root.FindAll([System.Windows.Automation.TreeScope]::Descendants, $btnCond)
  foreach ($b in $btns) {
    $bn = $b.Current.Name
    if ($bn -in @('Reload', 'Tải lại', 'Reload this page', 'Tải lại trang này')) {
      try {
        $b.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
        Start-Sleep -Seconds 2
        for ($rw = 0; $rw -lt 15; $rw++) {
          Start-Sleep -Seconds 1
          $docWait = Get-HaraWorksDoc $found.Root
          if ($docWait) {
            $waitNodes = $docWait.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
            $ready = $false
            for ($wi = 0; $wi -lt $waitNodes.Count; $wi++) {
              $wn = ($waitNodes[$wi].Current.Name -replace '\s+', ' ').Trim()
              if ($wn -in @('Chưa xác nhận', 'Đã xác nhận', 'Chi tiết chương trình')) { $ready = $true; break }
            }
            if ($ready) { break }
          }
        }
      } catch {}
      break
    }
  }
}

$doc = Get-HaraWorksDoc $found.Root
if (-not $doc) {
  Write-Output 'CHROME_HARAWORKS_NO_DOC'
  exit 3
}

# If currently on a detail page, go back to list
$allInit = $doc.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
$onList = $false
for ($i = 0; $i -lt $allInit.Count; $i++) {
  if ($allInit[$i].Current.Name -eq 'Đang diễn ra') { $onList = $true; break }
}
if (-not $onList) {
  Go-BackToList $doc
  $allInit = $doc.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
}

# Find indices of 'Chưa xác nhận' and 'Đã xác nhận'
$idxUnconf = -1
$idxConf = -1
$confCount = ''
for ($i = 0; $i -lt $allInit.Count; $i++) {
  $nm = ($allInit[$i].Current.Name -replace '\s+', ' ').Trim()
  if ($nm -eq 'Chưa xác nhận' -and $idxUnconf -lt 0) { $idxUnconf = $i }
  if ($nm -eq 'Đã xác nhận' -and $idxConf -lt 0) {
    $idxConf = $i
    if ($i + 2 -lt $allInit.Count) { $confCount = $allInit[$i+2].Current.Name }
  }
}

$unconfirmedNames = New-Object 'System.Collections.Generic.List[string]'
if ($idxUnconf -ge 0) {
  $endIdx = if ($idxConf -gt $idxUnconf) { $idxConf } else { $allInit.Count }
  for ($i = $idxUnconf + 1; $i -lt $endIdx; $i++) {
    if ($allInit[$i].Current.ControlType -eq [System.Windows.Automation.ControlType]::Hyperlink) {
      $t = ($allInit[$i].Current.Name -replace '\s+', ' ').Trim()
      if ($t.Length -ge 3) { $unconfirmedNames.Add($t) }
    }
  }
}

$processedLog = New-Object 'System.Collections.Generic.List[string]'
$confirmedNow = 0
$skippedCount = 0

foreach ($progTitle in $unconfirmedNames) {
  if ($progTitle -match '(?i)kiểm tra|trắc nghiệm|quiz|bài thi|chấm điểm') {
    $processedLog.Add("[BỎ QUA - BÀI KIỂM TRA] $progTitle")
    $skippedCount++
    continue
  }

  # Re-locate hyperlink on list page
  $linkCond = New-Object System.Windows.Automation.AndCondition(
    (New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Hyperlink)),
    (New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::NameProperty, $progTitle))
  )
  $linkEl = $doc.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $linkCond)
  if (-not $linkEl) {
    $processedLog.Add("[KHÔNG MỞ ĐƯỢC] $progTitle")
    continue
  }

  [void](Invoke-ElementOrParent $linkEl)
  Start-Sleep -Seconds 3

  $detailNodes = $doc.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
  $isQuiz = $false
  $alreadyConf = $false
  $confirmTarget = $null

  for ($i = 0; $i -lt $detailNodes.Count; $i++) {
    $nm = ($detailNodes[$i].Current.Name -replace '\s+', ' ').Trim()
    if ($nm -match '(?i)bắt đầu làm bài|làm bài kiểm tra|nộp bài trắc nghiệm') { $isQuiz = $true }
    if ($nm -match '(?i)Bạn đã xác nhận hiểu rõ chương trình triển khai lúc') { $alreadyConf = $true }
    if (-not $confirmTarget -and $nm -match '(?i)^Xác nhận (đã )?hiểu|xác nhận (đã )?hiểu rõ' -and $nm -notmatch '(?i)lúc|thống kê|đã xác nhận') {
      $confirmTarget = $detailNodes[$i]
    }
  }

  if ($isQuiz) {
    $processedLog.Add("[BỎ QUA - CÓ BÀI KIỂM TRA] $progTitle")
    $skippedCount++
  } elseif ($alreadyConf) {
    $processedLog.Add("[ĐÃ XÁC NHẬN TRƯỚC ĐÓ] $progTitle")
  } elseif ($confirmTarget) {
    $okClick = Invoke-ElementOrParent $confirmTarget
    Start-Sleep -Seconds 1
    # Handle confirmation modal ("Thông báo" -> button "Xác nhận")
    $modalBtns = $doc.FindAll(
      [System.Windows.Automation.TreeScope]::Descendants,
      (New-Object System.Windows.Automation.PropertyCondition(
        [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
        [System.Windows.Automation.ControlType]::Button
      ))
    )
    $modalConfirm = $null
    for ($mi = 0; $mi -lt $modalBtns.Count; $mi++) {
      $mn = ($modalBtns[$mi].Current.Name -replace '\s+', ' ').Trim()
      if ($mn -match '(?i)^[^\p{L}\p{N}]*Xác nhận$') {
        $modalConfirm = $modalBtns[$mi]
        break
      }
    }
    $okModal = $false
    if ($modalConfirm) {
      $okModal = Invoke-ElementOrParent $modalConfirm
      Start-Sleep -Seconds 2
    } else {
      Start-Sleep -Seconds 2
    }
    $afterNodes = $doc.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
    $verified = $false
    for ($i = 0; $i -lt $afterNodes.Count; $i++) {
      $nm = ($afterNodes[$i].Current.Name -replace '\s+', ' ').Trim()
      if ($nm -match '(?i)Bạn đã xác nhận.*lúc') { $verified = $true; break }
    }
    if ($verified) {
      $processedLog.Add("[ĐÃ ĐỌC & XÁC NHẬN HIỂU] $progTitle")
      $confirmedNow++
    } else {
      $processedLog.Add("[ĐÃ BẤM NHƯNG CHƯA XÁC MINH ĐƯỢC] $progTitle (clicked=$okClick, modal=$okModal)")
    }
  } else {
    $processedLog.Add("[ĐÃ ĐỌC - KHÔNG THẤY NÚT XÁC NHẬN] $progTitle")
  }

  Go-BackToList $doc
}

# Restore user's previously active tab
if ($found.PrevTab -and $found.PrevTab -ne $found.HwTab) {
  try {
    $prevSel = $found.PrevTab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
    if ($prevSel) { $prevSel.Select() }
  } catch {}
}

$nowStr = (Get-Date).ToString('dd/MM/yyyy HH:mm:ss')
$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine("=== HARAWORKS TRIỂN KHAI (CHROME PC — $nowStr) ===")
[void]$sb.AppendLine("Trạng thái: Đang diễn ra | Chưa xác nhận: $($unconfirmedNames.Count) | Đã xác nhận: $confCount")
[void]$sb.AppendLine("")
[void]$sb.AppendLine("[CHƯƠNG TRÌNH CHƯA XÁC NHẬN ĐÃ XỬ LÝ]")
if ($processedLog.Count -eq 0) {
  [void]$sb.AppendLine("- Không có chương trình nào trong mục 'Chưa xác nhận'.")
} else {
  foreach ($line in $processedLog) { [void]$sb.AppendLine("- $line") }
}

[System.IO.File]::WriteAllText($OutPath, $sb.ToString().Trim(), [System.Text.UTF8Encoding]::new($false))
Write-Output ("HARAWORKS_CHROME_OK | unconfirmed={0} | confirmed_now={1} | skipped={2} | already_confirmed={3} | out={4}" -f $unconfirmedNames.Count, $confirmedNow, $skippedCount, $confCount, $OutPath)
