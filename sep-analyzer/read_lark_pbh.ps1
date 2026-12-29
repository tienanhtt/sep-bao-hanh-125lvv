[CmdletBinding()]
param(
 [string]$GroupName='PBH_125LVV_HCM',
 [string]$CachePath='',
 [int]$RetentionDays=30,
 [string]$OrdersPath='',
 [switch]$SilentOnly,
 [ValidateRange(1,50)][int]$MaxPages=2,
 [ValidateRange(0,200)][int]$MaxNewLinks=8,
 [ValidateRange(5,300)][int]$MaxSeconds=30
)
$ErrorActionPreference='Stop'
if(!$CachePath){$CachePath=Join-Path $PSScriptRoot 'lark_pbh_cache.json'}
if(!$OrdersPath){$OrdersPath=Join-Path $PSScriptRoot 'sep_android_latest.json'}
Add-Type -AssemblyName System.Windows.Forms
$guard=New-Object Threading.Mutex($false,'Local\SEP_Lark_Read_125LVV')
$owned=$false
try{$owned=$guard.WaitOne(0)}catch [Threading.AbandonedMutexException]{$owned=$true}
if(!$owned){$guard.Dispose();Write-Output 'LARK_BUSY';exit 5}
$savedClipboard=$null
try {
 if(!$SilentOnly){$savedClipboard=[Windows.Forms.Clipboard]::GetDataObject()}
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes
Add-Type -AssemblyName System.Windows.Forms

if(!('LarkWinHelper' -as [type])){
Add-Type -TypeDefinition @"
using System;
using System.Text;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Threading;
public class LarkWinHelper {
  public delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr p, EnumProc cb, IntPtr l);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder sb, int n);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassName(IntPtr h, StringBuilder sb, int n);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int nCmdShow);
  [DllImport("user32.dll")] public static extern void SwitchToThisWindow(IntPtr h, bool fAltTab);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
  public static IntPtr FindMainLarkWindow(HashSet<uint> pids) {
    IntPtr exact = IntPtr.Zero;
    IntPtr fallback = IntPtr.Zero;
    EnumWindows((h, l) => {
      uint pid; GetWindowThreadProcessId(h, out pid);
      if (!pids.Contains(pid) || !IsWindowVisible(h)) return true;
      var sb = new StringBuilder(256); GetWindowText(h, sb, 256);
      var title = sb.ToString().Trim();
      if (title == "Lark" || title == "Feishu") { exact = h; return false; }
      if (fallback == IntPtr.Zero && !string.IsNullOrEmpty(title)) fallback = h;
      return true;
    }, IntPtr.Zero);
    return exact != IntPtr.Zero ? exact : fallback;
  }
  public static List<IntPtr> GetVisibleRenderHwnds(IntPtr main) {
    var res = new List<IntPtr>();
    EnumChildWindows(main, (h, l) => {
      if (!IsWindowVisible(h)) return true;
      var c = new StringBuilder(128); GetClassName(h, c, 128);
      if (c.ToString() == "Chrome_RenderWidgetHostHWND") res.Add(h);
      return true;
    }, IntPtr.Zero);
    return res;
  }
  public static void ClickAt(int x, int y) {
    SetCursorPos(x, y);
    Thread.Sleep(40);
    mouse_event(0x0002, 0, 0, 0, UIntPtr.Zero);
    Thread.Sleep(30);
    mouse_event(0x0004, 0, 0, 0, UIntPtr.Zero);
  }
}
"@
}

[LarkWinHelper]::SetProcessDPIAware() | Out-Null
$larkProcs = Get-Process | Where-Object { $_.ProcessName -match '^Lark$|^Feishu$' }
$larkPids = New-Object 'System.Collections.Generic.HashSet[uint32]'
foreach ($lp in $larkProcs) { [void]$larkPids.Add([uint32]$lp.Id) }
$mainHwnd = if ($larkPids.Count -gt 0) { [LarkWinHelper]::FindMainLarkWindow($larkPids) } else { [IntPtr]::Zero }
if ($mainHwnd -eq [IntPtr]::Zero) {
  $lark = $larkProcs | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
  if ($lark) { $mainHwnd = $lark.MainWindowHandle }
}
if ($mainHwnd -eq [IntPtr]::Zero) {
  Write-Output 'LARK_NOT_RUNNING'
  exit 2
}
if ([LarkWinHelper]::IsIconic($mainHwnd)) {
  [LarkWinHelper]::ShowWindow($mainHwnd, 9) | Out-Null
  Start-Sleep -Milliseconds 300
}

$renderHwnds = [LarkWinHelper]::GetVisibleRenderHwnds($mainHwnd)
if ($renderHwnds.Count -eq 0) {
  Write-Output 'LARK_NO_WEBVIEW'
  exit 3
}



if(!('LarkLinkInput' -as [type])){
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class LarkLinkInput {
 [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
 [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint id);
 [DllImport("user32.dll",SetLastError=true)] public static extern IntPtr OpenInputDesktop(uint f,bool inherit,uint access);
 [DllImport("user32.dll")] public static extern bool CloseDesktop(IntPtr desktop);
 public static bool DesktopAvailable(){ var h=OpenInputDesktop(0,false,0x0100); if(h==IntPtr.Zero)return false;CloseDesktop(h);return true; }
 [DllImport("user32.dll")] public static extern bool SetCursorPos(int x,int y);
 [DllImport("user32.dll")] public static extern void mouse_event(uint f,uint x,uint y,uint d,UIntPtr e);
 public static void Wheel(int x,int y,int delta) { SetCursorPos(x,y); mouse_event(0x0800,0,0,unchecked((uint)delta),UIntPtr.Zero); }
 public static void RightClick(int x,int y) { SetCursorPos(x,y); mouse_event(8,0,0,0,UIntPtr.Zero); mouse_event(16,0,0,0,UIntPtr.Zero); }
}
"@
}
function Get-ChatRoot {
 foreach($h in [LarkWinHelper]::GetVisibleRenderHwnds($mainHwnd)){
  $root=[Windows.Automation.AutomationElement]::FromHandle($h)
  $elements=$root.FindAll([Windows.Automation.TreeScope]::Descendants,[Windows.Automation.Condition]::TrueCondition)
  $head=@($elements | Select-Object -First 28 | ForEach-Object {$_.Current.Name})
  $chatCondition=New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::ClassNameProperty,'chatMessages')
  if(($head -contains $GroupName) -and $root.FindFirst([Windows.Automation.TreeScope]::Descendants,$chatCondition)) {return $root}
 }
 throw 'LARK_GROUP_NOT_OPEN'
}
function Get-Cards($root){
 $cardCondition=New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::ClassNameProperty,'universal-card-root')
 $nodes=$root.FindAll([Windows.Automation.TreeScope]::Descendants,$cardCondition)
 $list=New-Object 'System.Collections.Generic.List[System.Windows.Automation.AutomationElement]'
 $seen=New-Object 'System.Collections.Generic.HashSet[string]'
 foreach($node in $nodes){
  $candidate=$node
  $parent=[Windows.Automation.TreeWalker]::ControlViewWalker.GetParent($node)
  for($depth=0;$depth -lt 8 -and $parent;$depth++){
   $class=$parent.Current.ClassName
   if($class -eq 'chatMessages'){break}
   if($class -match '^message-thread-wrapper\b'){$candidate=$parent;break}
   if($class -match '\bMessageContextMenuTrigger\b'){$candidate=$parent}
   $parent=[Windows.Automation.TreeWalker]::ControlViewWalker.GetParent($parent)
  }
  $id=($candidate.GetRuntimeId() -join '.')
  if($seen.Add($id)){$list.Add($candidate)}
 }
 return $list.ToArray()
}

function Assert-LarkFocus {
 if(![LarkLinkInput]::DesktopAvailable()){throw 'LARK_DESKTOP_LOCKED_OR_UNAVAILABLE'}
 [uint32]$fgPid=0
 [void][LarkLinkInput]::GetWindowThreadProcessId([LarkLinkInput]::GetForegroundWindow(),[ref]$fgPid)
 if(!$larkPids.Contains($fgPid)){throw 'LARK_FOCUS_CHANGED'}
}
function Get-MessageText($element){
 $condition=New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::ControlTypeProperty,[Windows.Automation.ControlType]::Text)
 $request=New-Object Windows.Automation.CacheRequest
 $request.Add([Windows.Automation.AutomationElement]::NameProperty)
 $request.TreeScope=[Windows.Automation.TreeScope]::Element
 $scope=$request.Activate()
 try{$texts=$element.FindAll([Windows.Automation.TreeScope]::Descendants,$condition)}finally{$scope.Dispose()}
 $buffer=New-Object 'System.Collections.Generic.List[string]'
 foreach($text in $texts){
  $value=($text.Cached.Name -replace '[\u200B-\u200D\uFEFF]','').Trim()
  if($value){$buffer.Add($value)}
 }
 return ($buffer -join "`n")
}
function Get-Fingerprint([string]$value){
 $sha=[Security.Cryptography.SHA256]::Create()
 try {return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($value)))).Replace('-','').ToLowerInvariant()}finally{$sha.Dispose()}
}
function Get-Link($wrapper,[string]$expected){
 Assert-LarkFocus
 $pattern=$null
 if($wrapper.TryGetCurrentPattern([Windows.Automation.ScrollItemPattern]::Pattern,[ref]$pattern)){$pattern.ScrollIntoView()}
 Start-Sleep -Milliseconds 140
 Assert-LarkFocus
 $nameCondition=New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::ControlTypeProperty,[Windows.Automation.ControlType]::Text)
 $heading=$wrapper.FindAll([Windows.Automation.TreeScope]::Descendants,$nameCondition) | Where-Object {$_.Current.Name -match '^(ĐÃ TÌM THẤY|THÔNG TIN|Thực trạng|SO PBH GỬI)'} | Select-Object -First 1
 if(!$heading){throw 'LARK_HEADER_MISSING'}
 $scrollHeader=$null
 if($heading.TryGetCurrentPattern([Windows.Automation.ScrollItemPattern]::Pattern,[ref]$scrollHeader)){$scrollHeader.ScrollIntoView()}
 Start-Sleep -Milliseconds 300
 if((Get-MessageText $wrapper) -ne $expected){throw 'LARK_MESSAGE_CHANGED_AFTER_SCROLL'}
 $point=New-Object Windows.Point
 if(!$heading.TryGetClickablePoint([ref]$point)){throw 'LARK_MESSAGE_NOT_VISIBLE'}
 $windowRect=[Windows.Automation.AutomationElement]::FromHandle($mainHwnd).Current.BoundingRectangle
 if(!$windowRect.Contains($point)){throw 'LARK_MESSAGE_OUTSIDE_WINDOW'}
 # A unique marker prevents stale clipboard contents from becoming a new message URL.
 $sentinel='SEP-LARK-'+[guid]::NewGuid().ToString('N')
  $clipboardSet=$false
 for($clipTry=0;$clipTry -lt 4;$clipTry++){
  try{[Windows.Forms.Clipboard]::SetDataObject($sentinel,$true,5,80);$clipboardSet=$true;break}catch{Start-Sleep -Milliseconds 120}
 }
 if(!$clipboardSet){throw 'LARK_CLIPBOARD_BUSY'}
 [LarkLinkInput]::RightClick([int]$point.X,[int]$point.Y)
 $copy=$null
 $stop=[DateTime]::UtcNow.AddSeconds(2)
 do{
  $root=[Windows.Automation.AutomationElement]::FromHandle($mainHwnd)
  $name=New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::ControlTypeProperty,[Windows.Automation.ControlType]::MenuItem)
  $copy=$root.FindAll([Windows.Automation.TreeScope]::Descendants,$name) | Where-Object {$_.Current.Name.Trim() -in @('Copy Message Link','Sao chép liên kết tin nhắn')} | Select-Object -First 1
  if(!$copy){Start-Sleep -Milliseconds 100}
 }while(!$copy -and [DateTime]::UtcNow -lt $stop)
 if(!$copy){[Windows.Forms.SendKeys]::SendWait('{ESC}');throw 'LARK_COPY_LINK_UNAVAILABLE'}
 Assert-LarkFocus
 $invoke=$null
 if($copy.TryGetCurrentPattern([Windows.Automation.InvokePattern]::Pattern,[ref]$invoke)){$invoke.Invoke()}
 else{
  $pt=New-Object Windows.Point
  if(!$copy.TryGetClickablePoint([ref]$pt)){throw 'LARK_MENU_NOT_VISIBLE'}
  [LarkWinHelper]::ClickAt([int]$pt.X,[int]$pt.Y)
 }
 $stop=[DateTime]::UtcNow.AddSeconds(2)
 do{
  Start-Sleep -Milliseconds 100
  $value=[Windows.Forms.Clipboard]::GetText()
  foreach($match in [regex]::Matches($value,'https://[^\s<>"]+')){
   $u=$null
   if([Uri]::TryCreate($match.Value,[UriKind]::Absolute,[ref]$u) -and $u.Scheme -eq 'https' -and $u.Host -eq 'applink.larksuite.com' -and $u.AbsolutePath -match '/message'){
    return $u.AbsoluteUri
   }
  }
 }while([DateTime]::UtcNow -lt $stop)
 throw 'LARK_LINK_NOT_COPIED'
}
function Open-Chat {
 if(!$SilentOnly){
  [LarkWinHelper]::SetForegroundWindow($mainHwnd)|Out-Null
  Start-Sleep -Milliseconds 150
  foreach($h in [LarkWinHelper]::GetVisibleRenderHwnds($mainHwnd)){
   $r=[Windows.Automation.AutomationElement]::FromHandle($h)
   $nodes=$r.FindAll([Windows.Automation.TreeScope]::Descendants,[Windows.Automation.Condition]::TrueCondition)
   if(@($nodes | Where-Object {$_.Current.ClassName -match '\bserp-search-bar\b'}).Count){
    Assert-LarkFocus
    [Windows.Forms.SendKeys]::SendWait('{ESC}')
    Start-Sleep -Milliseconds 150
    break
   }
  }
 }
 try{return Get-ChatRoot}catch{
  if($SilentOnly){throw}
 }
 Assert-LarkFocus
 foreach($h in [LarkWinHelper]::GetVisibleRenderHwnds($mainHwnd)){
  $root=[Windows.Automation.AutomationElement]::FromHandle($h)
  $all=$root.FindAll([Windows.Automation.TreeScope]::Descendants,[Windows.Automation.Condition]::TrueCondition)
  $head=@($all | Select-Object -First 32 | ForEach-Object {$_.Current.Name})
  if($head -notcontains 'Filter' -or $head -notcontains 'Chats'){continue}
  $condition=New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::NameProperty,$GroupName)
  $candidates=$root.FindAll([Windows.Automation.TreeScope]::Descendants,$condition)
  foreach($candidate in $candidates){
   $pt=New-Object Windows.Point
   if(!$candidate.TryGetClickablePoint([ref]$pt)){continue}
   if(!$root.Current.BoundingRectangle.Contains($pt)){continue}
   Assert-LarkFocus
   [LarkWinHelper]::ClickAt([int]$pt.X,[int]$pt.Y)
   $until=[DateTime]::UtcNow.AddSeconds(3)
   do{
    Start-Sleep -Milliseconds 150
    try{return Get-ChatRoot}catch{}
   }while([DateTime]::UtcNow -lt $until)
  }
 }
 throw 'LARK_GROUP_NOT_VISIBLE_IN_SIDEBAR'
}

if(![LarkLinkInput]::DesktopAvailable()){throw 'LARK_DESKTOP_LOCKED_OR_UNAVAILABLE'}
$chat=Open-Chat
$records=@{}
$cache=$null
if(Test-Path -LiteralPath $CachePath){$cache=Get-Content -LiteralPath $CachePath -Raw -Encoding UTF8 | ConvertFrom-Json}
$now=[DateTimeOffset]::Now.ToString('o')
$cutoff=(Get-Date).AddDays(-$RetentionDays)
if($cache){
 foreach($it in $cache.items){
  if(!$it.so){continue}
  $keep=$true
  $dt=[datetime]::MinValue
  if($it.time -and [datetime]::TryParse([string]$it.time,[ref]$dt) -and $dt -lt $cutoff){$keep=$false}
  if($keep){$records[$it.so.ToUpperInvariant()]=$it}
 }
}
$wanted=New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
if(Test-Path -LiteralPath $OrdersPath){
 $orders=Get-Content -LiteralPath $OrdersPath -Raw -Encoding UTF8 | ConvertFrom-Json
 foreach($order in $orders){if($order.so -and !$order.da_tra_khach){[void]$wanted.Add([string]$order.so)}}
}
$sources=@{}
if($cache -and $cache.sources){
 foreach($source in $cache.sources){
 $seenAt=[datetime]::MinValue
 $checked=if($source.PSObject.Properties['checked_at']){$source.checked_at}else{$source.observed_at}
 if($source.key -and [datetime]::TryParse([string]$checked,[ref]$seenAt) -and $seenAt -ge $cutoff){$sources[$source.key]=$source}
}
}
$parsed=New-Object 'System.Collections.Generic.HashSet[string]'
$copied=0;$failed=0;$attempted=0;$pages=0;$cacheHits=0;$changed=0
$selectedResults=@{}
$seenSources=New-Object 'System.Collections.Generic.HashSet[string]'
$deadline=[DateTime]::UtcNow.AddSeconds($MaxSeconds)
if(!$SilentOnly){[LarkWinHelper]::SetForegroundWindow($mainHwnd)|Out-Null;Start-Sleep -Milliseconds 150}
if(!$SilentOnly){
 $last=Get-Cards $chat | Select-Object -Last 1
 $scrollLast=$null
 if($last -and $last.TryGetCurrentPattern([Windows.Automation.ScrollItemPattern]::Pattern,[ref]$scrollLast)){
  Assert-LarkFocus
  $scrollLast.ScrollIntoView()
  Start-Sleep -Milliseconds 450
 }
}
if(!$SilentOnly){
 for($newer=0;$newer -lt 2;$newer++){
  Assert-LarkFocus
  $chat=Get-ChatRoot
  $view=$chat.FindAll([Windows.Automation.TreeScope]::Descendants,[Windows.Automation.Condition]::TrueCondition) | Where-Object {$_.Current.ClassName -eq 'chatMessages'} | Select-Object -First 1
  if(!$view){break}
  $bounds=$view.Current.BoundingRectangle
  [LarkLinkInput]::Wheel([int]($bounds.Left+$bounds.Width/2),[int]($bounds.Top+$bounds.Height/2),-12000)
  Start-Sleep -Milliseconds 650
 }
}
for($page=0;$page -lt $MaxPages;$page++){
 if([DateTime]::UtcNow -ge $deadline){break}
 $pages++
 $pageChanges=$changed;$pageHits=$cacheHits
 $chat=Get-ChatRoot
 $wrappers=@(Get-Cards $chat)
 [array]::Reverse($wrappers)
 foreach($wrapper in $wrappers){
  if([DateTime]::UtcNow -ge $deadline){break}
  try {
   $text=Get-MessageText $wrapper
   $lines=@($text -split "`n")
   $heading=$lines | Where-Object {$_ -match '^(ĐÃ TÌM THẤY|THÔNG TIN.*TỪ PBH|Thực trạng|SO PBH GỬI)'} | Select-Object -First 1
   if(!$heading){continue}
   $kind=if($heading -match '^SO PBH.*CHUYỂN VỀ'){'return'}elseif($heading -match '^THÔNG TIN'){'result'}elseif($heading -match '^Thực trạng'){'condition'}else{'status'}
   $matches=if($kind -eq 'return'){[regex]::Matches(($text -split 'From LEADER')[0],'SO\.125LVV\.\d{2}\.\d{2}\.\d{6}')}else{[regex]::Matches($heading,'SO\.125LVV\.\d{2}\.\d{2}\.\d{6}')}
   $codes=@($matches | ForEach-Object {$_.Value.ToUpperInvariant()} | Select-Object -Unique)
   if($wanted.Count){$codes=@($codes | Where-Object {$wanted.Contains($_)})}
   if(!$codes.Count){continue}
   $key=Get-Fingerprint ($GroupName+"`n"+$heading+"`n"+$text)
   if(!$seenSources.Add($key)){continue}
   $source=$sources[$key]

   $complete=$source -and $source.url -and $source.PSObject.Properties['applied_so']
   if($complete){foreach($code in $codes){if(!$records.ContainsKey($code) -or $code -notin @($source.applied_so)){$complete=$false;break}}}
   if($complete){
    $cacheHits++
    foreach($code in $codes){
     [void]$parsed.Add($code)
     if($kind -ne 'return'){
      $rank=switch($kind){'result'{3}'status'{2}'condition'{1}default{0}}
      if(!$selectedResults.ContainsKey($code) -or $selectedResults[$code] -lt $rank){$selectedResults[$code]=$rank}
     }
    }
    continue
   }
   $changed++

   if(!$source){
    $source=[pscustomobject]@{key=$key;group=$GroupName;kind=$kind;so=$codes;text=$text;url='';observed_at=$now}
    $sources[$key]=$source
   }
   if(!$source.url -and !$SilentOnly -and $attempted -lt $MaxNewLinks){
    try {$attempted++;$source.url=Get-Link $wrapper $text;$copied++}
    catch{
     if($_.Exception.Message -eq 'LARK_FOCUS_CHANGED'){throw}
     Write-Verbose $_.Exception.Message
     $failed++
    }
   }
   $returnDate=''
   $m=[regex]::Match($heading,'CHUYỂN VỀ SHOP NGÀY\s*(\d{2})/(\d{2})/(\d{4})')
   if($m.Success){$returnDate="$($m.Groups[3].Value)-$($m.Groups[2].Value)-$($m.Groups[1].Value)"}
   foreach($so in $codes){
    [void]$parsed.Add($so)
    $record=$records[$so]
    if(!$record){$record=[pscustomobject]@{so=$so;section=1;sn='';time='';note=''};$records[$so]=$record}
    $record.time=(Get-Date).ToString('yyyy-MM-dd HH:mm')
    if($kind -eq 'return'){
     # Return notifications must never erase repair results or overwrite a later return date.
     if(!$record.PSObject.Properties['return_date'] -or !$record.return_date -or $returnDate -gt $record.return_date){
      $record | Add-Member NoteProperty return_date $returnDate -Force
      if($source.url){$record | Add-Member NoteProperty return_message_url $source.url -Force}
     }
     if($source.url -and $returnDate -eq $record.return_date -and (!$record.PSObject.Properties['return_message_url'] -or !$record.return_message_url)){
      $record | Add-Member NoteProperty return_message_url $source.url -Force
     }
     $record.section=2
     if(!$record.note){$record.note="PBH chuyển về shop ngày $returnDate"}
    }else{
     $rank=switch($kind){'result'{3}'status'{2}'condition'{1}default{0}}
     if($selectedResults.ContainsKey($so) -and $selectedResults[$so] -ge $rank){continue}
     $selectedResults[$so]=$rank

     $oldKind=$record.PSObject.Properties['message_kind']
     $oldRank=if($oldKind){switch($oldKind.Value){'result'{3}'status'{2}'condition'{1}default{0}}}else{0}
     if($oldRank -gt $rank){continue}
     $record | Add-Member NoteProperty message_kind $kind -Force
     $bodyRoot=$wrapper.FindAll([Windows.Automation.TreeScope]::Descendants,[Windows.Automation.Condition]::TrueCondition) | Where-Object {$_.Current.ClassName -eq 'universal-card-root'} | Select-Object -First 1
     $summary=if($bodyRoot){Get-MessageText $bodyRoot}else{$text}
     $summary=(($summary -split '(?m)^@|^From LEADER')[0] -replace '\s+',' ').Trim()
     $record.note=if($summary.Length -gt 180){$summary.Substring(0,180)}else{$summary}
     $record | Add-Member NoteProperty result_text $text -Force
     $record | Add-Member NoteProperty result_source_key $key -Force
     $record | Add-Member NoteProperty message_url ([string]$source.url) -Force
    }
   }
   if($source.url){
    $source | Add-Member NoteProperty applied_so @($codes) -Force
    if(!$source.PSObject.Properties['checked_at']){$source | Add-Member NoteProperty checked_at $now -Force}
   }
  }catch{
   if($_.Exception.Message -eq 'LARK_FOCUS_CHANGED'){throw}
   $failed++
  }
 }
 if(($changed -eq $pageChanges -and $cacheHits -gt $pageHits) -or $SilentOnly -or $page+1 -ge $MaxPages -or [DateTime]::UtcNow -ge $deadline){break}
 # Read older chat cards without keyboard input or approximate screen coordinates.
 $first=$wrappers | Select-Object -First 1
 if(!$first){break}
 Assert-LarkFocus
 $scroll=$null
 if(!$first.TryGetCurrentPattern([Windows.Automation.ScrollItemPattern]::Pattern,[ref]$scroll)){break}
 $scroll.ScrollIntoView()
 Start-Sleep -Milliseconds 650
}
$out=[ordered]@{
 retention_days=$RetentionDays;last_checked_at=$now;last_message_marker="Lark Desktop $now"
 schema_version=3;items=@($records.Values);sources=@($sources.Values)
 diagnostics=[ordered]@{parsed=$parsed.Count;cache_hits=$cacheHits;changed_messages=$changed;copied_links=$copied;failed_links=$failed;pages=$pages;silent=[bool]$SilentOnly}
}
$dir=Split-Path -Parent $CachePath
if($dir -and !(Test-Path -LiteralPath $dir)){[void](New-Item -ItemType Directory -Path $dir -Force)}
$temp=$CachePath+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
[IO.File]::WriteAllText($temp,($out|ConvertTo-Json -Depth 10),[Text.UTF8Encoding]::new($false))
if(Test-Path -LiteralPath $CachePath){[IO.File]::Replace($temp,$CachePath,[Management.Automation.Language.NullString]::Value)}else{[IO.File]::Move($temp,$CachePath)}
Write-Output "LARK_DESKTOP_OK | parsed=$($parsed.Count) | cached=$cacheHits | changed=$changed | links=$copied | link_errors=$failed | total_cache=$($records.Count)"

}finally{
 if($savedClipboard){try{[Windows.Forms.Clipboard]::SetDataObject($savedClipboard,$true)}catch{}}
 if($owned){$guard.ReleaseMutex()}
 $guard.Dispose()
}
