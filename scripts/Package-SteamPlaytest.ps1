<#
Builds the game and packs it for a friend, to play together over Steam's test app ID.
  powershell -ExecutionPolicy Bypass -File scripts/Package-SteamPlaytest.ps1
The ZIP ends up in build/steam-playtest. Close the Godot editor first.
#>
[CmdletBinding()]
param(
    [string] $Godot = "$HOME\Desktop\Godot_v4.7.2-stable_win64.exe"
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$out = Join-Path $repo 'build\steam-playtest'
$game = Join-Path $out 'Balkan Urban Legends'
$exe = Join-Path $game 'Balkan Urban Legends.exe'
$zip = Join-Path $out 'Steam-Playtest.zip'
New-Item -ItemType Directory -Path $game -Force | Out-Null

$started = Get-Date
$export = Start-Process -FilePath $Godot -PassThru -Wait -WindowStyle Hidden `
    -ArgumentList "--headless --path `"$repo`" --export-release Windows `"$exe`"" `
    -RedirectStandardOutput "$out\export.log" -RedirectStandardError "$out\export-errors.log"
if ($export.ExitCode -ne 0) { throw "The export failed. See $out\export-errors.log" }

# Steam reads the app ID from this file. The number itself is set in steam_rooms.gd.
$rooms = Get-Content -LiteralPath "$repo\Multiplayer\steam_rooms.gd" -Raw
if ($rooms -notmatch 'const APP_ID := (\d+)') { throw 'No APP_ID in steam_rooms.gd.' }
[IO.File]::WriteAllText("$game\steam_appid.txt", $Matches[1])

foreach ($file in 'Balkan Urban Legends.exe', 'Balkan Urban Legends.pck', 'steam_api64.dll',
    'libgodotsteam.windows.template_release.x86_64.dll', 'libterrain.windows.release.x86_64.dll') {
    $built = Get-Item -LiteralPath (Join-Path $game $file)
    if ($file -like '*Legends.*' -and $built.LastWriteTime -lt $started) { throw "$file was not rebuilt." }
}

if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip }
Add-Type -AssemblyName System.IO.Compression.FileSystem
[IO.Compression.ZipFile]::CreateFromDirectory($game, $zip, 'Fastest', $true)
Get-Item -LiteralPath $zip
