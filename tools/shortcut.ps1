param([string]$Folder = (Split-Path $PSScriptRoot))
# One-click launcher: a shortcut to the built game, with its own icon and working folder.
$ErrorActionPreference = 'Stop'
$Game = Join-Path (Split-Path $PSScriptRoot) 'dist\Ornithopter'
$Exe = Join-Path $Game 'Ornithopter.exe'
if (-not (Test-Path -LiteralPath $Exe)) { throw "Build the game first: $Exe" }
$Name = -join ([char[]](0xC624,0xB2C8,0xC19D,0xD130))
$Path = Join-Path $Folder "$Name.lnk"
$Link = (New-Object -ComObject WScript.Shell).CreateShortcut($Path)
$Link.TargetPath = $Exe
$Link.WorkingDirectory = $Game
$Link.IconLocation = "$Exe,0"
$Link.Description = 'PROJECT ORNITHOPTER'
$Link.Save()
$Path
