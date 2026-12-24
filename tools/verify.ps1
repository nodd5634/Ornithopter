[CmdletBinding()]
param(
    [string]$Godot = "",
    [string]$Results = ""
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
$Game = Join-Path $Root "game"
if (-not $Godot) {
    $Godot = Join-Path $Root ".tools/godot/Godot_v4.6.3-stable_win64_console.exe"
}
if (-not $Results) {
    $Results = Join-Path $Root "artifacts/flight2/checks"
}
New-Item -ItemType Directory -Path $Results -Force | Out-Null
$Results = (Resolve-Path -LiteralPath $Results).Path
if (-not (Test-Path -LiteralPath $Godot)) { throw "Supply Godot 4.6.3 with -Godot <absolute path>" }
$Tests = @(
    @{Name="physics"},
    @{Name="environment"},
    @{Name="unified"},
    @{Name="atmosphere"},
    @{Name="assist"},
    @{Name="audio_damage"},
    @{Name="camera"},
    @{Name="collision"},
    @{Name="damage"},
    @{Name="downwash"},
    @{Name="effects"},
    @{Name="response"},
    @{Name="spectacle"},
    @{Name="terrain_rocks"},
    @{Name="imprints"},
    @{Name="path_guard"},
    @{Name="allocation"},
    @{Name="control_limits"; Args=@((Join-Path $Results "control_limits.csv"))},
    @{Name="systems"},
    @{Name="drivetrain"},
    @{Name="input"},
    @{Name="input"; Args=@("--read"); Out="input-restart"},
    @{Name="aerobatics"},
    @{Name="school"},
    @{Name="menu_navigation"},
    @{Name="combat"},
    @{Name="hit_volumes"},
    @{Name="modes"},
    @{Name="rescue"},
    @{Name="handling_envelope"; Args=@((Join-Path $Results "handling.csv"))},
    @{Name="endurance"},
    @{Name="cockpit_flow"; Args=@("--test"); Render=$true}
)
$Score = 0
$Possible = 0
$Failed = 0
$Report = @()
foreach($test in $Tests) {
    $Label = if ($test.Out) { $test.Out } else { $test.Name }
    $Dest = Join-Path $Results "$Label.log"
    $Options = @("--headless","--path",$Game,"--script","res://tests/$($test.Name).gd")
    if ($test.Render) { $Options = @("--path",$Game,"--position","24000,24000","--audio-driver","Dummy","--fixed-fps","60","--resolution","1280x720","--quit-after","240","--script","res://tests/$($test.Name).gd") }
    if ($test.Args) { $Options += "--"; $Options += $test.Args }
    & $Godot @Options 2>&1 | Out-File -LiteralPath $Dest -Encoding UTF8
    $Status = $LASTEXITCODE
    $Content = Get-Content -LiteralPath $Dest -Raw -Encoding UTF8
    $Summary = [regex]::Match($Content,'(?m)^([A-Z_]+) (\d+)/(\d+)')
    $Pass = [int]$Summary.Groups[2].Value
    $Count = [int]$Summary.Groups[3].Value
    $Success = $Status -eq 0 -and $Summary.Success -and $Pass -eq $Count -and $Content -notmatch '(?m)^(?:FAIL |SCRIPT ERROR:|ERROR:)'
    $Score += $Pass
    $Possible += $Count
    if (-not $Success) { $Failed++ }
    $Report += [PSCustomObject]@{Suite=$Label; Pass=$Pass; Tests=$Count; OK=$Success}
    Write-Output "$Label  $Pass/$Count  OK=$Success"
}
$Report | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $Results 'report.json') -Encoding UTF8
Write-Output "TOTAL $Score/$Possible"
if ($Failed -gt 0) { throw "$Failed suites had failures. See $Results" }
