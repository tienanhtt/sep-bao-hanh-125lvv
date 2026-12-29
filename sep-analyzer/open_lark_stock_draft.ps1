param(
  [string]$RequestJsonPath,
  [switch]$Inspect
)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Windows.Forms
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
public static class StockDraftWindow {
    public delegate bool Callback(IntPtr h, IntPtr p);
    [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr h, Callback callback, IntPtr p);
    [DllImport("user32.dll")] public static extern bool EnumWindows(Callback callback, IntPtr p);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h,int mode);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern void SwitchToThisWindow(IntPtr h,bool altTab);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h,out uint pid);
    [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint source, uint target, bool attach);
    [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr h);
    [DllImport("user32.dll")] static extern bool PeekMessage(out Message msg, IntPtr window, uint min, uint max, uint remove);
    [DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId();
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassName(IntPtr h,StringBuilder text,int n);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x,int y);
    [DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(POINT point);
    [DllImport("user32.dll")] public static extern void mouse_event(uint f,uint x,uint y,uint data,UIntPtr extra);
    [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
    [StructLayout(LayoutKind.Sequential)] struct Message {
        public IntPtr Window;
        public uint Id;
        public UIntPtr WParam;
        public IntPtr LParam;
        public uint Time;
        public POINT Position;
        public uint Private;
    }
    public static IntPtr[] RenderWindows(IntPtr main, uint pid) {
        var windows=new List<IntPtr>();
        EnumWindows((window,arg)=>{
            uint owner; GetWindowThreadProcessId(window,out owner);
            if(owner!=pid || !IsWindowVisible(window)) return true;
            if(window!=main) windows.Add(window);
            EnumChildWindows(window,(h,l)=>{
                var cls=new StringBuilder(135); GetClassName(h,cls,135);
                if(IsWindowVisible(h) && cls.ToString()=="Chrome_RenderWidgetHostHWND") windows.Add(h);
                return true;
            },IntPtr.Zero);
            return true;
        },IntPtr.Zero);
        windows.Add(main);
        return windows.ToArray();
    }
    public static void Click(int x,int y) {
        SetCursorPos(x,y);
        mouse_event(2,0,0,0,UIntPtr.Zero); mouse_event(4,0,0,0,UIntPtr.Zero);
    }
    public static bool IsForegroundProcess(uint pid) {
        uint owner;
        GetWindowThreadProcessId(GetForegroundWindow(),out owner);
        return owner==pid;
    }
    public static void Activate(IntPtr window, uint pid) {
        if(IsIconic(window)) ShowWindow(window,9);
        if(IsForegroundProcess(pid) || SetForegroundWindow(window)) return;
        SwitchToThisWindow(window,true);
        if(IsForegroundProcess(pid)) return;
        uint ignored;
        uint foregroundThread=GetWindowThreadProcessId(GetForegroundWindow(),out ignored);
        uint ownThread=GetCurrentThreadId();
        if(foregroundThread==0 || foregroundThread==ownThread) return;
        Message message;
        PeekMessage(out message,IntPtr.Zero,0,0,0);
        if(!AttachThreadInput(ownThread,foregroundThread,true)) return;
        try {
            BringWindowToTop(window);
            SetForegroundWindow(window);
        } finally { AttachThreadInput(ownThread,foregroundThread,false); }
    }
}
'@

$group = '125LVV _ ĐƠN HÀNG'
$lark=$null
for($attempt=0;$attempt -lt 5 -and !$lark;$attempt++){
  $lark=Get-Process -Name Lark,Feishu -ErrorAction SilentlyContinue |
    Where-Object { $_.MainWindowHandle -ne 0 -and $_.MainWindowTitle -in @('Lark','Feishu') } | Select-Object -First 1
  if (!$lark) { Start-Sleep -Milliseconds 280 }
}
if (!$lark) {
  if ($Inspect) { throw 'Hãy mở Lark Desktop và đăng nhập.' }
  @{ok=$false;error='Hãy mở Lark Desktop và đăng nhập.'}|ConvertTo-Json -Compress
  return
}
$main = $lark.MainWindowHandle
[void][StockDraftWindow]::SetProcessDPIAware()

function Step([int]$Number,[string]$Label) {
  $script:draftStage=$Label
  if ($env:SEP_PROGRESS_FILE) {
    try { [IO.File]::WriteAllText($env:SEP_PROGRESS_FILE, "$Number|5|$Label",[Text.UTF8Encoding]::new($false)) } catch {}
  }
}
function Wait-Node([scriptblock]$Probe,[string]$ErrorText,[int]$Seconds=7) {
  $limit = [DateTime]::UtcNow.AddSeconds($Seconds)
  do {
    $result = & $Probe
    if ($result) { return $result }
    Start-Sleep -Milliseconds 160
  } while ([DateTime]::UtcNow -lt $limit)
  throw $ErrorText
}
function Test-SameName([string]$A,[string]$B) {
  return (($A -replace '[\u200B-\u200F\uFEFF]','' -replace '\s+',' ').Trim().Normalize() -ieq $B)
}
function Get-Roots {
  foreach ($handle in [StockDraftWindow]::RenderWindows($main,[uint32]$lark.Id)) {
    try { [Windows.Automation.AutomationElement]::FromHandle($handle) } catch {}
  }
}
function Nodes($Root,$Condition=[Windows.Automation.Condition]::TrueCondition) {
  try {
    foreach ($node in $Root.FindAll([Windows.Automation.TreeScope]::Descendants,$Condition)) {
      if (!$node.Current.IsOffscreen) { $node }
    }
  } catch [Windows.Automation.ElementNotAvailableException] {}
}
function Assert-Lark {
  if (![StockDraftWindow]::IsForegroundProcess([uint32]$lark.Id)) { throw 'Lark không còn ở trước màn hình. Chưa gửi tin.' }
}
function Click-Node($Node) {
  Assert-Lark
  $pt=New-Object Windows.Point
  if (!$Node -or !$Node.TryGetClickablePoint([ref]$pt)) {
    throw 'Điều khiển Lark chưa sẵn sàng.'
  }
  $native=New-Object 'StockDraftWindow+POINT'
  $native.X=[int]$pt.X
  $native.Y=[int]$pt.Y
  [uint32]$owner=0
  [void][StockDraftWindow]::GetWindowThreadProcessId([StockDraftWindow]::WindowFromPoint($native),[ref]$owner)
  if ($owner -ne $lark.Id) { throw 'Điều khiển Lark đang bị che.' }
  [StockDraftWindow]::Click($native.X,$native.Y)
}
function Paste([string]$Text) {
  Assert-Lark
  [Windows.Forms.Clipboard]::SetDataObject($Text,$true,5,80)
  [Windows.Forms.SendKeys]::SendWait('^v')
  Start-Sleep -Milliseconds 320
}
function Get-ActiveChat {
  $msgCondition=[Windows.Automation.PropertyCondition]::new([Windows.Automation.AutomationElement]::ClassNameProperty,'chatMessages')
  foreach($root in Get-Roots) {
    if (!$root.FindFirst([Windows.Automation.TreeScope]::Descendants,$msgCondition)) { continue }
    foreach ($title in (Nodes $root | Select-Object -First 75 | Where-Object { Test-SameName $_.Current.Name $group })) {
      $parent=[Windows.Automation.TreeWalker]::RawViewWalker.GetParent($title)
      if ($parent -and $parent.Current.ClassName -match 'chatWindow_chatName|chat.*header') { return $root }
    }
  }
}

function Get-Editor {
  $chat=Get-ActiveChat
  if (!$chat) { return }
  Nodes $chat | Where-Object { $_.Current.ClassName -match '^zone-container .*\binnerdocbody\b' } | Select-Object -First 1
}
function Read-Editor($Editor) {
  $pattern=$null
  if (!$Editor -or !$Editor.TryGetCurrentPattern([Windows.Automation.TextPattern]::Pattern,[ref]$pattern)) {
    throw 'Không đọc được ô soạn tin Lark.'
  }
  $range=$pattern.DocumentRange
  $text=($range.GetText(12000) -replace '[\u200B-\u200F\uFEFF]','').Trim()
  # Lark exposes the placeholder as document text when the chat composer is empty.
  if ($range.GetChildren().Count -eq 0 -and (Test-SameName $text "Message $group")) { return '' }
  return $text
}
function Test-EditorFocus($Editor) {
  $target=$Editor.GetRuntimeId() -join ','
  $bounds=$Editor.Current.BoundingRectangle
  $focused=[Windows.Automation.AutomationElement]::FocusedElement
  for($i=0;$i -lt 6 -and $focused;$i++) {
    $current=$focused.Current
    if (($focused.GetRuntimeId() -join ',') -eq $target -or
        ($current.ClassName -match '^zone-container .*\binnerdocbody\b' -and $current.BoundingRectangle -eq $bounds)) { return $true }
    $focused=[Windows.Automation.TreeWalker]::RawViewWalker.GetParent($focused)
  }
  return $false
}
function Focus-Editor($Editor) {
  Assert-Lark
  if (!(Test-EditorFocus $Editor)) {
    try { $Editor.SetFocus() } catch [InvalidOperationException] {}
    Start-Sleep -Milliseconds 180
  }
  if (!(Test-EditorFocus $Editor)) {
    Click-Node $Editor
    Start-Sleep -Milliseconds 180
  }
  Assert-Lark
  if (!(Test-EditorFocus $Editor) -or !(Get-ActiveChat)) { throw 'Ô soạn tin Lark không còn được chọn.' }
}
function Find-Mention([string]$Alias) {
  $editor=Get-Editor
  if (!$editor) { return }
  $box=$editor.Current.BoundingRectangle
  foreach($root in Get-Roots) {
    foreach($node in (Nodes $root | Where-Object { $_.Current.Name.Trim() -match "^@?\s*$Alias$" })) {
      $parent=$node
      for($level=0;$level -lt 6 -and $parent;$level++) {
        $item=$parent.Current
        $bounds=$item.BoundingRectangle
        $near=$bounds.Right -gt $box.Left -and $bounds.Left -lt $box.Right -and
          $bounds.Bottom -ge ($box.Top-500) -and $bounds.Top -le $box.Bottom
        $container=[Windows.Automation.TreeWalker]::RawViewWalker.GetParent($parent)
        if ($near -and $item.ClassName -match '\bmention-suggestion\b' -and
          $container -and $container.Current.ClassName -match '\badit-mentionList\b') { return $parent }
        if ($item.ClassName -match '\b(?:chatMessages|richTextContainer|lark__editor--chat)\b') { break }
        $parent=$container
      }
    }
  }
}
function Add-Mention([string]$Query,[string]$Alias,[string]$Label) {
  $editor=Get-Editor
  if (!$editor) { throw 'Không còn đứng ở ô soạn tin của nhóm ĐƠN HÀNG.' }
  $tail='@'+$Query
  $partial=(Read-Editor $editor).EndsWith($tail,[StringComparison]::OrdinalIgnoreCase)
  $option=if($partial){ Find-Mention $Alias }
  if (!$option) {
    Focus-Editor $editor
    [Windows.Forms.SendKeys]::SendWait('^{END}')
    if ($partial) { [Windows.Forms.SendKeys]::SendWait('+{LEFT '+$tail.Length+'}') }
    [Windows.Forms.SendKeys]::SendWait('@')
    Start-Sleep -Milliseconds 220
    [Windows.Forms.SendKeys]::SendWait($Query)
    $option=Wait-Node { Find-Mention $Alias } "Chưa chọn được tag $Label trong Lark. Bản nháp vẫn ở ô soạn tin."
  }
  Assert-Lark
  $select=$null
  if ($option.TryGetCurrentPattern([Windows.Automation.InvokePattern]::Pattern,[ref]$select)) {
    $select.Invoke()
  } else {
    Click-Node $option
  }
  [void](Wait-Node {
    $current=Get-Editor
    if ($current) {
      $text=Read-Editor $current
      $text -match $Alias -and !$text.EndsWith($tail,[StringComparison]::OrdinalIgnoreCase)
    }
  } "Lark chưa chèn được tag $Label. Bản nháp vẫn ở ô soạn tin." 3)
}
function Normalize-Draft([string]$Text) { return (($Text -replace '\s+',' ').Trim().Normalize()) }
function Get-SearchInput {
  $input=[Windows.Automation.AutomationElement]::FocusedElement
  $parent=$input
  for($level=0;$level -lt 6 -and $parent;$level++) {
    if ($parent.Current.ClassName -match '\bserp-search-bar\b') { return $input }
    $parent=[Windows.Automation.TreeWalker]::RawViewWalker.GetParent($parent)
  }
}
function Get-GroupSearchResult([switch]$Shortcuts) {
  foreach($root in Get-Roots) {
    foreach($node in (Nodes $root | Where-Object { Test-SameName $_.Current.Name $group })) {
      $parent=$node
      for($i=0;$i -lt 5 -and $parent;$i++) {
        $class=$parent.Current.ClassName
        if ($Shortcuts) {
          if ($class -match '^feed-shortcut-item$|^feed-card-item') { return $node }
        } elseif ($class -match 'search.*(?:item|result)|(?:item|result).*search|serp.*(?:item|result)|(?:item|result).*serp' -or
            $parent.Current.ControlType -in @([Windows.Automation.ControlType]::ListItem,[Windows.Automation.ControlType]::DataItem)) { return $node }
        $parent=[Windows.Automation.TreeWalker]::RawViewWalker.GetParent($parent)
      }
    }
  }
}

$guard=[Threading.Mutex]::new($false,'Local\SEP_Lark_Read_125LVV')
$script:draftStage='Mở Lark'
$owned=$false
$saved=$null
try {
  try { $owned=$guard.WaitOne(0) } catch [Threading.AbandonedMutexException] { $owned=$true }
  if (!$owned) { throw 'Lark đang được một tác vụ khác sử dụng.' }
  $saved=[Windows.Forms.Clipboard]::GetDataObject()
  [StockDraftWindow]::Activate($main,[uint32]$lark.Id)
  [void](Wait-Node { [StockDraftWindow]::IsForegroundProcess([uint32]$lark.Id) } 'Chưa đưa được Lark lên trước màn hình. Hãy mở cửa sổ Lark và thử lại.' 3)
  Step 2 'Đang mở nhóm 125LVV _ ĐƠN HÀNG'
  $chat=Get-ActiveChat
  if (!$chat) {
    $groupShortcut=Get-GroupSearchResult -Shortcuts
    if ($groupShortcut) {
      Click-Node $groupShortcut
      Start-Sleep -Milliseconds 450
      $chat=Get-ActiveChat
    }
  }
  if (!$chat) {
    $root=[Windows.Automation.AutomationElement]::FromHandle($main)
    $search=Nodes $root | Where-Object {$_.Current.ClassName -eq 'SearchButton'} | Select-Object -First 1
    if (!$search) { throw 'Không thấy nút Tìm kiếm của Lark.' }
    $action=$null
    if ($search.TryGetCurrentPattern([Windows.Automation.InvokePattern]::Pattern,[ref]$action)) { $action.Invoke() }
    else { Click-Node $search }
    [void](Wait-Node { Get-SearchInput } 'Không thấy ô tìm nhóm trong Lark.')
    Paste $group
    Start-Sleep -Milliseconds 500
    if (!(Get-GroupSearchResult) -and (Get-SearchInput)) {
      # Enter is scoped to the Lark search dialog, before opening any message editor.
      Assert-Lark
      [Windows.Forms.SendKeys]::SendWait('{ENTER}')
    }
    if ($Inspect) {
      Start-Sleep -Milliseconds 1000
      foreach($root in Get-Roots) {
        foreach($hit in (Nodes $root | Where-Object { Test-SameName $_.Current.Name $group } | Select-Object -First 3)){
          for($i=0;$i -lt 5 -and $hit;$i++){
            Write-Output ('RESULT STRUCTURE: '+$hit.Current.ControlType.ProgrammaticName+' '+$hit.Current.ClassName)
            $hit=[Windows.Automation.TreeWalker]::RawViewWalker.GetParent($hit)
          }
        }
      }
    }
    $match=Wait-Node { Get-GroupSearchResult } 'Không xác minh được kết quả tìm nhóm 125LVV _ ĐƠN HÀNG.'
    Click-Node $match
    $chat=Wait-Node { Get-ActiveChat } 'Chưa mở được đúng nhóm 125LVV _ ĐƠN HÀNG.'
  }
  if ($Inspect) {
    Nodes $chat | Where-Object { $_.Current.ControlType -eq [Windows.Automation.ControlType]::Edit -or $_.Current.ClassName -match 'editor|composer' } |
      Select-Object -Last 16 | ForEach-Object {
        $name=if($_.Current.Name -match '^(?:Message|Send|Nhập|Gửi|Type)'){ $_.Current.Name.Substring(0,[Math]::Min(55,$_.Current.Name.Length)) }else{''}
        Write-Output ('EDITOR STRUCTURE: '+$_.Current.ControlType.ProgrammaticName+' '+$_.Current.ClassName+' '+$name)
      }
    $inspectEditor=Get-Editor
    if ($inspectEditor) { Write-Output ('DRAFT_PRESENT='+[bool](Read-Editor $inspectEditor)) }
    return
  }
  Step 3 'Đang điền nội dung bản nháp'
  $request=Get-Content -LiteralPath $RequestJsonPath -Raw -Encoding UTF8 | ConvertFrom-Json
  $body=[string]$request.body
  if (!$body.Trim()) { throw 'Bản nháp chưa có nội dung.' }
  $editor=Wait-Node { Get-Editor } 'Không tìm thấy ô soạn tin của nhóm ĐƠN HÀNG.'
  $bodyNormalized=Normalize-Draft $body
  $draft=Normalize-Draft (Read-Editor $editor)
  $lan='(?:\([A-Z]\s*\d+\)\s*)?CPSHCM_125LVV_KHO_LAN(?:\s*(?:🍁|🍂)\uFE0F?)?'
  $dung='S28_CPSHCM_125LVV_KHO_DŨNG\s*\(1995\)'
  $tail=''
  if ($draft) {
    if ($draft.StartsWith($bodyNormalized,[StringComparison]::Ordinal)) {
      $tail=$draft.Substring($bodyNormalized.Length).Trim()
    }
    if (!$draft.StartsWith($bodyNormalized,[StringComparison]::Ordinal) -or
        $tail -notmatch ('^(?:@?'+$lan+'(?:\s*@?(?:'+$dung+'|S28_CPSHCM))?|@KHO_LAN)?$')) {
      throw 'Nhóm ĐƠN HÀNG đã có bản nháp khác. Hãy xử lý bản nháp đó trước để tránh ghi đè.'
    }
  } else {
    Focus-Editor $editor
    if ((Read-Editor (Get-Editor)).Length) { throw 'Nhóm ĐƠN HÀNG đã có bản nháp. Hãy xử lý bản nháp đó trước để tránh ghi đè.' }
    Paste ($body + "`n")
    if ((Normalize-Draft (Read-Editor (Get-Editor))) -cne $bodyNormalized) { throw 'Lark chưa nhận đúng nội dung bản nháp.' }
  }
  Step 4 'Đang gắn tag Kho Lan'
  if ($tail -notmatch $lan) { Add-Mention 'KHO_LAN' $lan 'Kho Lan' }
  Step 5 'Đang gắn tag Kho Dũng'
  if ($tail -notmatch $dung) { Add-Mention 'S28_CPSHCM' $dung 'Kho Dũng' }
  [ordered]@{ok=$true;message='Bản nháp đã sẵn sàng trong Lark. Bạn kiểm tra rồi tự gửi.'}|ConvertTo-Json -Compress
} catch {
  if ($Inspect) { throw }
  [ordered]@{ok=$false;error=$_.Exception.Message;stage=$script:draftStage}|ConvertTo-Json -Compress
} finally {
  if($owned) {
    try { if($saved){[Windows.Forms.Clipboard]::SetDataObject($saved,$true)}else{[Windows.Forms.Clipboard]::Clear()} }catch{}
    $guard.ReleaseMutex()
  }
  $guard.Dispose()
}
