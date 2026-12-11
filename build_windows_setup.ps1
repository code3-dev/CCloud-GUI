<#
.SYNOPSIS
  Build CCloud GUI for Windows and create the Setup .exe.

.DESCRIPTION
  One script for this PC. It does all steps in order:
    1. Check tools: Flutter, Visual Studio 2022 C++ , Inno Setup 6.
    2. flutter pub get (uses the flutter-io.cn mirror; pub.dev is blocked here)
    3. flutter build windows --release
    4. Inno Setup: windows/installer/CCloud.iss -> ccloud_gui-setup.exe

  Needs once:
    - Flutter SDK: already at C:\src\flutter on this PC. If missing, download
      flutter_windows_<ver>-stable.zip from storage.googleapis.com via VPN proxy
      127.0.0.1:10808 and extract to C:\src (zip bundles Dart SDK + engine).
    - VS 2022 Build Tools, workload "Desktop development with C++": already here.
    - Inno Setup 6: already installed here (winget JRSoftware.InnoSetup).
  Network on this PC:
    - pub.dev TLS is intercepted -> script uses pub.flutter-io.cn mirror.
    - storage.googleapis.com is geo-blocked without VPN -> script sets proxy env.

  Run (PowerShell, normal user is OK, no admin needed):
    powershell -NoProfile -ExecutionPolicy Bypass -File .\build_windows_setup.ps1

  Optional switches:
    -SkipBuild    only rebuild the Setup .exe from the last Flutter build
    -FlutterDir   folder with Flutter if it is not in PATH (default: C:\src\flutter)

  Output:
    windows\installer\ccloud_gui-setup.exe

.NOTES
  App version 1.0.4 (pubspec.yaml). The Inno script reads version from
  windows\installer\CCloud.iss (MyAppVersion). Keep both the same.
#>
[CmdletBinding()]
param(
  [switch]$SkipBuild,
  [string]$FlutterDir = "C:\src\flutter"
)

$ErrorActionPreference = "Stop"

$Root       = $PSScriptRoot
$IssPath    = Join-Path $Root "windows\installer\CCloud.iss"
$ReleaseDir = Join-Path $Root "build\windows\x64\runner\Release"
$SetupExe   = Join-Path $Root "windows\installer\ccloud_gui-setup.exe"

function Find-Flutter {
  $cmd = Get-Command flutter -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }
  $p = Join-Path $FlutterDir "bin\flutter.bat"
  if (Test-Path $p) { return $p }
  return $null
}

function Find-ISCC {
  $cmd = Get-Command iscc -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }
  foreach ($p in @(
    "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe",
    "C:\Program Files (x86)\Inno Setup 6\ISCC.exe",
    "C:\Program Files\Inno Setup 6\ISCC.exe")) {
    if (Test-Path $p) { return $p }
  }
  return $null
}

function Test-VsCpp {
  $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
  if (-not (Test-Path $vswhere)) { return $false }
  $hit = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath 2>$null
  return [bool]$hit
}

Write-Host "== CCloud Windows Setup build ==" -ForegroundColor Cyan

# ---- 1. Tools -------------------------------------------------------------
$flutter = Find-Flutter
if (-not $flutter) {
  Write-Host ""
  Write-Host "MISSING: Flutter SDK" -ForegroundColor Red
  Write-Host "Install once:"
  Write-Host "  1) Download the Flutter Windows zip: https://docs.flutter.dev/get-started/install/windows"
  Write-Host "  2) Extract to C:\src\flutter  (so C:\src\flutter\bin\flutter.bat exists)"
  Write-Host "  3) Add C:\src\flutter\bin to PATH, or run this script with -FlutterDir C:\src\flutter"
  Write-Host "Network note: pub.dev is blocked on this PC. The script sets the"
  Write-Host "flutter-io.cn mirror for pub automatically."
  throw "Flutter not found. See above."
}
Write-Host "Flutter : $flutter"

if (-not (Test-VsCpp)) {
  Write-Host ""
  Write-Host "MISSING: Visual Studio 2022 C++ tools" -ForegroundColor Red
  Write-Host "Install VS 2022 Build Tools and select workload:"
  Write-Host "  Desktop development with C++"
  Write-Host "It must include: MSVC v143 tools and Windows 11 SDK (10.0.x)."
  throw "Visual Studio C++ tools not found. See above."
}
Write-Host "VS C++  : OK (VC.Tools.x86.x64 found)"

$iscc = Find-ISCC
if (-not $iscc) {
  Write-Host ""
  Write-Host "MISSING: Inno Setup 6" -ForegroundColor Red
  Write-Host "Install once (no admin needed for the per-user install):"
  Write-Host "  winget install --id JRSoftware.InnoSetup"
  Write-Host "or download from: https://jrsoftware.org/isdl.php"
  throw "Inno Setup (ISCC.exe) not found. See above."
}
Write-Host "Inno    : $iscc"

# ---- 2+3. Flutter build ---------------------------------------------------
if (-not $SkipBuild) {
  # pub.dev returns a TLS error on this network; the official mirror works.
  $env:PUB_HOSTED_URL           = "https://pub.flutter-io.cn"
  $env:FLUTTER_STORAGE_BASE_URL = "https://storage.flutter-io.cn"
  # Some Flutter downloads (storage.googleapis.com) are geo-blocked without VPN.
  # Route them through the local VPN proxy if it is running.
  $proxy = "http://127.0.0.1:10808"
  $env:HTTPS_PROXY = $proxy
  $env:HTTP_PROXY  = $proxy
  $env:ALL_PROXY   = $proxy

  Push-Location $Root
  try {
    Write-Host ""
    Write-Host "== flutter pub get ==" -ForegroundColor Cyan
    & $flutter pub get
    if ($LASTEXITCODE -ne 0) { throw "flutter pub get failed (exit $LASTEXITCODE)." }

    Write-Host ""
    Write-Host "== flutter build windows --release ==" -ForegroundColor Cyan
    & $flutter build windows --release
    if ($LASTEXITCODE -ne 0) { throw "flutter build windows failed (exit $LASTEXITCODE)." }
  } finally {
    Pop-Location
  }
} else {
  Write-Host ""
  Write-Host "SkipBuild: use the last build in build\windows\x64\runner\Release"
}

# ---- 4. Inno Setup --------------------------------------------------------
if (-not (Test-Path (Join-Path $ReleaseDir "ccloud_gui.exe"))) {
  throw "Release build not found: $ReleaseDir\ccloud_gui.exe - run without -SkipBuild first."
}
if (Test-Path $SetupExe) { Remove-Item $SetupExe -Force }

Write-Host ""
Write-Host "== Inno Setup: $IssPath ==" -ForegroundColor Cyan
& $iscc $IssPath
if ($LASTEXITCODE -ne 0) { throw "Inno Setup failed (exit $LASTEXITCODE)." }

if (-not (Test-Path $SetupExe)) {
  throw "Setup file was not created: $SetupExe"
}
$item = Get-Item $SetupExe
Write-Host ""
Write-Host "OK. Setup file:" -ForegroundColor Green
Write-Host "  $($item.FullName)"
Write-Host "  Size: $([math]::Round($item.Length/1MB,2)) MB"
