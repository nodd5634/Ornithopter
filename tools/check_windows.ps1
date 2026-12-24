[CmdletBinding()]
param([string]$Build = '', [string]$Output = '')

$ErrorActionPreference='Stop'
$Root=Split-Path -Parent $PSScriptRoot
if(-not $Build){$Build=Join-Path $Root 'dist/Ornithopter'}
if(-not $Output){$Output=Join-Path $Root 'artifacts/flight2/screens'}
$Exe=Join-Path $Build 'Ornithopter.exe'
$Data=Join-Path $Build 'Ornithopter.pck'
if(-not (Test-Path -LiteralPath $Data)){throw "Missing PCK: $Data"}
New-Item -Path $Output -ItemType Directory -Force | Out-Null
$Output=(Resolve-Path $Output).Path
$Views=@(
    @('menu',5,37,''),
    @('hover',0,36,'--camera 2 --alt 80 --clean'),
    @('takeoff',1,55,''),
    @('combat',2,63,'--fire --weapon 3 --shield'),
    @('survival',3,32,''),
    @('cinema',4,58,''),
    @('school',6,226,'--route school'),
    @('bank',0,106,'--route bank --alt 262 --clean'),
    @('fold',0,121,'--route dive --camera 2 --alt 310 --clean'),
    @('cockpit',0,99,'--camera 1 --route bank --alt 310'),
    @('handbook',5,14,'--page guide --tab 0'),
    @('hangar',0,121,'--pad --page hangar --slot 4'),
    @('damage',7,52,'--damage 3,4 --page status --slot 4'),
    @('physics',7,52,'--damage 1,4 --telemetry'),
    @('bay',0,25,'--aux --camera 5 --clean'),
    @('shield',0,52,'--shield --camera 4'),
    @('controls',5,27,'--page setup --tab 1'),
    @('rescue-map',0,31,'--page map'),
    @('rescue',0,195,'--rescue 0 --hoist 16 --camera 4'),
    @('winch',0,175,'--rescue 0 --hoist 16'),
    @('jack',0,143,'--pad --jack --camera 4'),
    @('jam',7,82,'--fold --jam 0 --telemetry'),
    @('damage-direction',2,355,'--camera 0'),
    @('approach',0,44,'--pos 0,0,-31 --agl 13 --heading 180 --slide 35 --hour 13'),
    @('skids',0,57,'--pad --camera 2 --orbit -36,33 --pos -5,0,-50 --agl 2.304 --slide 19 --clean --hour 14')
)
foreach ($view in $Views) {
    $name,$mode,$frame,$extra=$view
    $shot=Join-Path $Output "$name.png"
    $log=Join-Path $Output "$name.log"
    $cmd="--resolution 1280x720 --position 24000,24000 --audio-driver Dummy --fixed-fps 60 --quit-after $($frame+480) --log-file `"$log`" -- --render-size 2560x1440 --mode $mode --shot `"$shot`" --frame $frame $extra"
    $proc=Start-Process -FilePath $Exe -WorkingDirectory $Build -ArgumentList $cmd -WindowStyle Hidden -PassThru -Wait
    $content=Get-Content -LiteralPath $log -Raw -Encoding UTF8
    if ($proc.ExitCode -ne 0 -or $content -notmatch 'SCREEN 0 \(2560, 1440\)' -or $content -match '(?m)^(ERROR:|SCRIPT ERROR:|SHADER ERROR:|WARNING:)') {
        throw "Check failed on $name, inspect $log"
    }
    if ((Get-Item -LiteralPath $shot).Length -lt 120000) { throw "Review empty shot $shot" }
    Write-Output "PASS $name $mode 2560x1440"
}
