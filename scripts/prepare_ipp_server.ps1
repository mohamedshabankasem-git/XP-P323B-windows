param([Parameter(Mandatory = $true)][string]$SourceRoot)

$ErrorActionPreference = "Stop"

$programPath = Join-Path $SourceRoot "IppPrinter\Program.cs"
$packagesPath = Join-Path $SourceRoot "Directory.Packages.props"
$projectPath = Join-Path $SourceRoot "IppPrinter\IppPrinter.csproj"
foreach ($path in @($programPath, $packagesPath, $projectPath)) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Pinned IPP server source file was not found: $path"
    }
}

# Add Windows-native Skia assets required by the PWG Raster to PDF converter.
$packages = Get-Content -LiteralPath $packagesPath -Raw
if (-not $packages.Contains('PackageVersion Include="SkiaSharp.NativeAssets.Win32"')) {
    $anchor = '<PackageVersion Include="SkiaSharp" Version="4.154.0" />'
    if (-not $packages.Contains($anchor)) {
        throw "Could not find the pinned SkiaSharp package-version anchor."
    }
    $packages = $packages.Replace($anchor, $anchor + [Environment]::NewLine + '    <PackageVersion Include="SkiaSharp.NativeAssets.Win32" Version="4.154.0" />')
    [System.IO.File]::WriteAllText($packagesPath, $packages, [System.Text.UTF8Encoding]::new($false))
}

$project = Get-Content -LiteralPath $projectPath -Raw
if (-not $project.Contains('PackageReference Include="SkiaSharp.NativeAssets.Win32"')) {
    $anchor = '<PackageReference Include="SkiaSharp" />'
    if (-not $project.Contains($anchor)) {
        throw "Could not find the pinned SkiaSharp package-reference anchor."
    }
    $project = $project.Replace($anchor, $anchor + [Environment]::NewLine + '    <PackageReference Include="SkiaSharp.NativeAssets.Win32" />')
    [System.IO.File]::WriteAllText($projectPath, $project, [System.Text.UTF8Encoding]::new($false))
}

$source = Get-Content -LiteralPath $programPath -Raw
$registration = '.AddHostedService<PrinterDiscoveryService>();'
if ($source.Contains($registration)) {
    $source = $source.Replace($registration, '; // Disabled: this printer is intentionally loopback-only.')
    [System.IO.File]::WriteAllText($programPath, $source, [System.Text.UTF8Encoding]::new($false))
}
elseif ($source.Contains('.AddHostedService<PrinterDiscoveryService>')) {
    throw "Unexpected mDNS discovery registration syntax; review the pinned upstream source."
}

if ($source.Contains('.AddHostedService<PrinterDiscoveryService>')) {
    throw "mDNS discovery is still enabled; refusing to publish a loopback-only endpoint that advertises itself on the LAN."
}
if (-not $project.Contains('SkiaSharp.NativeAssets.Win32') -or -not $packages.Contains('SkiaSharp.NativeAssets.Win32')) {
    throw "Windows SkiaSharp native assets were not added to the IPP sidecar."
}

Write-Host "Prepared the pinned IPP server: loopback-only (mDNS disabled) and Windows SkiaSharp runtime included."
