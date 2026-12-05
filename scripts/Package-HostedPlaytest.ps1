#Requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string] $Address,
    [Parameter(Mandatory)]
    [string] $Certificate
)

$ErrorActionPreference = 'Stop'
$ip = [Net.IPAddress]::None
if (-not [Net.IPAddress]::TryParse($Address, [ref] $ip) -or $ip.AddressFamily -ne [Net.Sockets.AddressFamily]::InterNetwork) {
    throw 'Supply the public IPv4 address of the relay.'
}
$certificateFile = Get-Item -LiteralPath $Certificate
if ([IO.File]::ReadAllText($certificateFile.FullName) -notmatch '(?s)\A-----BEGIN CERTIFICATE-----.*-----END CERTIFICATE-----\s*\z' -or
    (Select-String -LiteralPath $certificateFile.FullName -SimpleMatch 'PRIVATE KEY' -Quiet)) {
    throw 'Use the relay-ca.pem public certificate.'
}

$repo = Split-Path -Parent $PSScriptRoot
$build = Join-Path $repo 'build/windows'
$out = Join-Path $repo 'build/hosted-playtest'
New-Item -ItemType Directory -Path $out -Force | Out-Null
$files = @('Balkan Urban Legends.exe', 'Balkan Urban Legends.pck', 'libterrain.windows.release.x86_64.dll')
foreach ($file in $files) {
    Copy-Item -LiteralPath (Join-Path $build $file) -Destination $out -Force
}
Copy-Item -LiteralPath $certificateFile.FullName -Destination (Join-Path $out 'relay-ca.pem') -Force
@"
[relay]
address="$ip"
port=24842
ca="relay-ca.pem"
"@ | Set-Content -LiteralPath (Join-Path $out 'party_relay.cfg') -Encoding utf8NoBOM

$zip = Join-Path $out 'Friends-Playtest.zip'
$paths = ($files + @('relay-ca.pem', 'party_relay.cfg')) | ForEach-Object { Join-Path $out $_ }
Compress-Archive -LiteralPath $paths -DestinationPath $zip -CompressionLevel Fastest -Force
Get-Item -LiteralPath $zip
