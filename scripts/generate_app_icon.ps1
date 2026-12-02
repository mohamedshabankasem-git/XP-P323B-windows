$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
$svg = Join-Path $repoRoot "assets\app_icon.svg"
if (-not (Test-Path -LiteralPath $svg -PathType Leaf)) { throw "XP-P323B SVG icon is missing: $svg" }
$magickPath = (Get-Command magick.exe -ErrorAction SilentlyContinue).Source
if (-not $magickPath) {
  choco install imagemagick --yes --no-progress
  if ($LASTEXITCODE -ne 0) { throw "ImageMagick installation failed." }
  $magickPath = (Get-Command magick.exe -ErrorAction SilentlyContinue).Source
}
if (-not $magickPath) {
  $candidate = Get-ChildItem "$env:ProgramFiles\ImageMagick-*\magick.exe" -ErrorAction SilentlyContinue |
    Sort-Object FullName -Descending | Select-Object -First 1
  if ($candidate) { $magickPath = $candidate.FullName }
}
if (-not $magickPath) { throw "ImageMagick magick.exe is unavailable after installation." }

$runnerResources = Join-Path $repoRoot "windows\runner\resources"
$msixAssets = Join-Path $repoRoot "windows-virtual-printer\PrintSupportApp\Assets"
New-Item -ItemType Directory -Force -Path $runnerResources,$msixAssets,(Join-Path $repoRoot "assets") | Out-Null
$ico = Join-Path $runnerResources "app_icon.ico"
& $magickPath -background none $svg -define "icon:auto-resize=256,128,64,48,32,16" $ico
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $ico -PathType Leaf)) { throw "Failed to generate Windows application ICO." }
Copy-Item -LiteralPath $ico -Destination (Join-Path $repoRoot "assets\app_icon.ico") -Force
# Flutter 3.50.x Runner.rc may reference bpp_icon.ico; back it with the same unified icon.
Copy-Item -LiteralPath $ico -Destination (Join-Path $runnerResources "bpp_icon.ico") -Force

foreach ($size in @(50,150,44)) {
  $file = switch ($size) { 50 { "StoreLogo.png" } 150 { "Square150x150Logo.png" } 44 { "Square44x44Logo.png" } }
  $target = Join-Path $msixAssets $file
  & $magickPath -background none $svg -resize "${size}x${size}" $target
  if ($LASTEXITCODE -ne 0 -or -not (Test-Path $target -PathType Leaf)) { throw "Failed to generate MSIX icon asset: $file" }
}
$runnerRc = Join-Path $repoRoot "windows\runner\Runner.rc"
if (-not (Test-Path $runnerRc)) { throw "Flutter Runner.rc was not generated." }
$resourceText = Get-Content -LiteralPath $runnerRc -Raw
$iconResourceLine = 'IDI_APP_ICON ICON "resources\app_icon.ico"'
$iconPattern = '(?im)^\s*IDI_APP_ICON\s+ICON\s+[^\r\n]*$'
if ($resourceText -match $iconPattern) {
  # Normalize any existing Flutter runner icon declaration.
  $resourceText = [regex]::Replace($resourceText, $iconPattern, $iconResourceLine)
} else {
  # Add the icon declaration when the generated Flutter template omits it.
  $resourceText = $resourceText.TrimEnd() + [Environment]::NewLine + $iconResourceLine + [Environment]::NewLine
}
Set-Content -LiteralPath $runnerRc -Value $resourceText -Encoding utf8
# Flutter 3.50.x may add a second BPP icon resource. Point it at the
# primary icon as well, so the resource compiler never needs a separate file.
# Normalize every reference to the legacy BPP icon filename, regardless of
# the resource identifier used by the Flutter template. Matching only resource
# identifiers containing "BPP" misses templates that bind bpp_icon.ico to
# IDI_APP_ICON (or another identifier), which causes RC2135 during compilation.
$resourceText = [regex]::Replace(
  $resourceText,
  '(?i)bpp_icon\.ico',
  'app_icon.ico'
)
Set-Content -LiteralPath $runnerRc -Value $resourceText -Encoding utf8

$verifiedResourceText = Get-Content -LiteralPath $runnerRc -Raw
if ($verifiedResourceText -notmatch '(?im)IDI_APP_ICON\s+ICON\s+"resources\\app_icon\.ico"') {
  throw "Failed to configure Runner.rc to use resources\app_icon.ico."
}
if ($verifiedResourceText -match '(?i)bpp_icon\.ico') {
  throw "Runner.rc still contains a legacy bpp_icon.ico reference."
}
if (-not (Test-Path -LiteralPath $ico -PathType Leaf)) {
  throw "Generated application icon is missing: $ico"
}
# Validate every ICO path in Runner.rc, not just the primary IDI_APP_ICON entry.
# RC paths are relative to windows/runner and must exist before CMake invokes rc.exe.
$iconReferences = [regex]::Matches($verifiedResourceText, '(?i)"([^"]+\\.ico)"')
if ($iconReferences.Count -eq 0) {
  throw "Runner.rc contains no quoted ICO resource paths."
}
foreach ($match in $iconReferences) {
  $relativePath = $match.Groups[1].Value.Replace('/', '\\')
  $resolvedPath = Join-Path (Split-Path -Parent $runnerRc) $relativePath
  if (-not (Test-Path -LiteralPath $resolvedPath -PathType Leaf)) {
    throw "Runner.rc references a missing ICO resource: '$relativePath' (resolved: $resolvedPath)"
  }
  Write-Host "Verified Runner.rc resource: $relativePath"
}
Write-Host "Verified Runner.rc icon references and generated ICO: $ico"
Write-Host "XP-P323B icon generated for Flutter Runner, installer and MSIX."
