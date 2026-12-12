[CmdletBinding(SupportsShouldProcess)]
param(
  [Parameter(Mandatory)][ValidatePattern('^[A-Za-z]$')][string]$DriveLetter,
  [ValidatePattern('^[A-Za-z0-9._-]+$')][string]$Distro='Ubuntu'
)
$ErrorActionPreference='Stop'
$root = "${DriveLetter}:\"
$device = Get-Volume -DriveLetter $DriveLetter
if($device.FileSystemLabel -ne 'Kindle' -or $device.FileSystem -ne 'FAT32'){throw 'Select the mounted Kindle USB drive.'}
$p=Join-Path $root 'veradroid-sys.img'
$s=Join-Path $root 'veradroid\state\display-refresh.txt'
$m=Join-Path $root 'veradroid\boot\lib\settings.sh'
if(!(Test-Path -LiteralPath $p -PathType Leaf) -or !(Test-Path -LiteralPath $m -PathType Leaf) -or
   (Test-Path -LiteralPath (Join-Path $root 'veradroid\state\install.incomplete'))){throw 'Expected a working, fully exited Preview 13 R1 install.'}
$l=(Get-Item -LiteralPath $p).Length
if($l -lt 100MB -or $device.SizeRemaining -lt ($l+32MB)){throw 'The Kindle needs free space for a verified scratch copy.'}
if(!$PSCmdlet.ShouldProcess($p,'Update only VeraHome and VeraIME English UI in the existing Android image')){return}
$work=Join-Path $env:TEMP ('ooonana-pw4-ui-'+[Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $work | Out-Null
$stage=Join-Path $root ('.ooonana-ui-'+[Guid]::NewGuid().ToString('N')+'.part')
function Get-Sha256($path){(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash}
function MaybeH($path){if(Test-Path -LiteralPath $path -PathType Leaf){Get-Sha256 $path}else{'absent'}}
function Linux($path){
 if($path -notmatch '^[A-Za-z]:\\'){throw 'Only absolute local drive paths are supported.'}
 "/mnt/"+$path.Substring(0,1).ToLowerInvariant()+"/"+$path.Substring(3).Replace('\','/')
}
$profile=MaybeH $s; $settings=Get-Sha256 $m
$original=Get-Sha256 $p
try{
 $img=Join-Path $work 'work.img'
 Copy-Item -LiteralPath $p -Destination $img
 if((Get-Sha256 $img) -ne $original){throw 'The Kindle image changed while it was being copied.'}
 foreach($file in 'patch-image.sh','VeraHome.apk','VeraIME.apk'){Copy-Item -LiteralPath (Join-Path $PSScriptRoot $file) -Destination $work}
 & wsl.exe -d $Distro -u root -- bash (Linux (Join-Path $work 'patch-image.sh')) (Linux $img) (Linux (Join-Path $work 'VeraHome.apk')) (Linux (Join-Path $work 'VeraIME.apk'))
 if($LASTEXITCODE){throw 'Scratch image verification failed; no Kindle image was replaced.'}
 $updated=Get-Sha256 $img
 Copy-Item -LiteralPath $img -Destination $stage
 $stream=[IO.File]::Open($stage,'Open','ReadWrite','Read')
 try{$stream.Flush($true)}finally{$stream.Dispose()}
 if((Get-Sha256 $stage) -ne $updated -or (Get-Sha256 $p) -ne $original -or (MaybeH $s) -ne $profile -or (Get-Sha256 $m) -ne $settings){
   throw 'Copy verification failed or the device changed; live image was not replaced.'
 }
 [IO.File]::Move($stage,$p,$true)
 if((Get-Sha256 $p) -ne $updated -or (MaybeH $s) -ne $profile -or (Get-Sha256 $m) -ne $settings){throw 'Post-update verification failed.'}
 Write-Output 'English UI updated. Safely eject the Kindle and start Android normally.'
} finally {
 if(Test-Path -LiteralPath $stage){Remove-Item -LiteralPath $stage}
 foreach($file in 'work.img','patch-image.sh','VeraHome.apk','VeraIME.apk'){ $f=Join-Path $work $file; if(Test-Path -LiteralPath $f){Remove-Item -LiteralPath $f} }
 if(Test-Path -LiteralPath $work){Remove-Item -LiteralPath $work}
}
