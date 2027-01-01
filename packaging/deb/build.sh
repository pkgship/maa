#!/usr/bin/env bash
# Build a Debian .deb from an upstream MAA linux-<arch>.tar.gz using dpkg-deb.
#
# Environment:
#   INPUT       path to MAA-<tag>-linux-<rustarch>.tar.gz (required)
#   VERSION     package version without leading "v", e.g. 6.24.0 (required)
#   DEBARCH     debian architecture: amd64 | arm64 | armhf | i386 (required)
#   OUTDIR      output directory (required)
#   MAINTAINER  maintainer "Name <email>" (required)
#   HOMEPAGE    project homepage (optional)
#   LICENSE     license text file to install as copyright (optional)
set -euo pipefail

: "${INPUT:?INPUT is required}"
: "${VERSION:?VERSION is required}"
: "${DEBARCH:?DEBARCH is required}"
: "${OUTDIR:?OUTDIR is required}"
: "${MAINTAINER:?MAINTAINER is required}"
HOMEPAGE="${HOMEPAGE:-https://github.com/MaaAssistantArknights/MaaAssistantArknights}"
LICENSE="${LICENSE:-}"

PKGNAME="maa"
ENTRY="maa"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

echo "Extracting $INPUT"
mkdir -p "$work/tree"
tar -xzf "$INPUT" -C "$work/tree"

pkg="$work/pkg"
mkdir -p "$pkg/DEBIAN" \
         "$pkg/opt/maa" \
         "$pkg/usr/bin" \
         "$pkg/usr/share/doc/$PKGNAME"

# Runtime tree (self-contained: binary + bundled shared libraries + resources).
cp -a "$work/tree/." "$pkg/opt/maa/"
chmod 0755 "$pkg/opt/maa/$ENTRY"

if [ ! -f "$pkg/opt/maa/$ENTRY" ]; then
  echo "error: expected executable $ENTRY in archive" >&2
  exit 1
fi

# PATH launcher that points the loader at the bundled libraries.
cat > "$pkg/usr/bin/$ENTRY" <<EOF
#!/bin/sh
# Launcher for MaaAssistantArknights installed under /opt/maa
export LD_LIBRARY_PATH="/opt/maa\${LD_LIBRARY_PATH:+:\$LD_LIBRARY_PATH}"
exec /opt/maa/$ENTRY "\$@"
EOF
chmod 0755 "$pkg/usr/bin/$ENTRY"

# Documentation / license.
if [ -n "$LICENSE" ] && [ -f "$LICENSE" ]; then
  cp "$LICENSE" "$pkg/usr/share/doc/$PKGNAME/copyright"
else
  printf 'MaaAssistantArknights is licensed under AGPL-3.0.\nSee https://github.com/MaaAssistantArknights/MaaAssistantArknights\n' \
    > "$pkg/usr/share/doc/$PKGNAME/copyright"
fi
{
  echo "MaaAssistantArknights ${VERSION}"
  echo
  echo "This package repackages the official prebuilt release runtime."
  echo "Upstream: ${HOMEPAGE}"
} > "$pkg/usr/share/doc/$PKGNAME/README"

installed_kib="$(du -sk "$pkg/opt/maa" | cut -f1)"

cat > "$pkg/DEBIAN/control" <<EOF
Package: $PKGNAME
Version: $VERSION
Section: utils
Priority: optional
Architecture: $DEBARCH
Installed-Size: $installed_kib
Maintainer: $MAINTAINER
Depends: libc6
Homepage: $HOMEPAGE
Description: Arknights assistant (MaaAssistantArknights)
 MaaAssistantArknights (MAA) is a one-click tool for the daily tasks of
 Arknights, supporting all clients. This package installs the official
 prebuilt command-line runtime repackaged from the upstream release.
EOF

# md5sums for every data file (paths relative to root, excluding DEBIAN/).
(
  cd "$pkg"
  find . -type f -not -path './DEBIAN/*' -printf '%P\n' | LC_ALL=C sort | while IFS= read -r f; do
    printf '%s  %s\n' "$(md5sum "$f" | cut -d' ' -f1)" "$f"
  done > DEBIAN/md5sums
)

mkdir -p "$OUTDIR"
out="$OUTDIR/${PKGNAME}_${VERSION}_${DEBARCH}.deb"
dpkg-deb --build --root-owner-group "$pkg" "$out"

echo "Built $out"
