$ErrorActionPreference='Stop'
$path=(Join-Path $PSScriptRoot '..\sep_intake_helper.ps1')
$tokens=$null;$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$errors)
if($errors.Count){throw ($errors | Out-String)}
$names=@('Normalize-Text','Parse-VnDateSafe','Test-IsAppleProduct','Test-IsLaptopProduct','Test-IsServiceProduct','Select-IntakePurchase','Get-IntakeSlaDays','Get-IntakeAppointment','Get-IntakeAppearance','Score-Purchases')
foreach($f in $ast.FindAll({param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst]},$true)){
 if($f.Name -in $names){Invoke-Expression $f.Extent.Text}
}
function Assert($condition,[string]$message){if(-not $condition){throw $message}}
$service=[pscustomobject]@{billCode='SP.125LVV.26.02.000626';imei='SPF5X7CRE';productName='22TR5_25TR_BẢO HÀNH 1 ĐỔI 1 VIP - 12 THÁNG - LAPTOP';date='06/02/2026';score=0}
$device=[pscustomobject]@{billCode=$service.billCode;imei=$service.imei;productName='LAPTOP LENOVO LOQ 15IAX9E 83LK0079VN';date=$service.date;score=0}
$scored=Score-Purchases -items @($service,$device) -sn 'SPF5X7CRE' -bill '' -prod ''
Assert ($scored[0].productName -eq $device.productName) 'Service outranked physical device'
$chosen=Select-IntakePurchase -items $scored -sn 'SPF5X7CRE' -bill '' -prod ''
Assert ($chosen.productName -eq $device.productName) 'Wrong device for shared SN'
Assert ($null -eq (Select-IntakePurchase @($service) 'SPF5X7CRE' '' '')) 'Service-only accepted'
Assert ($null -eq (Select-IntakePurchase @($device) 'WRONG-SN' '' '')) 'Wrong SN accepted'
Assert ($null -eq (Select-IntakePurchase @($device) '' '' '')) 'Phone-only auto selection'
$other=[pscustomobject]@{billCode='SP.OTHER';imei='SPF5X7CRE';productName='LAPTOP ASUS VIVOBOOK';date=$service.date;score=0}
Assert ($null -eq (Select-IntakePurchase @($device,$other) 'SPF5X7CRE' '' '')) 'Ambiguous SN accepted'
Assert ((Select-IntakePurchase @($device,$other) 'SPF5X7CRE' $device.billCode '').productName -eq $device.productName) 'Invoice disambiguation'
Assert (Test-IsLaptopProduct $device.productName) 'Laptop not detected'
Assert (Test-IsLaptopProduct 'MACBOOK AIR M4') 'MacBook not detected'
foreach($name in @('TAI NGHE SHOKZ OPENRUN','IPHONE 16 PRO','SẠC CHO LAPTOP LENOVO','CHUỘT LOGITECH CHO LAPTOP',$service.productName)){
 Assert (-not (Test-IsLaptopProduct $name)) "False laptop $name"
}
Assert (Test-IsAppleProduct 'MACBOOK AIR M4') 'Apple not detected'
Assert (-not (Test-IsAppleProduct $device.productName)) 'Lenovo detected as Apple'
$text=Get-IntakeAppearance 'máy trầy nhẹ'
Assert ($text.StartsWith('máy trầy nhẹ. ')) 'Appearance erased'
Assert ((Get-IntakeAppearance $text) -eq $text) 'Duplicate appearance disclaimer'
$services=@('Bảo hành','Sửa chữa dịch vụ','Bảo hành hãng','Bảo hành 1 đổi 1','Bảo hành RV-RN','Bảo hành dịch vụ','Bảo hành RV-RN (chưa rơi)','Thẩm định')
foreach($svc in $services){
 $short=$svc -in @('Bảo hành 1 đổi 1','Bảo hành RV-RN (chưa rơi)','Thẩm định')
 $expected=if($short){'06/01/2027 17:09'}else{'15/01/2027 17:09'}
 $date=Get-IntakeAppointment ([datetime]'2026-12-27T17:09:00') $svc
 Assert ($date.ToString('dd/MM/yyyy HH:mm') -eq $expected) "Wrong appointment $svc $date"
}
Assert ((Get-IntakeAppointment ([datetime]'2026-12-26T17:09:00') 'Bảo hành hãng').ToString('dd/MM/yyyy') -eq '15/01/2027') 'Holiday/weekend mismatch'
Write-Output 'PASS PS syntax, physical/service selection, ambiguity, Apple/Laptop, preserved appearance, all 8 SLA windows with holiday/weekend and time'
