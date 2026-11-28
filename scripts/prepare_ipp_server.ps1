param([Parameter(Mandatory = $true)][string]$SourceRoot)

$ErrorActionPreference = "Stop"
$programPath = Join-Path $SourceRoot "IppPrinter\Program.cs"
if (-not (Test-Path -LiteralPath $programPath -PathType Leaf)) {
    throw "Pinned IPP server Program.cs was not found: $programPath"
}

$source = Get-Content -LiteralPath $programPath -Raw
$registration = '.AddHostedService<PrinterDiscoveryService>();'
if (-not $source.Contains($registration)) {
    throw "Expected upstream mDNS discovery registration was not found; review the pinned upstream source before building."
}
$source = $source.Replace($registration, '; // Disabled: this printer is intentionally loopback-only.')
[System.IO.File]::WriteAllText($programPath, $source, [System.Text.UTF8Encoding]::new($false))

if ($source.Contains('.AddHostedService<PrinterDiscoveryService>();')) {
    throw "mDNS discovery is still enabled; refusing to publish a loopback-only endpoint that advertises itself on the LAN."
}
Write-Host "Prepared the pinned IPP server for loopback-only operation (mDNS advertisement disabled)."
