#Requires -Version 7.0
[CmdletBinding()]
param(
    [string] $Godot,
    [string] $LinuxTemplate
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
if (-not $Godot) {
    $editor = Get-Command godot.exe -ErrorAction SilentlyContinue
    $Godot = if ($editor) { $editor.Source } else {
        Join-Path ([Environment]::GetFolderPath('Desktop')) 'Godot_v4.7.2-stable_win64.exe'
    }
}
if (-not $LinuxTemplate) {
    $LinuxTemplate = Join-Path $env:APPDATA 'Godot/export_templates/4.7.2.stable/linux_release.x86_64'
}
$Godot = (Resolve-Path -LiteralPath $Godot).Path
$LinuxTemplate = (Resolve-Path -LiteralPath $LinuxTemplate).Path

$out = Join-Path $repo 'build/cloud-relay'
$stage = Join-Path $out 'project'
$scripts = Join-Path $stage 'Multiplayer'
New-Item -ItemType Directory -Path $scripts -Force | Out-Null
foreach ($file in 'party_relay.gd', 'cloud_relay.gd') {
    Copy-Item -LiteralPath (Join-Path (Join-Path $repo 'Multiplayer') $file) -Destination $scripts
}

@'
config_version=5

[application]
config/name="Balkan Legends Relay"
run/main_scene="res://relay.tscn"
config/features=PackedStringArray("4.7", "GL Compatibility")

[rendering]
renderer/rendering_method="gl_compatibility"
'@ | Set-Content -LiteralPath (Join-Path $stage 'project.godot') -Encoding utf8NoBOM

@'
[gd_scene format=3]

[ext_resource type="Script" path="res://Multiplayer/cloud_relay.gd" id="1"]

[node name="PublicRelay" type="Node"]
script = ExtResource("1")
'@ | Set-Content -LiteralPath (Join-Path $stage 'relay.tscn') -Encoding utf8NoBOM

@'
[preset.0]
name="Relay"
platform="Linux"
runnable=false
export_filter="all_resources"
include_filter=""
exclude_filter=""
script_export_mode=2

[preset.0.options]
binary_format/architecture="x86_64"
'@ | Set-Content -LiteralPath (Join-Path $stage 'export_presets.cfg') -Encoding utf8NoBOM

$pack = Join-Path $out 'balkan-relay.pck'
$log = Join-Path $out 'export.log'
$export = Start-Process -FilePath $Godot -WindowStyle Hidden -Wait -PassThru -ArgumentList @(
    '--headless', '--path', ('"' + $stage + '"'), '--log-file', ('"' + $log + '"'),
    '--export-pack', 'Relay', ('"' + $pack + '"')
)
if ($export.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $pack)) {
    throw "Relay export failed. Check $log."
}

Copy-Item -LiteralPath $LinuxTemplate -Destination (Join-Path $out 'balkan-relay.x86_64')
$installer = Join-Path $out 'Install-CloudRelay.sh'
# Keep the exported shell script usable on Linux when Git checked it out with Windows line endings.
$source = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'Install-CloudRelay.sh') -Raw
[IO.File]::WriteAllText($installer, $source.Replace("`r`n", "`n"))
$archive = Join-Path $out 'balkan-cloud-relay.tar.gz'
& tar.exe -czf $archive -C $out balkan-relay.x86_64 balkan-relay.pck Install-CloudRelay.sh
if ($LASTEXITCODE -ne 0) { throw 'Could not package the relay.' }
Get-Item -LiteralPath $archive
