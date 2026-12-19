#!/usr/bin/env bash
# Build on a clean macOS runner. Neither mode installs or launches the product.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(uname -s)" != Darwin || "$(sw_vers -productVersion)" != 27.* || "$(uname -m)" != arm64 ]]; then
    echo "Mac-Bar needs an Apple silicon Mac running macOS 27." >&2
    exit 1
fi
sw_vers
xcodebuild -version
[[ "$(xcrun --sdk macosx --show-sdk-version)" == 27.* ]]
work=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/mac-bar.XXXXXXXX")
export MENU_BAR_MODEL_PATH="$PWD/packages/MenuBarModel"
common=(
    -project Thaw.xcodeproj -scheme Thaw -destination 'platform=macOS,arch=arm64'
    -derivedDataPath "$work/DerivedData" -onlyUsePackageVersionsFromResolvedFile
    COMPILER_INDEX_STORE_ENABLE=NO
)

case "${1:-}" in
    test)
        sh scripts/lint.sh --strict
        sh scripts/test-packages.sh MenuBarModel ThawBar
        xcodebuild test -quiet "${common[@]}" THAW_SKIP_XCODE_LINT=1 \
            CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO \
            -resultBundlePath "$work/ThawTests.xcresult"
        xcrun xcresulttool get test-results summary --path "$work/ThawTests.xcresult"
        exit 0
        ;;
    dmg) ;;
    *) echo "Usage: bash scripts/mac-bar.sh test|dmg" >&2; exit 2 ;;
esac

# Use the project's local signing settings and a distinct bundle ID for the fork.
xcodebuild build -quiet "${common[@]}" -configuration Release \
    THAW_BUNDLE_ID_SUFFIX=.macbar "THAW_PRODUCT_NAME_SUFFIX= Mac-Bar" \
    DEVELOPMENT_TEAM= CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- \
    PROVISIONING_PROFILE_SPECIFIER= RUNTIME_EXCEPTION_DISABLE_LIBRARY_VALIDATION=YES
name="Thaw Mac-Bar.app"
app="$work/DerivedData/Build/Products/Release/$name"
stage="$work/image"
mkdir -p "$stage" "$work/mount" build/mac-bar
ditto "$app" "$stage/$name"
ln -s /Applications "$stage/Applications"
cp LICENSE LICENSE-EXCEPTION CREDITS.md "$stage/"
sha=$(git rev-parse --short=12 HEAD)
printf 'Source: https://github.com/Gurara-nya/Mac-Bar/tree/%s\nAd hoc signed for testing on macOS 27 (Apple silicon).\n' \
    "$(git rev-parse HEAD)" > "$stage/Build.txt"
image="Mac-Bar-macOS27-arm64-$sha.dmg"
hdiutil create -quiet -volname "Mac-Bar" -srcfolder "$stage" -format UDZO -fs HFS+ "$work/$image"
hdiutil verify "$work/$image"
hdiutil attach -readonly -nobrowse -mountpoint "$work/mount" "$work/$image"
trap 'hdiutil detach "$work/mount"' EXIT
mounted="$work/mount/$name"
plist="$mounted/Contents/Info.plist"
[[ "$(readlink "$work/mount/Applications")" == /Applications ]]
[[ "$(plutil -extract CFBundleIdentifier raw "$plist")" == com.stonerl.Thaw.macbar ]]
exe=$(plutil -extract CFBundleExecutable raw "$plist")
lipo "$mounted/Contents/MacOS/$exe" -verify_arch arm64
codesign --verify --deep --strict --verbose=2 "$mounted"
hdiutil detach "$work/mount"
trap - EXIT
mv "$work/$image" build/mac-bar/
cd build/mac-bar
shasum -a 256 "$image" | tee "$image.sha256"
shasum -a 256 -c "$image.sha256"
