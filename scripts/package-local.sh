#!/bin/bash
set -euo pipefail
project_root="$(cd "$(dirname "$0")/.." && pwd)"
product_path="${1:?Chemin de l’application compilée requis}"
package_root="$(mktemp -d "${TMPDIR%/}/notch-package.XXXXXX")"
app_path="$package_root/Notch.app"
mkdir -p "$project_root/dist"
ditto --norsrc --noextattr "$product_path" "$app_path"
xattr -cr "$app_path"
codesign --force --deep --sign - "$app_path"
codesign --verify --deep --strict "$app_path"
version="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app_path/Contents/Info.plist")"
executable="$(/usr/libexec/PlistBuddy -c 'Print CFBundleExecutable' "$app_path/Contents/Info.plist")"
architectures="$(lipo -archs "$app_path/Contents/MacOS/$executable")"
ditto -c -k --norsrc --noextattr --keepParent "$app_path" "$project_root/dist/Notch-$version-${architectures// /-}.zip"
# Replace the previous bundle rather than merging removed resources back in.
rm -rf "$project_root/dist/Notch.app"
ditto --norsrc --noextattr "$app_path" "$project_root/dist/Notch.app"
printf 'Application : %s\n' "$project_root/dist/Notch.app"
