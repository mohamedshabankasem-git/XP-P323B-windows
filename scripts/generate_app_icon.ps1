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
if ($resourceText -match '(?im)^\s*IDI_APP_ICON\s+ICON\s+[^\r\n]*
Write-Host "XP-P323B icon generated for Flutter Runner, installer and MSIX."
) {
  # Normalize Flutter template variants (including escaped or forward-slash paths).
  $resourceText = [regex]::Replace(
    $resourceText,
    '(?im)^\s*IDI_APP_ICON\s+ICON\s+[^\r\n]*
Write-Host "XP-P323B icon generated for Flutter Runner, installer and MSIX."
,
    $iconResourceLine
  )
} else {
  # Some Flutter runner templates omit the icon resource declaration.
  $resourceText = $resourceText.TrimEnd() + [Environment]::NewLine + $iconResourceLine + [Environment]::NewLine
}
Set-Content -LiteralPath $runnerRc -Value $resourceText -Encoding utf8
if ((Get-Content -LiteralPath $runnerRc -Raw) -notmatch '(?im)^\s*IDI_APP_ICON\s+ICON\s+"resources\\app_icon\.ico"\s*
Write-Host "XP-P323B icon generated for Flutter Runner, installer and MSIX."
) {
  throw "Failed to configure Runner.rc to use resources\app_icon.ico."
}
Write-Host "XP-P323B icon generated for Flutter Runner, installer and MSIX."
