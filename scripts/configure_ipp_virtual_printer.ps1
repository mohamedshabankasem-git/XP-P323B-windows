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

function Set-JsonProperty {
    param([object]$Target, [string]$Name, [object]$Value)
    $property = $Target.PSObject.Properties[$Name]
    if ($null -ne $property) {
        $Target.$Name = $Value
    }
    else {
        $Target | Add-Member -MemberType NoteProperty -Name $Name -Value $Value
    }
}

$config = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
if (-not $config.Printer) {
    Set-JsonProperty -Target $config -Name "Printer" -Value ([pscustomobject]@{})
}

Set-JsonProperty -Target $config.Printer -Name "Name" -Value "XP-P323B Virtual Printer"
Set-JsonProperty -Target $config.Printer -Name "DnsSdName" -Value "XP-P323B Virtual Printer"
Set-JsonProperty -Target $config.Printer -Name "Manufacturer" -Value "XP-P323B"
Set-JsonProperty -Target $config.Printer -Name "Model" -Value "XP-P323B Virtual Printer"
Set-JsonProperty -Target $config.Printer -Name "FirmwareName" -Value "XP-P323B-Windows"
Set-JsonProperty -Target $config.Printer -Name "JobsPath" -Value $JobsDirectory
Set-JsonProperty -Target $config.Printer -Name "PostProcessName" -Value $AppExePath
Set-JsonProperty -Target $config.Printer -Name "PostProcessArguments" -Value '"{fullName}"'

if (-not $config.Kestrel) {
    Set-JsonProperty -Target $config -Name "Kestrel" -Value ([pscustomobject]@{})
}
Set-JsonProperty -Target $config.Kestrel -Name "Limits" -Value ([pscustomobject]@{ MaxRequestBodySize = 268435456 })
Set-JsonProperty -Target $config.Kestrel -Name "Endpoints" -Value ([pscustomobject]@{
    Http = [pscustomobject]@{
        Url = "http://127.0.0.1:631"
    }
})

New-Item -ItemType Directory -Force -Path $JobsDirectory | Out-Null
$json = $config | ConvertTo-Json -Depth 40
[System.IO.File]::WriteAllText($configPath, $json, [System.Text.UTF8Encoding]::new($false))
Write-Host "Configured XP-P323B local IPP server."
Write-Host "Endpoint: http://127.0.0.1:631/ipp/print"
Write-Host "Jobs: $JobsDirectory"
