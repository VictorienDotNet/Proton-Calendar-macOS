#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_NAME="Proton Calendar"
EXECUTABLE_NAME="ProtonCalendarWrapper"

DIST_DIR="${ROOT_DIR}/dist"
APP_DIR="${DIST_DIR}/${APP_NAME}.app"
CONTENTS_DIR="${APP_DIR}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

# Static icon shown in Finder / the bundled .icns. This is the "default"
# artwork (with a baked-in day number); the live Dock icon is rendered at
# runtime from package/BackgroundIcon.png instead.
ICON_PNG="${ROOT_DIR}/package/DefaultIcon.png"
# Base artwork (empty cutout) used by the app at runtime to draw the day number.
BACKGROUND_PNG="${ROOT_DIR}/package/BackgroundIcon.png"
PLIST_IN="${ROOT_DIR}/package/Info.plist"

echo "==> Building (release)…"
cd "${ROOT_DIR}"
swift build -c release

BIN="${ROOT_DIR}/.build/release/${EXECUTABLE_NAME}"
if [[ ! -f "${BIN}" ]]; then
  echo "ERROR: expected binary at ${BIN}" >&2
  exit 1
fi

echo "==> Assembling .app bundle…"
rm -rf "${APP_DIR}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

cp "${PLIST_IN}" "${CONTENTS_DIR}/Info.plist"
cp "${BIN}" "${MACOS_DIR}/${EXECUTABLE_NAME}"
chmod +x "${MACOS_DIR}/${EXECUTABLE_NAME}"

echo "==> Copying SwiftPM resource bundle(s)…"
shopt -s nullglob
for bundle in "${ROOT_DIR}/.build/release/"*.bundle; do
  cp -R "${bundle}" "${RESOURCES_DIR}/"
done
shopt -u nullglob

echo "==> Copying runtime base artwork (BackgroundIcon.png)…"
if [[ ! -f "${BACKGROUND_PNG}" ]]; then
  echo "ERROR: missing base artwork at ${BACKGROUND_PNG}" >&2
  exit 1
fi
cp "${BACKGROUND_PNG}" "${RESOURCES_DIR}/BackgroundIcon.png"

echo "==> Generating .icns from ${ICON_PNG##*/}…"
if [[ ! -f "${ICON_PNG}" ]]; then
  echo "ERROR: missing icon at ${ICON_PNG}" >&2
  exit 1
fi

ICONSET_DIR="${DIST_DIR}/AppIcon.iconset"
rm -rf "${ICONSET_DIR}"
mkdir -p "${ICONSET_DIR}"

declare -a SIZES=(16 32 64 128 256 512)
for size in "${SIZES[@]}"; do
  sips -z "${size}" "${size}" "${ICON_PNG}" --out "${ICONSET_DIR}/icon_${size}x${size}.png" >/dev/null
  sips -z "$((size*2))" "$((size*2))" "${ICON_PNG}" --out "${ICONSET_DIR}/icon_${size}x${size}@2x.png" >/dev/null
done
sips -z 1024 1024 "${ICON_PNG}" --out "${ICONSET_DIR}/icon_512x512@2x.png" >/dev/null

iconutil -c icns "${ICONSET_DIR}" -o "${RESOURCES_DIR}/AppIcon.icns"
rm -rf "${ICONSET_DIR}"

# Sign last: any change to the bundle afterwards invalidates the signature.
# SIGN_IDENTITY   "Developer ID Application: …" (defaults to an ad-hoc signature)
# NOTARY_PROFILE  profile saved with `xcrun notarytool store-credentials`
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
NOTARY_PROFILE="${NOTARY_PROFILE:-}"
ZIP_PATH="${DIST_DIR}/Proton-Calendar.zip"

if [[ -n "${NOTARY_PROFILE}" && "${SIGN_IDENTITY}" == "-" ]]; then
  echo "ERROR: notarization requires SIGN_IDENTITY to be a Developer ID" >&2
  exit 1
fi

echo "==> Signing (${SIGN_IDENTITY})…"
xattr -cr "${APP_DIR}"
if [[ "${SIGN_IDENTITY}" == "-" ]]; then
  codesign --force --sign - "${APP_DIR}"
else
  codesign --force --options runtime --timestamp --sign "${SIGN_IDENTITY}" "${APP_DIR}"
fi
codesign --verify --deep --strict "${APP_DIR}"

create_zip() {
  rm -f "${ZIP_PATH}"
  ditto -c -k --norsrc --keepParent "${APP_DIR}" "${ZIP_PATH}"
}

echo "==> Creating ${ZIP_PATH##*/}…"
create_zip

if [[ -n "${NOTARY_PROFILE}" ]]; then
  echo "==> Notarizing…"
  xcrun notarytool submit "${ZIP_PATH}" --keychain-profile "${NOTARY_PROFILE}" --wait
  xcrun stapler staple "${APP_DIR}"
  create_zip  # re-zip so the download includes the stapled ticket
else
  echo "NOTE: not notarized. Downloaders must allow the app in"
  echo "      System Settings > Privacy & Security > Open Anyway."
fi

echo "==> Done: ${APP_DIR}"
echo "    Upload: ${ZIP_PATH}"
echo "Tip: You can move it to /Applications."

