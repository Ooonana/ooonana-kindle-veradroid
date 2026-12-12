[CmdletBinding(SupportsShouldProcess)]
param(
 [Parameter(Mandatory)][ValidatePattern('^[A-Za-z]$')][string]$DriveLetter,
 [ValidatePattern('^[A-Za-z0-9._-]+$')][string]$Distro='Ubuntu',
 [switch]$StopKindleFramework
)
$ErrorActionPreference='Stop'
$root="${DriveLetter}:\"
$lib=Join-Path $root 'veradroid\boot\lib'
$v=Get-Volume -DriveLetter $DriveLetter
if($v.FileSystemLabel -ne 'Kindle' -or $v.FileSystem -ne 'FAT32' -or (Test-Path -LiteralPath (Join-Path $root 'veradroid\state\install.incomplete'))){throw 'Expected a mounted Kindle at its regular home screen with no pending install.'}
foreach($line in Get-Content -LiteralPath (Join-Path $PSScriptRoot 'SHA256SUMS')){
 if($line -notmatch '^([a-f0-9]{64})  ((?:android|display)/[A-Za-z0-9_.-]+)$'){throw 'Unexpected checksum entry'}
 $expected=$Matches[1]; $file=Join-Path $PSScriptRoot $Matches[2]
 if((Get-FileHash -LiteralPath $file).Hash -ne $expected){throw "Package checksum mismatch: $file"}
}
$settings=(Get-FileHash -LiteralPath (Join-Path $lib 'settings.sh')).Hash
$appprof=(Get-FileHash -LiteralPath (Join-Path $lib 'appprof.sh')).Hash
if($settings -notin @('d2f4a2232f97b029ea4942126fbba8f7e1b45585fdcc5c541f26271356bfdd8a','23fe64381055491ad42f285822a6584d88bdfad22e549df219328914ca7982e1') -or $appprof -notin @('461b2b58cdf4f7796ed39438f63332066a95e674486d4f6c529fac5cd7eea7b0','de2dea9212f76a4ce0907f399da0513daf40b639938172c95903aaf51e2f7e8b')){throw 'Host baseline differs: expected the existing Mono Quiet installation.'}
if(!$PSCmdlet.ShouldProcess($root,'Update Preview 13 R1 Android apps, locale and Mono Quiet behavior')){return}
& (Join-Path $PSScriptRoot 'android\Install-PW4-English.ps1') -DriveLetter $DriveLetter -Distro $Distro -Confirm:$false
& (Join-Path $PSScriptRoot 'display\Install-MonoQuiet-Apps.ps1') -DriveLetter $DriveLetter -StopKindleFramework:$StopKindleFramework
Write-Output 'Both parts verified. You can safely eject and start Android normally.'
