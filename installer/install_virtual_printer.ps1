param(
  [Parameter(Mandatory = $true)][string]$MsixPath,
  [Parameter(Mandatory = $true)][string]$CertificatePath
)

$ErrorActionPreference = "Stop"
$logDirectory = Join-Path $env:ProgramData "XP-P323B\Logs"
New-Item -ItemType Directory -Path $logDirectory -Force | Out-Null
$logPath = Join-Path $logDirectory "virtual-printer-install.log"
Start-Transcript -Path $logPath -Append | Out-Null

try {
  $build = [int](Get-ItemPropertyValue -Path "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion" -Name "CurrentBuildNumber")
  Write-Host "Detected Windows build: $build"
  if ($build -lt 26100) {
    throw "XP-P323B Virtual Printer requires Windows build 26100 or newer. Detected build: $build"
  }

  if (-not (Test-Path -LiteralPath $MsixPath -PathType Leaf)) {
    throw "Signed virtual-printer MSIX not found: $MsixPath"
  }
  if (-not (Test-Path -LiteralPath $CertificatePath -PathType Leaf)) {
    throw "Package signing certificate not found: $CertificatePath"
  }

  $certificate = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new($CertificatePath)
  if ($certificate.Subject -ne "CN=XP-P323B") {
    throw "Unexpected package certificate subject: $($certificate.Subject)"
  }
  $thumbprint = $certificate.Thumbprint
  $existing = Get-ChildItem Cert:\LocalMachine\TrustedPeople |
    Where-Object Thumbprint -eq $thumbprint

  if (-not $existing) {
    Add-Type -AssemblyName System.Windows.Forms
    $message = "The virtual printer package is signed by a certificate that is not yet trusted on this PC." +
      [Environment]::NewLine + [Environment]::NewLine +
      "Publisher: $($certificate.Subject)" + [Environment]::NewLine +
      "Thumbprint: $thumbprint" + [Environment]::NewLine + [Environment]::NewLine +
      "Trust this certificate and continue installing XP-P323B Virtual Printer?"
    $choice = [System.Windows.Forms.MessageBox]::Show(
      $message,
      "XP-P323B - Publisher certificate confirmation",
      [System.Windows.Forms.MessageBoxButtons]::YesNo,
      [System.Windows.Forms.MessageBoxIcon]::Warning
    )
    if ($choice -ne [System.Windows.Forms.DialogResult]::Yes) {
      throw "Installation cancelled because the publisher certificate was not trusted."
    }
    Import-Certificate -FilePath $CertificatePath -CertStoreLocation Cert:\LocalMachine\TrustedPeople |
      Out-Null
  }

  Write-Host "Installing MSIX package: $MsixPath"
  Add-AppxPackage -Path $MsixPath -ForceUpdateFromAnyVersion -ErrorAction Stop

  $package = Get-AppxPackage -Name "XP323B.VirtualPrinter"
  if (-not $package) {
    throw "Windows did not register the XP-P323B virtual-printer package."
  }
  Write-Host "Installed package: $($package.PackageFullName)"
  Write-Host "Package status: $($package.Status)"

  Import-Module PrintManagement -ErrorAction Stop
  $printerName = "XP-P323B Virtual Printer"
  $printer = $null
  for ($attempt = 0; $attempt -lt 30; $attempt++) {
    $printer = Get-Printer -Name $printerName -ErrorAction SilentlyContinue
    if ($printer) { break }
    Start-Sleep -Seconds 1
  }

  if (-not $printer) {
    Write-Host "The MSIX package is installed, but Windows has not registered the print queue."
    try {
      Get-AppxLog | Select-Object -First 30 | Format-List | Out-String | Write-Host
    } catch {
      Write-Warning "Could not collect AppX deployment diagnostics: $($_.Exception.Message)"
    }
    throw "The XP-P323B MSIX package installed, but the '$printerName' queue did not appear. See $logPath"
  }

  Write-Host "Verified Windows print queue:"
  $printer | Format-List Name, DriverName, PortName, PrinterStatus | Out-String | Write-Host
  Write-Host "Virtual printer installation and queue registration completed."
}
catch {
  Write-Error $_
  try {
    Get-WinEvent -LogName "Microsoft-Windows-AppXDeploymentServer/Operational" -MaxEvents 20 |
      Select-Object TimeCreated, Id, LevelDisplayName, Message |
      Format-List | Out-String | Write-Host
  } catch {
    Write-Warning "Could not collect AppX deployment events: $($_.Exception.Message)"
  }
  throw
}
finally {
  Stop-Transcript | Out-Null
}
