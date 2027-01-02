<#
.SYNOPSIS
  Build a Windows installer with Inno Setup from an upstream MAA win-<arch>.zip.

.DESCRIPTION
  Extracts the portable archive, then compiles packaging/windows/maa.iss with
  Inno Setup's command-line compiler (ISCC.exe) to produce
  MAA-<version>-windows-<arch>-setup.exe.
  The installer is per-user by default (no elevation, installs under
  %LOCALAPPDATA%\Programs); pass -AllUsers for a machine-wide installer.

.PARAMETER Version
  MAA version without the leading "v" (e.g. 6.24.0).

.PARAMETER Arch
  amd64 or arm64.

.PARAMETER InputZip
  Path to the downloaded MAA-*-win-*.zip.

.PARAMETER OutDir
  Directory to write the installer into.

.PARAMETER Iscc
  Path to ISCC.exe. Discovered from a standard Inno Setup installation when omitted.

.PARAMETER LicenseFile
  Optional license text shown on the license page.

.PARAMETER FastCompress
  Use lzma2/fast instead of lzma2/max. Much faster, useful for verification builds.

.PARAMETER AllUsers
  Build a machine-wide installer (Program Files) instead of the default per-user one.
#>
param(
  [Parameter(Mandatory = $true)][string]$Version,
  [Parameter(Mandatory = $true)][string]$Arch,
  [Parameter(Mandatory = $true)][string]$InputZip,
  [Parameter(Mandatory = $true)][string]$OutDir,
  [string]$Iscc = "",
  [string]$LicenseFile = "",
  [switch]$FastCompress,
  [switch]$AllUsers
)

$ErrorActionPreference = "Stop"

function Find-Iscc {
  param([string]$Explicit)

  if ($Explicit) {
    if (-not (Test-Path $Explicit)) { throw "ISCC.exe not found at $Explicit" }
    return (Resolve-Path $Explicit).Path
  }
  if ($env:INNO_SETUP_ISCC -and (Test-Path $env:INNO_SETUP_ISCC)) {
    return (Resolve-Path $env:INNO_SETUP_ISCC).Path
  }
  $perUser = Join-Path $env:LOCALAPPDATA "Programs"
  foreach ($root in @(${env:ProgramFiles(x86)}, $env:ProgramFiles, $perUser)) {
    if (-not $root) { continue }
    $dirs = Get-ChildItem -Path $root -Directory -Filter "Inno Setup*" -ErrorAction SilentlyContinue |
            Sort-Object Name -Descending
    foreach ($dir in $dirs) {
      $candidate = Join-Path $dir.FullName "ISCC.exe"
      if (Test-Path $candidate) { return $candidate }
    }
  }
  $cmd = Get-Command "iscc.exe" -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }

  throw "ISCC.exe not found. Install Inno Setup (https://jrsoftware.org/isdl.php) or pass -Iscc."
}

$iscc = Find-Iscc -Explicit $Iscc
Write-Host "Using $iscc"

$iss = Join-Path $PSScriptRoot "maa.iss"

# The [Languages] section loads these files, so a missing copy is a build error.
# The two Chinese translations ship next to maa.iss because Inno Setup does not
# bundle them; Japanese and Korean are read from the compiler's Languages folder.
$languageFiles = @(
  (Join-Path $PSScriptRoot "ChineseSimplified.isl"),
  (Join-Path $PSScriptRoot "ChineseTraditional.isl"),
  (Join-Path (Split-Path $iscc -Parent) "Languages\Japanese.isl"),
  (Join-Path (Split-Path $iscc -Parent) "Languages\Korean.isl")
)
foreach ($file in $languageFiles) {
  if (-not (Test-Path $file)) {
    throw "Setup language file is missing: $file"
  }
}

$null = New-Item -ItemType Directory -Force -Path $OutDir
$stage = Join-Path ([System.IO.Path]::GetTempPath()) ("maa-win-" + [guid]::NewGuid().ToString("N"))

$saved = @{}

function Set-Env([string]$Name, $Value) {
  $script:saved[$Name] = [Environment]::GetEnvironmentVariable($Name, "Process")
  [Environment]::SetEnvironmentVariable($Name, $Value, "Process")
}

try {
  Write-Host "Extracting $InputZip"
  Expand-Archive -Path $InputZip -DestinationPath $stage -Force

  if (-not (Test-Path (Join-Path $stage "MAA.exe"))) {
    throw "MAA.exe not found in extracted archive at $stage"
  }

  Set-Env "MAA_VERSION" $Version
  Set-Env "MAA_ARCH" $Arch
  Set-Env "MAA_SRC_DIR" $stage
  Set-Env "MAA_OUT_DIR" $OutDir

  if ($LicenseFile -and (Test-Path $LicenseFile)) {
    Set-Env "MAA_LICENSE" (Resolve-Path $LicenseFile).Path
  }
  else {
    Set-Env "MAA_LICENSE" ""
  }

  $isccArgs = @()
  if ($FastCompress) { $isccArgs += "/DFastCompress" }
  if ($AllUsers) { $isccArgs += "/DAllUsers" }
  $isccArgs += $iss

  Write-Host "Compiling installer..."
  & $iscc @isccArgs
  if ($LASTEXITCODE -ne 0) { throw "ISCC exited with code $LASTEXITCODE" }

  $outFile = Join-Path $OutDir "MAA-$Version-windows-$Arch-setup.exe"
  if (-not (Test-Path $outFile)) { throw "ISCC reported success but $outFile is missing" }

  $size = (Get-Item $outFile).Length
  Write-Host ("Built {0} ({1:N0} bytes)" -f $outFile, $size)
  # Emit the path as the last line for callers to capture.
  Write-Output $outFile
}
finally {
  foreach ($name in $saved.Keys) {
    [Environment]::SetEnvironmentVariable($name, $saved[$name], "Process")
  }
  if (Test-Path $stage) { Remove-Item -Recurse -Force $stage -ErrorAction SilentlyContinue }
}
