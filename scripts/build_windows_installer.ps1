$ErrorActionPreference = "Stop"

function Write-Stage {
    param([string]$Message)
    Write-Host ("[{0}] {1}" -f (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ss.fffZ"), $Message)
}

$repoRoot = Split-Path -Parent $PSScriptRoot
$flutterRelease = Join-Path $repoRoot "build\windows\x64\runner\Release"
$flutterExe = Join-Path $flutterRelease "xp_p323b_windows.exe"
$ippExe = Join-Path $flutterRelease "IppPrinter\IppPrinter.exe"

if (-not (Test-Path -LiteralPath $flutterExe -PathType Leaf)) {
    throw "Build the Flutter Windows release first: $flutterExe"
}
if (-not (Test-Path -LiteralPath $ippExe -PathType Leaf)) {
    throw "The self-contained IPP server was not published: $ippExe"
}
foreach ($file in @("appsettings.json", "appsettings.Production.json", "LICENSE.txt", "THIRD-PARTY-NOTICES.md")) {
    $path = Join-Path (Split-Path $ippExe) $file
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "IPP server payload is missing $file"
    }
}

$iscc = Join-Path ([Environment]::GetFolderPath("ProgramFilesX86")) "Inno Setup 6\ISCC.exe"
if (-not (Test-Path -LiteralPath $iscc)) {
    $command = Get-Command ISCC.exe -ErrorAction SilentlyContinue
    if ($command) { $iscc = $command.Source }
}
if (-not (Test-Path -LiteralPath $iscc)) {
    throw "Inno Setup 6 (ISCC.exe) was not found."
}

$installerDir = Join-Path $repoRoot "installer"
$installerScript = Join-Path $installerDir "XP-P323B.iss"
if (-not (Test-Path -LiteralPath $installerScript -PathType Leaf)) {
    throw "Inno Setup script not found: $installerScript"
}

$dist = Join-Path $repoRoot "dist"
New-Item -ItemType Directory -Force -Path $dist | Out-Null
$setup = Join-Path $dist "XP-P323B-Setup.exe"
if (Test-Path -LiteralPath $setup) { Remove-Item -LiteralPath $setup -Force }

Write-Stage "Compiling Windows 22H2 IPP virtual-printer installer"
Push-Location $installerDir
try {
    & $iscc "XP-P323B.iss"
    if ($LASTEXITCODE -ne 0) { throw "Inno Setup compilation failed with exit code $LASTEXITCODE." }
}
finally {
    Pop-Location
}

if (-not (Test-Path -LiteralPath $setup -PathType Leaf) -or (Get-Item $setup).Length -lt 1MB) {
    throw "Setup.exe is missing or unexpectedly small."
}
$hash = Get-FileHash -LiteralPath $setup -Algorithm SHA256
Write-Stage ("SUCCESS: {0}; size={1:N1} MB; SHA256={2}" -f $setup, ((Get-Item $setup).Length / 1MB), $hash.Hash)
