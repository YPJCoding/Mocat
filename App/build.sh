#!/bin/zsh
set -euo pipefail

ROOT_DIR="${0:A:h:h}"
cd "$ROOT_DIR"

APP_NAME="Mocat"
APP_DIR="build/${APP_NAME}.app"
CONTENTS_DIR="${APP_DIR}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
HELPERS_DIR="${CONTENTS_DIR}/Helpers"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"
SOURCE_PLIST="App/Info.plist"
TUN_RUNNER_SRC="App/mocat-tun-runner.c"

plutil -lint "$SOURCE_PLIST" >/dev/null

ARCH_LIST=(${=ARCHS:-$(uname -m)})
BINARIES=()

for arch in "${ARCH_LIST[@]}"; do
    swift build -c release --arch "$arch"
    BIN_PATH="$(swift build -c release --arch "$arch" --show-bin-path)/${APP_NAME}"
    BINARIES+=("$BIN_PATH")
done

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$HELPERS_DIR" "${RESOURCES_DIR}/en.lproj" "${RESOURCES_DIR}/zh-Hans.lproj"

if (( ${#BINARIES[@]} > 1 )); then
    lipo -create "${BINARIES[@]}" -output "${MACOS_DIR}/${APP_NAME}"
    chmod 755 "${MACOS_DIR}/${APP_NAME}"
else
    install -m 755 "${BINARIES[1]}" "${MACOS_DIR}/${APP_NAME}"
fi

# Build tiny setuid-capable lifecycle helper for TUN mode (watches parent pipe EOF).
RUNNER_BINARIES=()
for arch in "${ARCH_LIST[@]}"; do
    RUNNER_OUT="$(mktemp -t mocat-tun-runner)"
    clang -O2 -Wall -Wextra -arch "$arch" "$TUN_RUNNER_SRC" -o "$RUNNER_OUT"
    RUNNER_BINARIES+=("$RUNNER_OUT")
done
if (( ${#RUNNER_BINARIES[@]} > 1 )); then
    lipo -create "${RUNNER_BINARIES[@]}" -output "${HELPERS_DIR}/mocat-tun-runner"
    chmod 755 "${HELPERS_DIR}/mocat-tun-runner"
else
    install -m 755 "${RUNNER_BINARIES[1]}" "${HELPERS_DIR}/mocat-tun-runner"
fi
rm -f "${RUNNER_BINARIES[@]}"

cp "$SOURCE_PLIST" "${CONTENTS_DIR}/Info.plist"
if [[ -f "App/Mocat.icns" ]]; then
    cp "App/Mocat.icns" "${RESOURCES_DIR}/Mocat.icns"
fi

if [[ -n "${VERSION:-}" ]]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${VERSION}" "${CONTENTS_DIR}/Info.plist"
fi

if [[ -n "${BUILD_NUMBER:-}" ]]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${BUILD_NUMBER}" "${CONTENTS_DIR}/Info.plist"
elif git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    GIT_COUNT="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
    /usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${GIT_COUNT}" "${CONTENTS_DIR}/Info.plist"
fi

printf 'APPL????' > "${CONTENTS_DIR}/PkgInfo"

SIGN_IDENTITY="${APP_IDENTITY:--}"
if [[ "$SIGN_IDENTITY" == "-" ]]; then
    codesign --force --sign - "$APP_DIR"
else
    codesign --force --sign "$SIGN_IDENTITY" --options runtime --timestamp "$APP_DIR"
fi

codesign --verify --deep --strict "$APP_DIR"
echo "Built ${ROOT_DIR}/${APP_DIR}"
