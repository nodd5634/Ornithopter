[CmdletBinding()]
param([string]$Godot='', [switch]$SkipTests)

$ErrorActionPreference='Stop'
$Root=Split-Path -Parent $PSScriptRoot
if(-not $Godot){$Godot=Join-Path $Root '.tools/godot/Godot_v4.6.3-stable_win64_console.exe'}
$Godot=(Resolve-Path -LiteralPath $Godot).Path
$Game=Join-Path $Root 'game'
$Build=Join-Path $Root 'dist/Ornithopter'
$Logs=Join-Path $Root 'artifacts/build'
New-Item -ItemType Directory -Path $Build,$Logs -Force | Out-Null
function Invoke-Engine([string[]]$Options,[string]$LogName){
    $Log=Join-Path $Logs $LogName
    & $Godot @Options *> $Log
    if($LASTEXITCODE -ne 0 -or (Get-Content -LiteralPath $Log -Raw) -match '(?m)^(ERROR:|SCRIPT ERROR:|SHADER ERROR:)'){
        throw "Godot failed; inspect $Log"
    }
}
Invoke-Engine -Options @('--headless','--path',$Game,'--import') -LogName 'import.log'
if(-not $SkipTests){& (Join-Path $PSScriptRoot 'verify.ps1') -Godot $Godot -Results (Join-Path $Root 'artifacts/current/checks')}
$Zip=Join-Path $Root 'dist/PROJECT_ORNITHOPTER_Windows.zip'
if(Test-Path -LiteralPath $Zip){
    $Hash=(Get-FileHash -LiteralPath $Zip).Hash.ToLowerInvariant()
    $Previous=Join-Path $Root 'artifacts/previous'
    New-Item -ItemType Directory -Path $Previous -Force | Out-Null
    $Backup=Join-Path $Previous ("Ornithopter-$($Hash.Substring(0,12)).zip")
    if(-not (Test-Path -LiteralPath $Backup)){Copy-Item -LiteralPath $Zip -Destination $Backup}
}
Invoke-Engine -Options @('--headless','--path',$Game,'--export-release','Windows Desktop',(Join-Path $Build 'Ornithopter.exe')) -LogName 'export.log'
& (Join-Path $PSScriptRoot 'package_windows.ps1') -Build $Build -Dest (Join-Path $Root 'dist')
& (Join-Path $PSScriptRoot 'shortcut.ps1')
