param(
    [Parameter(Mandatory = $true)][string]$ServerDirectory,
    [Parameter(Mandatory = $true)][string]$AppExePath,
    [Parameter(Mandatory = $true)][string]$JobsDirectory
)

$ErrorActionPreference = "Stop"

$configPath = Join-Path $ServerDirectory "appsettings.Production.json"
if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
    $configPath = Join-Path $ServerDirectory "appsettings.json"
}
if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
    throw "IPP server configuration was not found in '$ServerDirectory'."
}
if (-not (Test-Path -LiteralPath $AppExePath -PathType Leaf)) {
    throw "XP-P323B application executable was not found: $AppExePath"
}

$config = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
if (-not $config.Printer) {
    $config | Add-Member -MemberType NoteProperty -Name Printer -Value ([pscustomobject]@{})
}

$config.Printer.Name = "XP-P323B Virtual Printer"
$config.Printer.DnsSdName = "XP-P323B Virtual Printer"
$config.Printer.Manufacturer = "XP-P323B"
$config.Printer.Model = "XP-P323B Virtual Printer"
$config.Printer.FirmwareName = "XP-P323B-Windows"
$config.Printer.JobsPath = $JobsDirectory
$config.Printer.PostProcessName = $AppExePath
$config.Printer.PostProcessArguments = '"{fullName}"'

if (-not $config.Kestrel) {
    $config | Add-Member -MemberType NoteProperty -Name Kestrel -Value ([pscustomobject]@{})
}
$config.Kestrel = [pscustomobject]@{
    Endpoints = [pscustomobject]@{
        Http = [pscustomobject]@{
            Url = "http://127.0.0.1:631"
        }
    }
}

New-Item -ItemType Directory -Force -Path $JobsDirectory | Out-Null
$json = $config | ConvertTo-Json -Depth 30
[System.IO.File]::WriteAllText($configPath, $json, [System.Text.UTF8Encoding]::new($false))
Write-Host "Configured XP-P323B local IPP server."
Write-Host "Endpoint: http://127.0.0.1:631/ipp/print"
Write-Host "Jobs: $JobsDirectory"
