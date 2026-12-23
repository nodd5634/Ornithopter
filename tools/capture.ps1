[CmdletBinding()]
param([string]$Godot = '', [Parameter(Mandatory)][string]$Output, [string]$Only = '', [string]$RenderSize = '2560x1440', [int]$Jobs = 3)

# Before/after comparison shots from the source project. Same seed views for every build.
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$Game = Join-Path $Root 'game'
if (-not $Godot) { $Godot = Join-Path $Root '.tools/godot/Godot_v4.6.3-stable_win64_console.exe' }
New-Item -Path $Output -ItemType Directory -Force | Out-Null
$Output = (Resolve-Path $Output).Path
$Views = @(
    @('menu',     5, 37,  ''),
    @('ground',   1, 40,  '--pad'),
    @('unfold',   1, 160, '--pad'),
    @('hover',    0, 60,  '--camera 0 --alt 40 --clean'),
    @('hoverlow', 0, 120, '--camera 0 --alt 14 --clean'),
    @('fast',     0, 120, '--route pass --alt 120 --clean'),
    @('canyon',   3, 120, ''),
    @('maneuver', 0, 106, '--route bank --alt 262 --clean'),
    @('cockpit',  0, 99,  '--camera 1 --route bank --alt 310'),
    @('sunset',   0, 60,  '--alt 160 --hour 18.6 --clean'),
    @('golden',   0, 60,  '--alt 160 --hour 17.2 --clean'),
    @('dusk',     0, 60,  '--alt 160 --hour 18.25 --clean'),
    @('night',    0, 60,  '--alt 160 --hour 0.5 --clean'),
    @('noon',     0, 60,  '--alt 160 --hour 12 --clean'),
    @('dawn',     0, 60,  '--alt 160 --hour 5.75 --clean --heading 180'),
    @('storm',    0, 90,  '--alt 140 --storm 0.9'),
    @('combat',   2, 63,  '--fire --weapon 3 --shield'),
    @('damage',   0, 60,  '--alt 120 --health 22'),
    @('setflight', 5, 14, '--page setup --tab 1'),
    @('filmwing', 0, 750, '--camera 3 --alt 45 --route tour'),
    @('filmlow',  0, 1260, '--camera 3 --alt 45'),
    @('ui_home',  5, 37, ''),
    @('ui_set0',  5, 14, '--page setup --tab 0'),
    @('ui_set1',  5, 14, '--page setup --tab 1'),
    @('ui_set2',  5, 14, '--page setup --tab 2'),
    @('ui_set3',  5, 14, '--page setup --tab 3'),
    @('ui_guide', 5, 14, '--page guide'),
    @('ui_result', 0, 30, '--alt 160 --page result --parts 0:0.1,1:0.4,4:0.62,5:0.05'),
    @('ui_pause', 0, 30, '--alt 160 --page pause'),
    @('ui_map',   0, 30, '--alt 160 --page map'),
    @('ui_confirm', 5, 14, '--page confirm'),
    @('worm1',    0, 60,  '--alt 90 --clean --worm 1.6'),
    @('worm2',    0, 160, '--alt 90 --clean --worm 3.0'),
    @('worm3',    0, 100,  '--alt 90 --clean --worm 6.3'),
    @('worm4',    0, 60,  '--alt 90 --clean --worm 10.5'),
    @('blur',     0, 90,  '--alt 60 --clean --close'),
    @('takeoff',  0, 70,  '--alt 5 --clean'),
    @('partdmg',  0, 150, '--alt 160 --health 40 --parts 0:0.1,1:0.4')
)
$Running = @()
function Complete-Shot($job) {
    $job.Proc.WaitForExit()
    $ok = (Test-Path -LiteralPath $job.Shot) -and $job.Proc.ExitCode -eq 0
    $errors = if (Test-Path $job.Log) { (Select-String -LiteralPath $job.Log -Pattern '^(SCRIPT ERROR|ERROR|SHADER ERROR):' | Measure-Object).Count } else { -1 }
    Write-Output ("{0,-9} mode={1} frame={2} ok={3} errors={4}" -f $job.Name, $job.Mode, $job.Frame, $ok, $errors)
}
# Fixed-step capture, so sharing the GPU changes only how long a shot takes.
foreach ($view in $Views) {
    $name, $mode, $frame, $extra = $view
    if ($Only -and $name -notin ($Only -split ',')) { continue }
    while (@($Running | Where-Object { -not $_.Proc.HasExited }).Count -ge $Jobs) { Start-Sleep -Milliseconds 150 }
    $shot = Join-Path $Output "$name.png"
    $log = Join-Path $Output "$name.log"
    Remove-Item -LiteralPath $shot -ErrorAction SilentlyContinue
    $cmd = "--path `"$Game`" --resolution 1280x720 --position 24000,24000 --audio-driver Dummy --fixed-fps 60 --quit-after $($frame+480) --log-file `"$log`" -- --render-size $RenderSize --mode $mode --shot `"$shot`" --frame $frame $extra"
    $proc = Start-Process -FilePath $Godot -ArgumentList $cmd -WindowStyle Hidden -PassThru
    $null = $proc.Handle
    $Running += @{Name=$name; Mode=$mode; Frame=$frame; Shot=$shot; Log=$log; Proc=$proc}
}
foreach ($job in $Running) { Complete-Shot $job }
