#!/usr/bin/env bash
# Build an RPM from an upstream MAA linux-<arch>.tar.gz using rpmbuild.
# The archive ships prebuilt binaries, so no compilation happens: rpmbuild only
# assembles and labels the package for the requested architecture.
#
# Environment:
#   INPUT       path to MAA-<tag>-linux-<rustarch>.tar.gz (required)
#   VERSION     package version without leading "v" (required)
#   RPMARCH     rpm architecture: x86_64 | aarch64 | armv7hl | i386 (required)
#   OUTDIR      output directory (required)
#   HOMEPAGE    project homepage (optional)
#   LICENSE     license text file (optional; AGPL-3.0 notice used otherwise)
set -euo pipefail

: "${INPUT:?INPUT is required}"
: "${VERSION:?VERSION is required}"
: "${RPMARCH:?RPMARCH is required}"
: "${OUTDIR:?OUTDIR is required}"
HOMEPAGE="${HOMEPAGE:-https://github.com/MaaAssistantArknights/MaaAssistantArknights}"
LICENSE="${LICENSE:-}"

PKGNAME="maa"
ENTRY="maa"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

echo "Extracting $INPUT"
mkdir -p "$work/tree"
tar -xzf "$INPUT" -C "$work/tree"

if [ ! -f "$work/tree/$ENTRY" ]; then
  echo "error: expected executable $ENTRY in archive" >&2
  exit 1
fi

cat > "$work/launcher" <<EOF
#!/bin/sh
# Launcher for MaaAssistantArknights installed under /opt/maa
export LD_LIBRARY_PATH="/opt/maa\${LD_LIBRARY_PATH:+:\$LD_LIBRARY_PATH}"
exec /opt/maa/$ENTRY "\$@"
EOF

if [ -n "$LICENSE" ] && [ -f "$LICENSE" ]; then
  cp "$LICENSE" "$work/LICENSE"
else
  printf 'MaaAssistantArknights is licensed under AGPL-3.0.\nSee https://github.com/MaaAssistantArknights/MaaAssistantArknights\n' > "$work/LICENSE"
fi

top="$work/rpm"
mkdir -p "$top"/{BUILD,BUILDROOT,RPMS,SOURCES,SPECS,SRPMS}
spec="$top/SPECS/$PKGNAME.spec"

cat > "$spec" <<EOF
Name: $PKGNAME
Version: $VERSION
Release: 1
Summary: Arknights assistant (MaaAssistantArknights)
License: AGPL-3.0-only
URL: $HOMEPAGE
AutoReqProv: no
Requires: glibc
%global debug_package %{nil}
%global __os_install_post %{nil}
%global __strip /bin/true

%description
MaaAssistantArknights (MAA) is a one-click tool for the daily tasks of
Arknights, supporting all clients. This package installs the official
prebuilt command-line runtime repackaged from the upstream release.

%prep
%build
%install
rm -rf %{buildroot}
install -d %{buildroot}/opt/maa
cp -a "$work/tree/." %{buildroot}/opt/maa/
chmod 0755 %{buildroot}/opt/maa/$ENTRY
install -d %{buildroot}/usr/bin
install -m 0755 "$work/launcher" %{buildroot}/usr/bin/maa
install -d %{buildroot}/usr/share/licenses/maa
install -m 0644 "$work/LICENSE" %{buildroot}/usr/share/licenses/maa/LICENSE

%files
/opt/maa
/usr/bin/maa
/usr/share/licenses/maa/LICENSE

%changelog
* $(date -u '+%a %b %d %Y') pkgship - $VERSION-1
- Repackaged from MaaAssistantArknights $VERSION
EOF

rpmbuild -bb --target "$RPMARCH" --define "_topdir $top" "$spec"

built="$(find "$top/RPMS" -name '*.rpm' -type f | head -n1)"
if [ -z "$built" ]; then
  echo "error: rpmbuild produced no package" >&2
  exit 1
fi

mkdir -p "$OUTDIR"
out="$OUTDIR/${PKGNAME}-${VERSION}-1.${RPMARCH}.rpm"
cp "$built" "$out"
echo "Built $out"
