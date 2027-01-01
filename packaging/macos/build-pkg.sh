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

# Place the component package where productbuild can find it by identifier, and
# describe it with a distribution so an optional license page can be shown.
pkgpath="$work/pkgpath"
mkdir -p "$pkgpath"
cp "$comp" "$pkgpath/"

license_line=""
res_args=()
if [ -n "$LICENSE" ] && [ -f "$LICENSE" ]; then
  res="$work/resources"
  mkdir -p "$res"
  cp "$LICENSE" "$res/LICENSE"
  license_line='  <license file="LICENSE"/>'
  res_args=(--resources "$res")
fi

cat > "$work/distribution.xml" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
  <title>MaaAssistantArknights ${VERSION}</title>
  <options customize="never" require-scripts="false"/>
  <domains enable_localSystem="true"/>
${license_line}
  <choices-outline>
    <line choice="default">
      <line choice="${IDENTIFIER}"/>
    </line>
  </choices-outline>
  <choice id="default"/>
  <choice id="${IDENTIFIER}" visible="false">
    <pkg-ref id="${IDENTIFIER}"/>
  </choice>
  <pkg-ref id="${IDENTIFIER}" version="${VERSION}" onConclusion="none">maa-component.pkg</pkg-ref>
</installer-gui-script>
EOF

# Prefer the distribution build (with the license page); fall back to a plain
# product archive so a .pkg is always produced.
if productbuild ${sign_args[@]+"${sign_args[@]}"} \
                --distribution "$work/distribution.xml" \
                ${res_args[@]+"${res_args[@]}"} \
                --package-path "$pkgpath" \
                "$out"; then
  :
else
  echo "warning: productbuild --distribution failed; falling back to --package" >&2
  rm -f "$out"
  productbuild ${sign_args[@]+"${sign_args[@]}"} --package "$comp" "$out"
fi

echo "Built $out"
