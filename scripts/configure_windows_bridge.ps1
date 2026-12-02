$ErrorActionPreference = "Stop"
$newline = [Environment]::NewLine
$runnerDir = Join-Path $PSScriptRoot "..\windows\runner"
$cmakePath = Join-Path $runnerDir "CMakeLists.txt"
$windowPath = Join-Path $runnerDir "flutter_window.cpp"
$win32WindowPath = Join-Path $runnerDir "win32_window.cpp"
if (-not (Test-Path $cmakePath) -or -not (Test-Path $windowPath)) { throw "Flutter Windows runner files were not generated." }
$cmake = Get-Content -Raw $cmakePath
if ($cmake -notmatch '"xp_printer_bridge.cpp"') {
  $needle = '  "flutter_window.cpp"'
  if (-not $cmake.Contains($needle)) { throw "Could not locate flutter_window.cpp in runner CMakeLists." }
  $cmake = $cmake.Replace($needle, $needle + $newline + '  "xp_printer_bridge.cpp"')
  Set-Content -Path $cmakePath -Value $cmake -Encoding utf8
}
if ($cmake -notmatch 'winspool\.lib') {
  Add-Content -Path $cmakePath -Value ($newline + 'target_link_libraries(${BINARY_NAME} PRIVATE winspool.lib advapi32.lib setupapi.lib)' + $newline) -Encoding utf8
} elseif ($cmake -notmatch 'setupapi\.lib') {
  Add-Content -Path $cmakePath -Value ($newline + 'target_link_libraries(${BINARY_NAME} PRIVATE setupapi.lib)' + $newline) -Encoding utf8
}

# Runner.rc resolves resource paths from the generated runner build directory.
# Copy both icon names there during CMake configure, before the RC compiler runs.
$iconResourceCopy = @'
# XP-P323B: stage shared icons where the Windows resource compiler resolves them.
file(MAKE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/resources")
foreach(_xp_icon app_icon.ico bpp_icon.ico)
  set(_xp_icon_source "${CMAKE_CURRENT_SOURCE_DIR}/resources/${_xp_icon}")
  if(EXISTS "${_xp_icon_source}")
    configure_file("${_xp_icon_source}" "${CMAKE_CURRENT_BINARY_DIR}/resources/${_xp_icon}" COPYONLY)
  endif()
endforeach()
'@
if ($cmake -notmatch 'XP-P323B: stage shared icons') {
  Add-Content -Path $cmakePath -Value ($newline + $iconResourceCopy + $newline) -Encoding utf8
}
$window = Get-Content -Raw $windowPath
if ($window -notmatch '#include "xp_printer_bridge.h"') {
  $window = $window.Replace('#include "flutter_window.h"', '#include "flutter_window.h"' + $newline + $newline + '#include "xp_printer_bridge.h"')
}
if ($window -notmatch 'RegisterXpPrinterBridge') {
  $needle = '  RegisterPlugins(flutter_controller_->engine());'
  if (-not $window.Contains($needle)) { throw "Could not locate RegisterPlugins in flutter_window.cpp." }
  $window = $window.Replace($needle, $needle + $newline + '  RegisterXpPrinterBridge(flutter_controller_->engine()->messenger());')
}
# Hide only the first-frame show operation for silent print invocations.
# Normal application launches retain the generated Flutter window behavior.
$hiddenGuard = 'wcsstr(::GetCommandLineW(), L"--direct-print-hidden")'
if ($window -notmatch [regex]::Escape($hiddenGuard)) {
  $showCall = $null
  if ($window.Contains('this->Show();')) { $showCall = 'this->Show();' }
  elseif ($window.Contains('Win32Window::Show();')) { $showCall = 'Win32Window::Show();' }
  if ($null -ne $showCall) {
    if ($window -notmatch '#include <cwchar>') {
      $window = $window.Replace('#include "flutter_window.h"', '#include "flutter_window.h"' + $newline + '#include <cwchar>')
    }
    $replacement = 'if (' + $hiddenGuard + ' == nullptr) {' + $newline + '    ' + $showCall + $newline + '  }'
    $window = $window.Replace($showCall, $replacement)
  } else {
    # Compatibility fallback for runner templates that show the HWND directly.
    if (-not (Test-Path $win32WindowPath)) { throw "Could not locate a Flutter first-frame show call, and win32_window.cpp is missing." }
    $win32Window = Get-Content -Raw $win32WindowPath
    $showPattern = '(?m)^([ \t]*)(?:::)?ShowWindow\(window_handle_,\s*SW_[A-Z_]+\);'
    if ($win32Window -notmatch $showPattern) { throw "Could not locate the native ShowWindow(window_handle_, SW_...) call." }
    if ($win32Window -notmatch '#include <cwchar>') {
      $win32Window = [regex]::Replace($win32Window, '(?m)^(#include [^\r\n]+)', ('$1' + $newline + '#include <cwchar>'), 1)
    }
    $win32Window = [regex]::Replace($win32Window, $showPattern, {
      param($match)
      $indent = $match.Groups[1].Value
      $indent + 'if (' + $hiddenGuard + ' == nullptr) {' + $newline + $indent + '  ' + $match.Value.Trim() + $newline + $indent + '}'
    }, 1)
    Set-Content -Path $win32WindowPath -Value $win32Window -Encoding utf8
  }
}
Set-Content -Path $windowPath -Value $window -Encoding utf8
Write-Host "XP-P323B native Windows bridge and silent-print window mode integrated."
