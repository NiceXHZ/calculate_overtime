#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
project_dir="$PWD"
output_dir="${1:-$project_dir/build}"
mkdir -p "$output_dir"
output_dir="$(cd "$output_dir" && pwd)"
work_dir="$(mktemp -d)"
trap 'rm -rf "$work_dir"' EXIT

xcodegen generate
xcodebuild -project Overtime.xcodeproj -scheme Overtime -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath "$work_dir/derived" \
  CODE_SIGNING_ALLOWED=NO build

mkdir -p "$work_dir/Payload"
app="$work_dir/Payload/Overtime.app"
ditto "$work_dir/derived/Build/Products/Release-iphoneos/Overtime.app" "$app"
extension="$app/PlugIns/OvertimeWidget.appex"

# AltStore uses the unlocalized name to register the app and its widget with Apple.
for bundle in "$app" "$extension"; do
    registration_name=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleDisplayName' "$bundle/Info.plist")
    if ! LC_ALL=C grep -Eq '^[A-Za-z0-9]+( [A-Za-z0-9]+)*$' <<< "$registration_name"; then
        printf 'Invalid AltStore registration name in %s: %s\n' "$bundle" "$registration_name" >&2
        exit 1
    fi
    /usr/libexec/PlistBuddy -c 'Print :CFBundleDisplayName' "$bundle/zh-Hans.lproj/InfoPlist.strings" >/dev/null
done

# Embed the intended capabilities so AltStore can read and re-sign both targets.
group=$(/usr/libexec/PlistBuddy -c 'Print :OvertimeAppGroup' "$app/Info.plist")
extension_group=$(/usr/libexec/PlistBuddy -c 'Print :OvertimeAppGroup' "$extension/Info.plist")
[[ "$group" == group.* && "$group" == "$extension_group" ]]
entitlements="$work_dir/AppGroup.entitlements"
python3 - "$group" "$entitlements" <<'PY'
import plistlib
import sys

with open(sys.argv[2], "wb") as file:
    plistlib.dump({"com.apple.security.application-groups": [sys.argv[1]]}, file)
PY
codesign --force --sign - --entitlements "$entitlements" --generate-entitlement-der "$extension"
codesign --force --sign - --entitlements "$entitlements" --generate-entitlement-der "$app"
codesign --verify --deep --strict "$app"

version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Info.plist")
ipa="$output_dir/overtime-tracker-$version.ipa"
rm -f "$ipa"
(cd "$work_dir" && ditto -c -k --keepParent Payload "$ipa")
printf '%s\n' "$ipa"
