[CmdletBinding()]
param([Parameter(Mandatory)][ValidatePattern('^[A-Za-z]$')][string]$DriveLetter, [switch]$StopKindleFramework)
$ErrorActionPreference='Stop'
$root="${DriveLetter}:\"
$v=Get-Volume -DriveLetter $DriveLetter
if($v.FileSystemLabel -ne 'Kindle' -or $v.FileSystem -ne 'FAT32' -or (Test-Path -LiteralPath (Join-Path $root 'veradroid\state\install.incomplete'))){throw 'Expected an idle Kindle USB volume with no pending install.'}
$files=@(
 @{Name='settings.sh'; Old='d2f4a2232f97b029ea4942126fbba8f7e1b45585fdcc5c541f26271356bfdd8a'; New='23fe64381055491ad42f285822a6584d88bdfad22e549df219328914ca7982e1'},
 @{Name='appprof.sh'; Old='461b2b58cdf4f7796ed39438f63332066a95e674486d4f6c529fac5cd7eea7b0'; New='de2dea9212f76a4ce0907f399da0513daf40b639938172c95903aaf51e2f7e8b'}
)
$d=Join-Path $root 'veradroid\boot\lib'
function Get-Sha256($p){(Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash}
foreach($f in $files){
 $f.Source=Join-Path $PSScriptRoot $f.Name
 $f.Dest=Join-Path $d $f.Name
 $old=Get-Sha256 $f.Dest
 if((Get-Sha256 $f.Source) -ne $f.New -or ($old -ne $f.Old -and $old -ne $f.New)){throw "Unexpected file: $($f.Name)"}
 $f.Replace=($old -ne $f.New)
}
try {
 foreach($f in $files){
  if(!$f.Replace){continue}
  $f.Stage="$($f.Dest).$([Guid]::NewGuid().ToString('N')).part"
  $bytes=[IO.File]::ReadAllBytes($f.Source)
  $stream=[IO.File]::Open($f.Stage,'CreateNew','Write','None')
  try{$stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)}finally{$stream.Dispose()}
  if((Get-Sha256 $f.Stage) -ne $f.New){throw "Copy verification failed: $($f.Name)"}
 }
 foreach($f in $files){
  if(!$f.Replace){continue}
  if((Get-Sha256 $f.Dest) -ne $f.Old){throw "File changed before update: $($f.Name)"}
  [IO.File]::Move($f.Stage,$f.Dest,$true)
  if((Get-Sha256 $f.Dest) -ne $f.New){throw "Installed file verification failed: $($f.Name)"}
 }
 if($StopKindleFramework){
  $profile=Join-Path $root 'veradroid\state\stock-ui.txt'
  $part="$profile.$([Guid]::NewGuid().ToString('N')).part"
  try{
   $bytes=[Text.Encoding]::ASCII.GetBytes('stop'+[char]10)
   $stream=[IO.File]::Open($part,'CreateNew','Write','None')
   try{$stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)}finally{$stream.Dispose()}
   [IO.File]::Move($part,$profile,$true)
   if((Get-Content -Raw -LiteralPath $profile).Trim() -cne 'stop'){throw 'Stock UI profile verification failed.'}
  }finally{if(Test-Path -LiteralPath $part){Remove-Item -LiteralPath $part}}
 }
 Write-Output 'Verified the refresh update. Safely eject and relaunch Android.'
} finally {
 foreach($f in $files){if($f.Stage -and (Test-Path -LiteralPath $f.Stage)){Remove-Item -LiteralPath $f.Stage}}
}
