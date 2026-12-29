param(
 [Parameter(Mandatory=$true)][AllowEmptyCollection()][object[]]$Orders,
 [Parameter(Mandatory=$true)][string[]]$CachePaths
)
$ErrorActionPreference='Stop'
function Get-LarkProperty($Object,[string]$Name){
 if($null -eq $Object){return $null}
 $property=$Object.PSObject.Properties[$Name]
 if($property){return $property.Value}
 return $null
}
function Test-LarkMessageUrl([string]$Value){
 $uri=$null
 return ([Uri]::TryCreate($Value,[UriKind]::Absolute,[ref]$uri) -and $uri.Scheme -eq 'https' -and $uri.Host -eq 'applink.larksuite.com' -and $uri.AbsolutePath -eq '/client/message/link/open' -and $uri.Query -match '(?:^\?|&)token=[^&]+')
}
$lookup=@{}
foreach($file in $CachePaths){
 if(!(Test-Path -LiteralPath $file)){continue}
 $cache=Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json
 foreach($item in $cache.items){
  if(!$item.so){continue}
  $key=$item.so.ToUpperInvariant()
  if(!$lookup.ContainsKey($key)){$lookup[$key]=New-Object 'System.Collections.Generic.List[object]'}
  $lookup[$key].Add($item)
 }
}
foreach($order in $Orders){
 if(!$order.so){continue}
 $items=$lookup[$order.so.ToUpperInvariant()]
 if(!$items){continue}
 foreach($pair in @(@('message_url','lark_result_url'),@('return_message_url','lark_return_url'))){
  $url=$items | ForEach-Object {Get-LarkProperty $_ $pair[0]} | Where-Object {$_ -and (Test-LarkMessageUrl $_)} | Select-Object -First 1
  if($url){$order | Add-Member NoteProperty $pair[1] ([string]$url) -Force}
 }
 $result=$items | ForEach-Object {Get-LarkProperty $_ 'result_text'} | Where-Object {![string]::IsNullOrWhiteSpace($_)} | Select-Object -First 1
 if($result){$order | Add-Member NoteProperty lark_result_text ([string]$result) -Force}
}
return $Orders
