param([string]$Build="",[string]$Output="",[int]$Seconds=602,[int]$Preset=2,[int]$Cap=120,[string]$Route="tour",[int]$Mode=0)
$ErrorActionPreference="Stop"
$Root=Split-Path -Parent $PSScriptRoot
if(-not $Build){$Build=Join-Path $Root "dist/Ornithopter"}
if(-not $Output){$Output=Join-Path $Root "artifacts/flight2"}
New-Item -ItemType Directory -Path $Output -Force | Out-Null
$Output=(Resolve-Path $Output).Path
$Build=(Resolve-Path $Build).Path
$Prefix=Join-Path $Output "flight-$Route-$Seconds-p$Preset"
$Log=$Prefix+".log"
$Exe=Join-Path $Build "Ornithopter.exe"
$Options="--position 24000,24000 --resolution 1280x720 --audio-driver Dummy --log-file `"$Log`" -- --test --render-size 2560x1440 --measure $Seconds --cap $Cap --mode $Mode --route $Route --preset $Preset --alt 380"
$p=Start-Process -FilePath $Exe -WorkingDirectory $Build -ArgumentList $Options -WindowStyle Hidden -PassThru
$Samples=[System.Collections.Generic.List[object]]::new()
$clock=[System.Diagnostics.Stopwatch]::StartNew()
while(-not $p.WaitForExit(2000)) {
    $p.Refresh()
    if($p.HasExited){break}
    $Samples.Add([pscustomobject]@{
        elapsed_s=[math]::Round($clock.Elapsed.TotalSeconds,2)
        resident_mib=[math]::Round($p.WorkingSet64/1MB,2)
        private_mib=[math]::Round($p.PrivateMemorySize64/1MB,2)
        cpu_s=[math]::Round($p.TotalProcessorTime.TotalSeconds,2)
    })
}
$Samples | Export-Csv -LiteralPath ($Prefix+".csv") -NoTypeInformation -Encoding UTF8
$Content=Get-Content -LiteralPath $Log -Raw -Encoding UTF8
$Match=[regex]::Match($Content,'(?m)^METRICS (\{[^\r\n]+\})')
if($p.ExitCode -ne 0 -or -not $Match.Success -or $Content -match '(?m)^(ERROR|SCRIPT ERROR|WARNING):') {Get-Content -LiteralPath $Log -Tail 7;throw "Flight test failed $Log"}
$Metrics=$Match.Groups[1].Value | ConvertFrom-Json
$Metrics | Add-Member -NotePropertyName peak_resident_mib -NotePropertyValue ($Samples.resident_mib|Measure-Object -Maximum).Maximum
$Metrics | Add-Member -NotePropertyName peak_private_mib -NotePropertyValue ($Samples.private_mib|Measure-Object -Maximum).Maximum
$Metrics | ConvertTo-Json | Set-Content -LiteralPath ($Prefix+".json") -Encoding UTF8
$Metrics | ConvertTo-Json -Compress
if($Metrics.dead) { throw "Aircraft lost during measurement" }
if($Route -ceq "school") {
    # Graduation ends this scenario. Seconds is its deadline, not a minimum runtime.
    if($Metrics.path -cne "school" -or $Metrics.victory -ne $true) { throw "Aerobatic school not completed within the time limit" }
} elseif($Metrics.real_seconds -lt ($Seconds-.01)) {
    throw "Stopped before the requested duration"
}
