# MAA — Native Platform Installers

[**MaaAssistantArknights**](https://github.com/MaaAssistantArknights/MaaAssistantArknights)
(MAA) is a one-click tool for the daily tasks of Arknights. Upstream publishes
only *portable* artifacts — a Windows `.zip`, a macOS `.dmg`, and Linux
`.AppImage` / `.tar.gz` — with no native installers.

This repository repackages those official prebuilt release archives into proper
per-platform installers. It does not compile MAA; it wraps the released binaries
with the standard packaging toolchain of each operating system.

## What gets built

| Platform | Architectures | Installer format | Tool |
| --- | --- | --- | --- |
| Windows | `amd64`, `arm64` | Inno Setup `.exe` setup | `ISCC` |
| macOS | universal | product-archive `.pkg` | `pkgbuild` + `productbuild` |
| Linux | `amd64`, `arm64` | `.deb` and `.rpm` | `dpkg-deb`, `rpmbuild` |

Published platform identifiers follow `<os>-<arch>` (`windows-amd64`,
`windows-arm64`, `linux-amd64`, `linux-arm64`, `darwin-universal`). The
architecture tokens each packaging ecosystem requires are derived in one place
(`.github/workflows/build.yml`, the build matrix):

| Target | Upstream asset | `.deb` arch | `.rpm` arch |
| --- | --- | --- | --- |
| `linux-amd64` | `…-linux-x86_64.tar.gz` | `amd64` | `x86_64` |
| `linux-arm64` | `…-linux-aarch64.tar.gz` | `arm64` | `aarch64` |

## How it works

`.github/workflows/build.yml` runs on a daily schedule and on demand:

1. **resolve** — reads the upstream latest release tag and compares it with this
   repository's latest release. Nothing is rebuilt when they already match.
2. **linux / windows / macos** — each job runs on its native runner, downloads the
   matching upstream archive, and produces installers with that platform's
   toolchain.
3. **publish** — collects every installer and creates or updates a GitHub release
   tagged with the upstream tag.

To build a specific version manually, run the workflow with the `version` input
set to an upstream tag (e.g. `v6.24.0`).

## Repository layout

```
packaging/
  deb/build.sh            # .deb via dpkg-deb (pure FHS layout)
  rpm/build.sh            # .rpm via rpmbuild (generated spec)
  windows/maa.iss         # Inno Setup installer script
  windows/*.isl           # Simplified/Traditional Chinese wizard translations
  windows/build.ps1       # extract win zip + compile with ISCC
  macos/build-pkg.sh      # .dmg -> .pkg via pkgbuild + productbuild
  LICENSE-MAA.txt         # upstream AGPL-3.0 text, bundled into every package
.github/workflows/build.yml
```

## Packaging details

- **Linux** — the self-contained runtime (the `maa` CLI plus its bundled shared
  libraries and `resource/`) is installed under `/opt/maa`, with a `/usr/bin/maa`
  launcher on `PATH`. `Depends: libc6` (Debian) / `Requires: glibc` (RPM); the
  rest of the libraries are bundled upstream.
- **Windows** — an [Inno Setup](https://jrsoftware.org/isinfo.php) installer that
  installs per user by default (under `%LOCALAPPDATA%\Programs\MAA`), so no
  administrator rights are needed. The **Select Additional Tasks** page offers a
  **Create a desktop shortcut** checkbox, off by default; the Start Menu entry is
  always created, and silent install is supported (`setup.exe /VERYSILENT`).
  The wizard runs in Simplified Chinese, Traditional Chinese, English, Japanese
  or Korean — the same five languages MAA itself ships. `ChineseSimplified.isl`
  and `ChineseTraditional.isl` are translations listed on
  <https://jrsoftware.org/files/istrans/> that the Inno Setup installer does not
  bundle, so they are vendored next to `maa.iss`; Japanese and Korean come from
  the compiler's own `Languages` directory. Pass `/LANG=` to `setup.exe` to pick
  one during a silent install (e.g. `/LANG=japanese`).
  The privileges dialog also allows a machine-wide install under
  `%ProgramFiles%\MAA`; `-AllUsers` makes that the compiled default.
- **macOS** — repackages `MAA.app` into `/Applications` as a system `.pkg` with the
  license shown on the Installer license page.

## Building locally

Each script takes its inputs through environment variables.

Debian / Ubuntu (`dpkg-deb`):

```bash
INPUT=MAA-v6.24.0-linux-x86_64.tar.gz \
VERSION=6.24.0 DEBARCH=amd64 OUTDIR=dist \
MAINTAINER="pkgship <you@example.com>" \
LICENSE=packaging/LICENSE-MAA.txt \
bash packaging/deb/build.sh
```

RPM (requires `rpmbuild`):

```bash
INPUT=MAA-v6.24.0-linux-x86_64.tar.gz \
VERSION=6.24.0 RPMARCH=x86_64 OUTDIR=dist \
LICENSE=packaging/LICENSE-MAA.txt \
bash packaging/rpm/build.sh
```

Windows (requires Inno Setup 6 or newer, which provides `ISCC.exe`):

```powershell
pwsh packaging/windows/build.ps1 -Version 6.24.0 -Arch amd64 `
  -InputZip MAA-v6.24.0-win-x64.zip -OutDir dist `
  -LicenseFile packaging/LICENSE-MAA.txt
```

Add `-AllUsers` to default to a machine-wide install, or `-FastCompress` for a
quick verification build.

macOS (requires Xcode Command Line Tools, run on macOS):

```bash
INPUT=MAA-v6.24.0-macos-universal.dmg VERSION=6.24.0 OUTDIR=dist \
LICENSE=packaging/LICENSE-MAA.txt \
bash packaging/macos/build-pkg.sh
```

## Notes

- Upstream MAA is licensed **AGPL-3.0**; every generated package bundles the
  upstream license text (`packaging/LICENSE-MAA.txt`).
- macOS `.pkg` signing and notarization require an Apple *Developer ID Installer*
  certificate. Set `MACOS_INSTALLER_IDENTITY` (referenced as the
  `MACOS_INSTALLER_IDENTITY` secret in the workflow) to sign; notarization is left
  to the release operator.
- The package maintainer identity is set by the `MAINTAINER` variable at the top of
  `.github/workflows/build.yml`.
