#Requires -Version 7.0
[CmdletBinding()]
param(
    [string] $Address,
    [ValidateRange(1024, 65535)]
    [int] $Port = 24842,
    [switch] $PrepareOnly
)

$ErrorActionPreference = 'Stop'

if (-not $Address) {
    $tailscale = Get-Command tailscale.exe -ErrorAction SilentlyContinue
    $tailscalePath = if ($tailscale) { $tailscale.Source } else { Join-Path $env:ProgramFiles 'Tailscale/tailscale.exe' }
    if (Test-Path -LiteralPath $tailscalePath) {
        $Address = & $tailscalePath ip -4 2>$null | Select-Object -First 1
    }
}
if (-not $Address) {
    throw 'Connect Tailscale first, or supply the IPv4 address of this PC with -Address for a same-Wi-Fi playtest.'
}

$hostIP = [System.Net.IPAddress]::None
if (-not [System.Net.IPAddress]::TryParse($Address.Trim(), [ref] $hostIP) -or
    $hostIP.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork -or
    -not (Get-NetIPAddress -IPAddress $hostIP.ToString() -ErrorAction SilentlyContinue)) {
    throw 'Use a Tailscale or LAN IPv4 address assigned to this PC.'
}

$repo = Split-Path -Parent $PSScriptRoot
$build = Join-Path $repo 'build/windows'
$playtest = Join-Path $repo "build/playtest/$hostIP-$Port"
$game = Join-Path $playtest 'game'
$relay = Join-Path $playtest 'host'
New-Item -ItemType Directory -Path $game, $relay -Force | Out-Null

$exeName = 'Balkan Urban Legends.exe'
$gameFiles = @($exeName, 'Balkan Urban Legends.pck', 'libterrain.windows.release.x86_64.dll')
foreach ($file in $gameFiles) {
    $source = Get-Item -LiteralPath (Join-Path $build $file)
    $destination = Get-Item -LiteralPath (Join-Path $game $file) -ErrorAction SilentlyContinue
    if (-not $destination -or $source.Length -ne $destination.Length -or $source.LastWriteTimeUtc -ne $destination.LastWriteTimeUtc) {
        Copy-Item -LiteralPath $source.FullName -Destination $game -Force
    }
}

$certPath = Join-Path $relay 'relay-cert.pem'
$keyPath = Join-Path $relay 'relay-key.pem'
$caPath = Join-Path $game 'relay-ca.pem'
$certReady = (Test-Path -LiteralPath $certPath) -and (Test-Path -LiteralPath $keyPath) -and (Test-Path -LiteralPath $caPath)
if ($certReady) {
    $certReady = (Get-Item -LiteralPath $certPath).LastWriteTimeUtc -gt [DateTime]::UtcNow.AddDays(-85)
}
if (-not $certReady) {
    $caKey = [System.Security.Cryptography.RSA]::Create(2048)
    $serverKey = [System.Security.Cryptography.RSA]::Create(2048)
    $hash = [System.Security.Cryptography.HashAlgorithmName]::SHA256
    $padding = [System.Security.Cryptography.RSASignaturePadding]::Pkcs1
    $caRequest = [System.Security.Cryptography.X509Certificates.CertificateRequest]::new('CN=Balkan Urban Legends Playtest', $caKey, $hash, $padding)
    $caRequest.CertificateExtensions.Add([System.Security.Cryptography.X509Certificates.X509BasicConstraintsExtension]::new($true, $true, 0, $true))
    $caRequest.CertificateExtensions.Add([System.Security.Cryptography.X509Certificates.X509KeyUsageExtension]::new('KeyCertSign', $true))
    $start = [DateTimeOffset]::UtcNow.AddMinutes(-10)
    $end = $start.AddDays(90)
    $ca = $caRequest.CreateSelfSigned($start, $end)
    try {
        $serverRequest = [System.Security.Cryptography.X509Certificates.CertificateRequest]::new("CN=$hostIP", $serverKey, $hash, $padding)
        $names = [System.Security.Cryptography.X509Certificates.SubjectAlternativeNameBuilder]::new()
        $names.AddIpAddress($hostIP)
        $serverRequest.CertificateExtensions.Add($names.Build())
        $serverRequest.CertificateExtensions.Add([System.Security.Cryptography.X509Certificates.X509BasicConstraintsExtension]::new($false, $false, 0, $true))
        $serial = [System.Security.Cryptography.RandomNumberGenerator]::GetBytes(16)
        $serverCert = $serverRequest.Create($ca, $start, $end.AddDays(-1), $serial)
        try {
            [IO.File]::WriteAllText($caPath, $ca.ExportCertificatePem())
            [IO.File]::WriteAllText($certPath, $serverCert.ExportCertificatePem())
            [IO.File]::WriteAllText($keyPath, $serverKey.ExportPkcs8PrivateKeyPem())
        } finally {
            $serverCert.Dispose()
        }
    } finally {
        $ca.Dispose()
        $caKey.Dispose()
        $serverKey.Dispose()
    }
}

$configPath = Join-Path $game 'party_relay.cfg'
$config = @"
[relay]
address="$hostIP"
port=$Port
ca="relay-ca.pem"
"@
if (-not (Test-Path -LiteralPath $configPath) -or [IO.File]::ReadAllText($configPath) -ne $config) {
    [IO.File]::WriteAllText($configPath, $config)
}

$zipPath = Join-Path $playtest 'Friends-Playtest.zip'
$publicFiles = $gameFiles + @('relay-ca.pem', 'party_relay.cfg')
$latestFile = $publicFiles | ForEach-Object { (Get-Item -LiteralPath (Join-Path $game $_)).LastWriteTimeUtc } |
    Sort-Object -Descending | Select-Object -First 1
if (-not (Test-Path -LiteralPath $zipPath) -or (Get-Item -LiteralPath $zipPath).LastWriteTimeUtc -lt $latestFile) {
    $tempZip = "$zipPath.tmp"
    $stream = [IO.File]::Create($tempZip)
    try {
        $archive = [IO.Compression.ZipArchive]::new($stream, [IO.Compression.ZipArchiveMode]::Create)
        try {
            foreach ($file in $publicFiles) {
                [void] [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, (Join-Path $game $file), $file, 'Fastest')
            }
        } finally {
            $archive.Dispose()
        }
    } finally {
        $stream.Dispose()
    }
    [IO.File]::Move($tempZip, $zipPath, $true)
}

Write-Host "Send this ZIP to your friends: $zipPath"
if ($PrepareOnly) { return }

$exe = Join-Path $game $exeName
$log = Join-Path $relay "relay-$PID.log"
$process = Start-Process -FilePath $exe -WorkingDirectory $game -WindowStyle Hidden -PassThru -ArgumentList @(
    '--headless', '--log-file', ('"' + $log + '"'), '--', '--relay', "--bind=$hostIP", "--relay-port=$Port",
    ('"--cert=' + $certPath + '"'), ('"--key=' + $keyPath + '"')
)
try {
    $deadline = (Get-Date).AddSeconds(12)
    $listening = $false
    do {
        if ($process.HasExited) { break }
        $listening = $null -ne (Get-NetUDPEndpoint -OwningProcess $process.Id -LocalPort $Port -ErrorAction SilentlyContinue)
        if (-not $listening) { Start-Sleep -Milliseconds 150 }
    } until ($listening -or (Get-Date) -ge $deadline)
    if (-not $listening) { throw "The relay could not start. Check $log." }

    Start-Process -FilePath $exe -WorkingDirectory $game
    Write-Host 'Choose Create Game, then share its six-digit room code with your friends.'
    [void] (Read-Host 'Press Enter when you are done playing to stop the relay')
} finally {
    if (-not $process.HasExited) { Stop-Process -Id $process.Id }
}
