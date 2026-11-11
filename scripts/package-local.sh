#!/bin/bash
set -euo pipefail
project_root="$(cd "$(dirname "$0")/.." && pwd)"
product_path="${1:?Chemin de l’application compilée requis}"
package_root="$(mktemp -d "${TMPDIR%/}/notch-package.XXXXXX")"
app_path="$package_root/Notch.app"
mkdir -p "$project_root/dist"
ditto --norsrc --noextattr "$product_path" "$app_path"
xattr -cr "$app_path"
xcrun swiftc -O -module-cache-path "$package_root/ModuleCache" \
  "$project_root/Tools/AI/main.swift" -o "$app_path/Contents/Resources/notch-ai-bridge"
python3 - "$project_root/BrowserBridge" "$app_path/Contents/Resources/BrowserBridge" <<'PY_COPY'
import pathlib, shutil, sys
source, target = map(pathlib.Path, sys.argv[1:])
target.mkdir(parents=True, exist_ok=True)
for file in source.iterdir():
    if file.is_file(): shutil.copyfile(file, target / file.name)
PY_COPY
codesign --force --sign - "$app_path/Contents/Resources/notch-ai-bridge"
codesign --force --deep --sign - "$app_path"
codesign --verify --deep --strict "$app_path"
ditto --norsrc --noextattr "$app_path" "$project_root/dist/Notch.app"
ditto -c -k --norsrc --noextattr --keepParent "$app_path" "$project_root/dist/Notch-2.8.0-arm64.zip"
printf 'Application : %s\n' "$project_root/dist/Notch.app"
