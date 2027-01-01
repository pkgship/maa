#!/usr/bin/env bash
# Build a macOS product-archive .pkg from the upstream MAA .dmg using the
# native pkgbuild + productbuild tools. Repackages MAA.app into /Applications.
#
# Environment:
#   INPUT                path to MAA-<tag>-macos-universal.dmg (required)
#   VERSION              version without leading "v" (required)
#   OUTDIR               output directory (required)
#   LICENSE              license text shown on the Installer license page (optional)
#   INSTALLER_IDENTITY   "Developer ID Installer: ..." to sign the product (optional)
set -euo pipefail

: "${INPUT:?INPUT is required}"
: "${VERSION:?VERSION is required}"
: "${OUTDIR:?OUTDIR is required}"
LICENSE="${LICENSE:-}"
INSTALLER_IDENTITY="${INSTALLER_IDENTITY:-}"

APP_NAME="MAA.app"
IDENTIFIER="io.github.maaassistantarknights.maa"

work="$(mktemp -d)"
mnt="$work/mnt"
mkdir -p "$mnt"

cleanup() {
  hdiutil detach "$mnt" -quiet >/dev/null 2>&1 || true
  rm -rf "$work"
}
trap cleanup EXIT

echo "Mounting $INPUT"
hdiutil attach -nobrowse -readonly -mountpoint "$mnt" "$INPUT" >/dev/null

if [ ! -d "$mnt/$APP_NAME" ]; then
  echo "error: $APP_NAME not found in disk image" >&2
  exit 1
fi

mkdir -p "$work/root/Applications"
cp -R "$mnt/$APP_NAME" "$work/root/Applications/"
hdiutil detach "$mnt" -quiet

comp="$work/maa-component.pkg"
pkgbuild --root "$work/root" \
         --identifier "$IDENTIFIER" \
         --version "$VERSION" \
         --install-location "/" \
         "$comp"

mkdir -p "$OUTDIR"
out="$OUTDIR/MAA-${VERSION}-darwin-universal.pkg"

# --sign is added only when signing. The array may stay empty, so it is expanded
# with the "${arr[@]+...}" idiom to stay safe under `set -u` on macOS's bash 3.2.
sign_args=()
if [ -n "$INSTALLER_IDENTITY" ]; then
  sign_args+=(--sign "$INSTALLER_IDENTITY")
fi

if [ -n "$LICENSE" ] && [ -f "$LICENSE" ]; then
  res="$work/resources"
  mkdir -p "$res"
  cp "$LICENSE" "$res/LICENSE"
  cat > "$work/distribution.xml" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="1">
  <title>MaaAssistantArknights ${VERSION}</title>
  <options customize="never" require-scripts="false" hostArchitectures="x86_64,arm64"/>
  <license file="LICENSE"/>
  <pkg-ref id="${IDENTIFIER}"/>
  <choices-outline>
    <line choice="default"/>
  </choices-outline>
  <choice id="default" visible="false">
    <pkg-ref id="${IDENTIFIER}"/>
  </choice>
</installer-gui-script>
EOF
  productbuild ${sign_args[@]+"${sign_args[@]}"} \
               --distribution "$work/distribution.xml" \
               --resources "$res" \
               --package "$comp" \
               "$out"
else
  productbuild ${sign_args[@]+"${sign_args[@]}"} --package "$comp" "$out"
fi

echo "Built $out"
