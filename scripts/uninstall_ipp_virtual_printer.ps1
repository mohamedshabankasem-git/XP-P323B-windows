param([string]$PrinterName = "XP-P323B Virtual Printer")

$ErrorActionPreference = "Stop"
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = [Security.Principal.WindowsPrincipal]::new($identity)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw "Run this uninstall step as Administrator."
}

$printer = Get-Printer -Name $PrinterName -ErrorAction SilentlyContinue
if ($printer) {
    Remove-Printer -Name $PrinterName -ErrorAction Stop
    Write-Host "Removed '$PrinterName'."
}
else {
    Write-Host "The XP-P323B virtual queue is not installed."
}

# Stop only the IPP server sidecar. The physical Xprinter queue and driver are untouched.
Get-Process -Name "IppPrinter" -ErrorAction SilentlyContinue |
    Stop-Process -Force -ErrorAction SilentlyContinue
