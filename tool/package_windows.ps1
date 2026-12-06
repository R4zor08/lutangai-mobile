<#
.SYNOPSIS
  Packages the LUTANGAI Windows x64 Release build into a portable distribution
  (.zip + unpacked folder + SHA-256 checksum) and builds the Inno Setup .exe
  installer if iscc.exe is installed.
#>
[CmdletBinding()]
param(
  [string]$Version = "1.0.0"
)

$ErrorActionPreference = "Stop"
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$BuildDir = Join-Path $RepoRoot "build\windows\x64\runner\Release"
$ExePath = Join-Path $BuildDir "lutangai.exe"

if (-not (Test-Path $ExePath)) {
  throw "Windows release binary not found at $ExePath. Run 'flutter build windows --release' first."
}

$RequiredFiles = @(
  "lutangai.exe",
  "flutter_windows.dll",
  "data\flutter_assets\AssetManifest.bin",
  "data\icudtl.dat",
  "data\app.so"
)

foreach ($Rel in $RequiredFiles) {
  $Target = Join-Path $BuildDir $Rel
  if (-not (Test-Path $Target)) {
    throw "Required Windows runtime asset missing: $Target"
  }
}

$ReleaseWinDir = Join-Path $RepoRoot "release\windows"
$StageName = "LUTANGAI-v$Version-windows-x64-portable"
$StageDir = Join-Path $ReleaseWinDir $StageName
$ZipPath = Join-Path $ReleaseWinDir "$StageName.zip"

if (Test-Path $StageDir) { Remove-Item $StageDir -Recurse -Force }
if (Test-Path $ZipPath) { Remove-Item $ZipPath -Force }
New-Item -ItemType Directory -Path $StageDir -Force | Out-Null

Copy-Item -Path (Join-Path $BuildDir "*") -Destination $StageDir -Recurse -Force

foreach ($Doc in @("USER_MANUAL.md", "INSTALLATION_GUIDE.md", "TROUBLESHOOTING.md", "RELEASE_NOTES.md")) {
  $DocPath = Join-Path $RepoRoot $Doc
  if (Test-Path $DocPath) {
    Copy-Item -Path $DocPath -Destination $StageDir -Force
  }
}

$ReadmeTxt = @"
LUTANGAI v$Version - Portable Windows x64 Edition
================================================

Quick Launch:
  1. Extract the entire ZIP archive to a writable folder (for example Desktop or C:\Games\LUTANGAI).
  2. Keep lutangai.exe alongside all *.dll files and the data\ directory.
  3. Double-click lutangai.exe to launch.
  4. On first multiplayer LAN host session, click "Allow access" in Windows Defender Firewall
     if prompted so devices on the same Wi-Fi/hotspot can connect.

Notes:
  - Requires 64-bit Windows 10 or Windows 11.
  - If launching on a clean Windows install fails with a missing VCRUNTIME140.dll / MSVCP140.dll,
    install the Microsoft Visual C++ 2015-2022 Redistributable (x64).
"@
Set-Content -Path (Join-Path $StageDir "README-WINDOWS.txt") -Value $ReadmeTxt -Encoding UTF8

Compress-Archive -Path (Join-Path $StageDir "*") -DestinationPath $ZipPath -CompressionLevel Optimal

$Hash = (Get-FileHash -Path $ZipPath -Algorithm SHA256).Hash.ToLowerInvariant()
Set-Content -Path "$ZipPath.sha256" -Value "$Hash  $(Split-Path $ZipPath -Leaf)" -Encoding ASCII

Write-Output "Packaged portable archive: $ZipPath"
Write-Output "SHA256: $Hash"

$Iscc = Get-Command iscc -ErrorAction SilentlyContinue
if ($Iscc) {
  $IssFile = Join-Path $RepoRoot "deploy\windows\lutangai.iss"
  & $Iscc.Source $IssFile
} else {
  Write-Output "Inno Setup (iscc) not installed; portable ZIP created and deploy\windows\lutangai.iss ready for installer compilation."
}
