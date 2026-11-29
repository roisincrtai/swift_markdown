#!/bin/bash
set +x
set -euo pipefail
umask 077

usage() {
    cat <<'EOF'
Usage: distribute.sh [--package-only | --validate-only package.pkg]

The default builds, archives, and exports the Mac App Store package.
When all three API key settings are supplied, it also validates the package.

Environment:
  CETUS_STORE_TEAM_ID           Override the Apple Developer team selected in Xcode
  CETUS_STORE_KEY_ID            App Store Connect team API key ID
  CETUS_STORE_ISSUER_ID         App Store Connect issuer ID
  CETUS_STORE_KEY_PATH          Path to the .p8 key outside the repository
  CETUS_MARKDOWN_BUILD_NUMBER   Bundle build number (default: 2)
  CETUS_STORE_KEEP_LOGS         Set to 1 to retain private diagnostic logs

Packaging can use an account already signed in to Xcode.
--package-only skips validation.
Validation requires all three API key settings and an App Store Connect app record.
EOF
}

fail() {
    printf '%s\n' "$1" >&2
    exit 1
}

mode=auto
package=
case "${1:-}" in
    "") ;;
    --help|-h) usage; exit 0 ;;
    --package-only) [[ $# == 1 ]] || { usage >&2; exit 2; }; mode=package ;;
    --validate-only)
        [[ $# == 2 ]] || { usage >&2; exit 2; }
        mode=validate
        [[ "$2" == *.pkg && -f "$2" ]] || fail "Provide an existing installer package."
        package=$(cd -- "$(dirname -- "$2")" && pwd -P)/$(basename -- "$2")
        ;;
    *) usage >&2; exit 2 ;;
esac

root=$(cd -- "$(dirname -- "$0")/../../.." && pwd -P)
key_id=${CETUS_STORE_KEY_ID:-}
issuer=${CETUS_STORE_ISSUER_ID:-}
key=${CETUS_STORE_KEY_PATH:-}
if [[ "$mode" == validate || ( -n "$key_id" && -n "$issuer" && -n "$key" ) ]]; then
    [[ "$key_id" =~ ^[A-Z0-9]+$ && "$issuer" =~ ^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$ && -r "$key" ]] ||
        fail "Set the App Store Connect key ID, issuer ID, and readable private key path."
    key=$(/usr/bin/realpath "$key")
    [[ "$key" != "$root/"* ]] || fail "Keep the App Store Connect key outside the repository."
else
    key=
fi

team=${CETUS_STORE_TEAM_ID:-}
if [[ "$mode" != validate ]]; then
    if [[ -z "$team" ]]; then
        team=$(/usr/bin/defaults read com.apple.dt.Xcode IDEProvisioningTeamManagerLastSelectedTeamID 2>/dev/null) || team=
        if [[ ! "$team" =~ ^[A-Z0-9]{10}$ ]]; then
            team=$(/usr/bin/security find-identity -v -p codesigning 2>/dev/null |
                /usr/bin/sed -nE '/"Apple Distribution:/s/.* \(([A-Z0-9]{10})\)".*/\1/p' |
                /usr/bin/sort -u) || team=
        fi
    fi
    [[ "$team" =~ ^[A-Z0-9]{10}$ ]] ||
        fail "Select your Apple Developer team in Xcode or set CETUS_STORE_TEAM_ID to its team ID."
fi

work=$(/usr/bin/mktemp -d /tmp/cetus-markdown-store.XXXXXXXX)
cleanup() {
    if [[ "${CETUS_STORE_KEEP_LOGS:-}" == 1 ]]; then
        printf 'Private diagnostic logs: %s\n' "$work/logs" >&2
    else
        /bin/rm -rf "$work/logs"
    fi
    /bin/rm -rf "$work/archive.xcarchive" "$work/Products" "$work/export" "$work/private_keys" "$work/ExportOptions.plist"
    /bin/rmdir "$work" 2>/dev/null || true
}
trap cleanup EXIT
mkdir "$work/logs"
cd "$work"

run() {
    local phase=$1
    shift
    printf '%s\n' "$phase"
    if ! "$@" > "$work/logs/$phase.log" 2>&1; then
        fail "$phase failed. Set CETUS_STORE_KEEP_LOGS=1 to keep the diagnostic output locally."
    fi
}

validate() {
    mkdir "$work/private_keys"
    ln -s "$key" "$work/private_keys/AuthKey_$key_id.p8"
    run Validate /usr/bin/env API_PRIVATE_KEYS_DIR="$work/private_keys" /usr/bin/xcrun altool \
        --validate-app -f "$1" -t macos --apiKey "$key_id" --apiIssuer "$issuer"
    printf 'App Store validation passed.\n'
}

if [[ "$mode" == validate ]]; then
    validate "$package"
    exit 0
fi

artifacts="$root/build/artifacts/app-store"
project="$artifacts/CetusMarkdown.xcodeproj"
archive="$work/archive.xcarchive"
auth=(-allowProvisioningUpdates)
if [[ -n "$key" ]]; then
    auth+=(-authenticationKeyPath "$key" -authenticationKeyID "$key_id" -authenticationKeyIssuerID "$issuer")
fi

run Configure cmake -S "$root" --preset macos-app-store -DCMAKE_XCODE_GENERATE_SCHEME=ON \
    -DCETUS_MARKDOWN_BUILD_NUMBER="${CETUS_MARKDOWN_BUILD_NUMBER:-2}"
run Archive /usr/bin/xcodebuild -project "$project" -scheme CetusMarkdown -configuration Release \
    -destination 'generic/platform=macOS' -derivedDataPath "$artifacts/DerivedDataSigning" \
    -archivePath "$archive" "${auth[@]}" CETUS_STORE_APP_OUTPUT_DIR="$work/Products" \
    CETUS_STORE_SIGNING=YES DEVELOPMENT_TEAM="$team" archive

app="$archive/Products/Applications/Cetus Markdown.app"
info="$app/Contents/Info.plist"
[[ -f "$info" && "$(/usr/bin/plutil -extract CetusMarkdownAppStoreBuild raw "$info")" == true ]] ||
    fail "The archive did not contain the Mac App Store application."
run VerifyArchive /usr/bin/codesign --verify --deep --strict "$app"

/usr/bin/plutil -create xml1 "$work/ExportOptions.plist"
/usr/bin/plutil -insert method -string app-store-connect "$work/ExportOptions.plist"
/usr/bin/plutil -insert destination -string export "$work/ExportOptions.plist"
/usr/bin/plutil -insert teamID -string "$team" "$work/ExportOptions.plist"
/usr/bin/plutil -insert signingStyle -string automatic "$work/ExportOptions.plist"
run Export /usr/bin/xcodebuild -exportArchive -archivePath "$archive" -exportPath "$work/export" \
    -exportOptionsPlist "$work/ExportOptions.plist" "${auth[@]}"

shopt -s nullglob
packages=("$work/export/"*.pkg)
[[ "${#packages[@]}" == 1 ]] || fail "Xcode did not export exactly one installer package."
run VerifyPackage /usr/sbin/pkgutil --check-signature "${packages[0]}"

version=$(/usr/bin/plutil -extract CFBundleShortVersionString raw "$info")
build=$(/usr/bin/plutil -extract CFBundleVersion raw "$info")
dist="$root/build/dist/app-store"
mkdir -p "$dist"
package="$dist/Cetus-Markdown-$version-$build.pkg"
mv -f -- "${packages[0]}" "$package"
printf 'Store package: %s\n' "$package"
if [[ "$mode" == auto && -n "$key" ]]; then
    validate "$package"
fi
