param([string]$Build="",[string]$Dest="")
$ErrorActionPreference="Stop"
$Root=Split-Path -Parent $PSScriptRoot
if(-not $Build){$Build=Join-Path $Root ".work/r3/build/Ornithopter"}
if(-not $Dest){$Dest=Join-Path $Root "dist"}
$Publish=Join-Path $Dest "Ornithopter"
New-Item -ItemType Directory -Force -Path $Publish,(Join-Path $Publish "licenses") | Out-Null
foreach ($Name in @("Ornithopter.exe","Ornithopter.pck")){
    $Src=Join-Path $Build $Name
    $Out=Join-Path $Publish $Name
    if([IO.Path]::GetFullPath($Src) -ne [IO.Path]::GetFullPath($Out)){Copy-Item -LiteralPath $Src -Destination $Out -Force}
    if((Get-FileHash $Src).Hash -ne (Get-FileHash $Out).Hash){throw "Copy mismatch"}
}
Copy-Item -LiteralPath (Join-Path $Root "game/flight.cfg") -Destination $Publish -Force
Copy-Item -LiteralPath (Join-Path $Root "docs/실행안내.txt") -Destination $Publish -Force
Get-ChildItem (Join-Path $Root 'licenses') -File -Filter *.txt | Copy-Item -Destination (Join-Path $Publish 'licenses') -Force
$Source=(Resolve-Path $Publish).Path
$Zip=Join-Path (Resolve-Path $Dest).Path "PROJECT_ORNITHOPTER_Windows.zip"
Add-Type -AssemblyName System.IO.Compression.FileSystem
$Files=@("Ornithopter.exe","Ornithopter.pck","flight.cfg","실행안내.txt")
$Files+=@(Get-ChildItem (Join-Path $Root 'licenses') -File -Filter *.txt | ForEach-Object {"licenses/"+$_.Name})
if($Files.Count -lt 10){throw "License files missing"}
$Stream=[IO.File]::Open($Zip,[IO.FileMode]::Create)
$Archive=[IO.Compression.ZipArchive]::new($Stream,[IO.Compression.ZipArchiveMode]::Create,$false,[Text.Encoding]::UTF8)
try {
    foreach($Name in $Files){
        $null=[IO.Compression.ZipFileExtensions]::CreateEntryFromFile($Archive,(Join-Path $Source $Name),("Ornithopter/"+$Name),[IO.Compression.CompressionLevel]::Optimal)
    }
} finally { $Archive.Dispose(); $Stream.Dispose() }
$Test=Join-Path $Root (".work/verify-"+[Guid]::NewGuid().ToString('N'))
[IO.Compression.ZipFile]::ExtractToDirectory($Zip,$Test,[Text.Encoding]::UTF8)
$Check=Join-Path $Test 'Ornithopter'
$Hashes=@((Get-FileHash -LiteralPath $Zip).Hash.ToLowerInvariant()+"  PROJECT_ORNITHOPTER_Windows.zip")
foreach($Name in $Files){
    $Hash=(Get-FileHash -LiteralPath (Join-Path $Check $Name)).Hash
    if($Hash -ne (Get-FileHash -LiteralPath (Join-Path $Source $Name)).Hash){throw "Bad entry $Name"}
    $Hashes+=$Hash.ToLowerInvariant()+"  Ornithopter/"+$Name
}
[IO.File]::WriteAllLines((Join-Path (Resolve-Path $Dest).Path 'SHA256SUMS.txt'),[string[]]$Hashes,[Text.UTF8Encoding]::new($false))
Write-Output ("Verified "+$Files.Count+" files")
Write-Output $Hashes[0]
Write-Output $Check
