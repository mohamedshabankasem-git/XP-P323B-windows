## IppPrinter

The Windows 22H2-compatible virtual printer uses the [IppPrinter](https://github.com/danielklecha/IppPrinter) IPP server.

- Upstream repository: https://github.com/danielklecha/IppPrinter
- Pinned commit: 0461712fffdc18df40524636f5d90d7a0cedc513
- License: MIT
- Source is checked out by the Windows CI workflow at the pinned commit and published as a self-contained x64 sidecar. It is not downloaded dynamically by the end-user installer.

The upstream LICENSE.txt and THIRD-PARTY-NOTICES.md are copied into the installed application folder with the sidecar.
