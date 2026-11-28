param(
    [string]$PrinterName = "XP-P323B Virtual Printer",
    [string]$PrinterUrl = "http://127.0.0.1:631/ipp/print",
    [int]$StartupTimeoutSeconds = 60
)

$ErrorActionPreference = "Stop"
Import-Module DISM -ErrorAction SilentlyContinue

function Assert-Administrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw "Run this installer step as Administrator."
    }
}

function Enable-IppClientIfAvailable {
    $featureNames = @(
        "Printing-Foundation-InternetPrinting-Client",
        "Printing-InternetPrinting-Client"
    )

    foreach ($featureName in $featureNames) {
        $feature = Get-WindowsOptionalFeature -Online -FeatureName $featureName -ErrorAction SilentlyContinue
        if (-not $feature) { continue }
        if ($feature.State -eq "Enabled") {
            Write-Host "IPP client feature is already enabled: $featureName"
            return
        }

        Write-Host "Enabling Windows IPP client feature: $featureName"
        Enable-WindowsOptionalFeature -Online -FeatureName $featureName -NoRestart -ErrorAction Stop | Out-Null
        Restart-Service -Name Spooler -Force -ErrorAction Stop
        Start-Sleep -Seconds 3
        return
    }

    Write-Host "No separate Internet Printing Client optional feature is exposed; continuing with inbox IPP support."
}

function Wait-ForIppServer {
    param([string]$Url, [int]$TimeoutSeconds)

    $uri = [Uri]$Url
    $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
    while ([DateTime]::UtcNow -lt $deadline) {
        $client = [System.Net.Sockets.TcpClient]::new()
        try {
            $task = $client.ConnectAsync($uri.Host, $uri.Port)
            if ($task.Wait(750) -and $client.Connected) {
                $client.Close()
                return
            }
        }
        catch { }
        finally { $client.Dispose() }
        Start-Sleep -Milliseconds 500
    }

    throw "The local IPP server did not listen at $($uri.Host):$($uri.Port) within $TimeoutSeconds seconds."
}

Assert-Administrator

if (-not (Get-Command Add-Printer -ErrorAction SilentlyContinue)) {
    Import-Module PrintManagement -ErrorAction Stop
}
if (-not (Get-Command Add-Printer).Parameters.ContainsKey("IppURL")) {
    throw "This Windows installation does not expose Add-Printer -IppURL."
}

Enable-IppClientIfAvailable
Wait-ForIppServer -Url $PrinterUrl -TimeoutSeconds $StartupTimeoutSeconds

$existing = Get-Printer -Name $PrinterName -ErrorAction SilentlyContinue
if ($existing) {
    $existingUrl = $null
    try {
        $property = Get-PrinterProperty -PrinterName $PrinterName -Name "PrinterURL" -ErrorAction SilentlyContinue
        if ($property) { $existingUrl = [string]$property.Value }
    }
    catch { }

    if ($existingUrl -and $existingUrl.TrimEnd("/") -eq $PrinterUrl.TrimEnd("/")) {
        Write-Host "The XP-P323B IPP queue is already installed."
        exit 0
    }

    Write-Host "Replacing only the existing '$PrinterName' queue."
    Remove-Printer -Name $PrinterName -ErrorAction Stop
}

Add-Printer -Name $PrinterName -IppURL $PrinterUrl -ErrorAction Stop
Start-Sleep -Seconds 2

$installed = Get-Printer -Name $PrinterName -ErrorAction Stop
if (-not $installed) {
    throw "Windows did not create the '$PrinterName' printer queue."
}

Write-Host "Installed printer queue:"
$installed | Format-List Name, DriverName, PortName, PrinterStatus
