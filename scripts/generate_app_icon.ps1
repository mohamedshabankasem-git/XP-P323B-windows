$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot

$svg = Join-Path $repoRoot "assets\app_icon.svg"
if (-not (Test-Path -LiteralPath $svg -PathType Leaf)) {
  throw "XP-P323B SVG icon is missing: $svg"
}

$magickCommand = Get-Command magick.exe -ErrorAction SilentlyContinue
$magickPath = if ($magickCommand) { $magickCommand.Source } else { $null }
if (-not $magickPath) {
  choco install imagemagick --yes --no-progress
  if ($LASTEXITCODE -ne 0) {
    throw "ImageMagick installation failed with exit code $LASTEXITCODE."
  }
  $magickCommand = Get-Command magick.exe -ErrorAction SilentlyContinue
  if ($magickCommand) { $magickPath = $magickCommand.Source }
}
if (-not $magickPath) {
  $programFiles = [Environment]::GetFolderPath("ProgramFiles")
  $candidate = Get-ChildItem -Path (Join-Path $programFiles "ImageMagick-*\magick.exe") -ErrorAction SilentlyContinue |
    Sort-Object FullName -Descending |
    Select-Object -First 1
  if ($candidate) { $magickPath = $candidate.FullName }
}
if (-not $magickPath) {
  throw "ImageMagick magick.exe is unavailable after installation."
}

$runnerResources = Join-Path $repoRoot "windows\runner\resources"
$msixAssets = Join-Path $repoRoot "windows-virtual-printer\PrintSupportApp\Assets"
New-Item -ItemType Directory -Force -Path $runnerResources, $msixAssets, (Join-Path $repoRoot "assets") | Out-Null

$ico = Join-Path $runnerResources "app_icon.ico"
& $magickPath -background none $svg -define "icon:auto-resize=256,128,64,48,32,16" $ico
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $ico -PathType Leaf)) {
  throw "Failed to generate Windows application ICO."
}
Copy-Item -LiteralPath $ico -Destination (Join-Path $repoRoot "assets\app_icon.ico") -Force
Copy-Item -LiteralPath $ico -Destination (Join-Path $runnerResources "bpp_icon.ico") -Force

foreach ($size in @(50, 150, 44)) {
  $file = switch ($size) {
    50 { "StoreLogo.png" }
    150 { "Square150x150Logo.png" }
    44 { "Square44x44Logo.png" }
  }
  $target = Join-Path $msixAssets $file
  & $magickPath -background none $svg -resize "$($size)x$($size)" $target
  if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $target -PathType Leaf)) {
    throw "Failed to generate MSIX icon asset: $file"
  }
}

$runnerRc = Join-Path $repoRoot "windows\runner\Runner.rc"
if (-not (Test-Path -LiteralPath $runnerRc -PathType Leaf)) {
  throw "Flutter Runner.rc was not generated."
}

$iconResourceLine = 'IDI_APP_ICON ICON "resources/app_icon.ico"'

# Work line-by-line: PowerShell/.NET \s also matches newline characters, which
# made the previous multiline count unreliable on generated Flutter Runner.rc files.
$resourceLines = @(Get-Content -LiteralPath $runnerRc)
$resourceLines = @(
  $resourceLines | Where-Object {
    $_ -notmatch '^\s*\S+\s+ICON\s+".*\.ico"\s*$'
  }
)
$resourceLines += $iconResourceLine
Set-Content -LiteralPath $runnerRc -Value ($resourceLines -join [Environment]::NewLine) -Encoding utf8

$verifiedLines = @(Get-Content -LiteralPath $runnerRc)
$iconDeclarations = @(
  $verifiedLines | Where-Object {
    $_ -match '^\s*\S+\s+ICON\s+".*\.ico"\s*$'
  }
)
if ($iconDeclarations.Count -ne 1) {
  throw "Runner.rc must contain exactly one ICO resource declaration; found $($iconDeclarations.Count)."
}

$canonicalDeclaration = 'IDI_APP_ICON ICON "resources/app_icon.ico"'
$canonicalMatches = @(
  $verifiedLines | ForEach-Object { $_.Trim() } | Where-Object { $_ -ceq $canonicalDeclaration }
)
if ($canonicalMatches.Count -ne 1) {
  throw 'Runner.rc must use the normalized resources/app_icon.ico path exactly once.'
}
if (($verifiedLines -join [Environment]::NewLine) -match '(?i)bpp_icon\.ico') {
  throw "Runner.rc still contains a legacy bpp_icon.ico reference."
}

$iconReferences = [regex]::Matches($iconDeclarations[0], '"([^"]+\.ico)"')
if ($iconReferences.Count -ne 1) {
  throw "Runner.rc must contain exactly one quoted ICO path; found $($iconReferences.Count)."
}
$relativePath = $iconReferences[0].Groups[1].Value.Replace('/', '\')
$resolvedPath = Join-Path (Split-Path -Parent $runnerRc) $relativePath
if (-not (Test-Path -LiteralPath $resolvedPath -PathType Leaf)) {
  throw "Runner.rc references a missing ICO resource: '$relativePath' (resolved: $resolvedPath)"
}
Write-Host "Verified Runner.rc resource: $relativePath"

Write-Host "Verified normalized Windows icon resources: $ico"
Write-Host "XP-P323B icon generated for Flutter Runner, installer and MSIX."
