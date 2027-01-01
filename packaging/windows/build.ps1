<#
.SYNOPSIS
  Build a Windows NSIS installer from an upstream MAA win-<arch>.zip.

.DESCRIPTION
  Extracts the portable archive, then drives makensis over packaging/windows/maa.nsi
  to produce an installer named MAA-<version>-windows-<arch>-setup.exe.

.PARAMETER Version
  MAA version without the leading "v" (e.g. 6.24.0).

.PARAMETER Arch
  amd64 or arm64.

.PARAMETER InputZip
  Path to the downloaded MAA-*-win-*.zip.

.PARAMETER OutDir
  Directory to write the installer into.

.PARAMETER Makensis
  Path to makensis.exe (defaults to one on PATH).

.PARAMETER LicenseFile
  Optional license text shown on a license page.
#>
param(
  [Parameter(Mandatory = $true)][string]$Version,
  [Parameter(Mandatory = $true)][string]$Arch,
  [Parameter(Mandatory = $true)][string]$InputZip,
  [Parameter(Mandatory = $true)][string]$OutDir,
  [string]$Makensis = "makensis",
  [string]$LicenseFile = "",
  [switch]$FastCompress,
  [switch]$PerUser
)

$ErrorActionPreference = "Stop"

$scriptDir = $PSScriptRoot
$nsi = Join-Path $scriptDir "maa.nsi"
$null = New-Item -ItemType Directory -Force -Path $OutDir
$stage = Join-Path ([System.IO.Path]::GetTempPath()) ("maa-win-" + [guid]::NewGuid().ToString("N"))

try {
  Write-Host "Extracting $InputZip"
  Expand-Archive -Path $InputZip -DestinationPath $stage -Force

  if (-not (Test-Path (Join-Path $stage "MAA.exe"))) {
    throw "MAA.exe not found in extracted archive at $stage"
  }

  $outFile = Join-Path $OutDir "MAA-$Version-windows-$Arch-setup.exe"

  $makensisArgs = @(
    "-V2",
    "/DOUT_FILE=$outFile",
    "/DSRC_DIR=$stage",
    "/DAPP_VERSION=$Version",
    "/DAPP_EXE=MAA.exe"
  )
  if ($LicenseFile -and (Test-Path $LicenseFile)) {
    $makensisArgs += "/DLICENSE_FILE=$LicenseFile"
  }
  if ($FastCompress) { $makensisArgs += "/DFAST_COMPRESS" }
  if ($PerUser) { $makensisArgs += "/DPER_USER" }
  $makensisArgs += $nsi

  Write-Host "Running makensis..."
  & $Makensis @makensisArgs
  if ($LASTEXITCODE -ne 0) { throw "makensis exited with code $LASTEXITCODE" }
  if (-not (Test-Path $outFile)) { throw "makensis reported success but $outFile is missing" }

  $size = (Get-Item $outFile).Length
  Write-Host ("Built {0} ({1:N0} bytes)" -f $outFile, $size)
  # Emit the path as the last line for callers to capture.
  Write-Output $outFile
}
finally {
  if (Test-Path $stage) { Remove-Item -Recurse -Force $stage -ErrorAction SilentlyContinue }
}
