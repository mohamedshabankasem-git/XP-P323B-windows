# XP-P323B Windows virtual printer

## Current Windows 22H2-compatible implementation branch

This branch replaces the Windows 11 24H2-only Print Support Virtual Printer MSIX as the default installation path with a loopback-only IPP software printer.

### Architecture

1. A pinned, MIT-licensed IPP server is published as a self-contained x64 sidecar.
2. The server listens only on `http://127.0.0.1:631/ipp/print` and does not advertise itself through mDNS or expose a LAN endpoint.
3. Windows registers a normal IPP queue named **XP-P323B Virtual Printer** using the inbox IPP class driver.
4. Windows submits supported IPP document formats (PDF, PWG Raster, URF and common image formats) to the local server.
5. The server converts supported raster formats to PDF and saves jobs in the current user's local application-data folder.
6. The server launches the existing Flutter application with the resulting PDF path. The existing preview/direct-print preference and ESC/POS raster engine remain responsible for physical printing.

### Compatibility target

- Windows 11 22H2 (build 22621) and later x64.
- Does not require the Windows 11 24H2 Print Support Virtual Printer workflow.
- Does not install or replace a third-party printer driver, print processor, or port monitor.
- Does not modify the physical Xprinter XP-P323B queue or its USB001 port.

### Third-party dependency

The IPP server source is checked out at the immutable commit recorded in `third_party/README.md`. The upstream MIT license and third-party notices are included in the installed sidecar directory. The end-user installer does not download executable code.

### Installation flow

- Configure the IPP server for loopback-only HTTP, the XP-P323B queue name, the PDF jobs directory, and the Flutter post-process executable.
- Start the hidden server in the interactive user's session.
- Register the queue with `Add-Printer -IppURL http://127.0.0.1:631/ipp/print`.
- Add a per-user Startup shortcut so the local IPP endpoint is available after sign-in.
- On uninstall, remove only the queue named XP-P323B Virtual Printer and stop the IPP sidecar. The physical Xprinter queue is not touched.

### Verification gates

A successful CI build only proves that the Flutter app, IPP sidecar, and Setup.exe compile and package. It does not prove that Windows 22H2 accepts the local IPP endpoint or that every client negotiates a supported document format.

Required runtime checks on a clean Windows 11 22H2 machine:

1. Install Setup.exe and verify `Get-Printer -Name 'XP-P323B Virtual Printer'`.
2. Verify the queue uses Microsoft's inbox IPP driver and a local endpoint.
3. Print from Notepad, Word, Edge and a PDF viewer.
4. Confirm each accepted job creates a valid PDF and opens the existing Flutter preview.
5. Test multi-page jobs, Arabic text, images, cancellation, repeated jobs and 24-hour cleanup.
6. Test direct-print mode with the physical XP-P323B connected over USB and Bluetooth.
7. Verify uninstall removes only the virtual queue and leaves the physical Xprinter queue and driver unchanged.

The legacy MSIX implementation remains in `windows-virtual-printer/` for future Windows 11 24H2+ builds; it is no longer installed by this branch's Setup.exe.
