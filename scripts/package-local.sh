#!/bin/bash
set -euo pipefail
project_root="$(cd "$(dirname "$0")/.." && pwd)"
product_path="${1:?Chemin de l’application compilée requis}"
package_root="$(mktemp -d "${TMPDIR%/}/notch-package.XXXXXX")"
app_path="$package_root/Notch.app"
mkdir -p "$project_root/dist"
ditto --norsrc --noextattr "$product_path" "$app_path"
# Bundle the standalone engine, not the CodexBar application. No external app is required.
engine_root="$(bash "$project_root/scripts/vendor-ai-engine.sh")"
mkdir -p "$app_path/Contents/Helpers/AIUsageEngine"
ditto --norsrc --noextattr "$engine_root/CodexBarCLI" "$app_path/Contents/Helpers/AIUsageEngine/CodexBarCLI"
ditto --norsrc --noextattr "$engine_root/CodexBar_CodexBarCore.bundle" "$app_path/Contents/Helpers/AIUsageEngine/CodexBar_CodexBarCore.bundle"
ditto --norsrc --noextattr "$project_root/docs/third-party/AIUsageEngine" "$app_path/Contents/Resources/AIUsageEngineNotices"
handy_root="$(bash "$project_root/scripts/vendor-handy-engine.sh")"
# Headless mode never creates a window, tray icon or microphone session.
ditto --norsrc --noextattr "$handy_root/Handy.app" "$app_path/Contents/Helpers/HandyEngine.app"
ditto --norsrc --noextattr "$project_root/docs/third-party/Handy" "$app_path/Contents/Resources/HandyNotices"
# Native hook bridge: private Unix IPC, transient permissions and metadata-only compatibility files.
ditto --norsrc --noextattr "$project_root/docs/third-party/AIAgents" "$app_path/Contents/Resources/AIAgentsNotices"
swiftc -O -target "${ARCHITECTURE:-arm64}-apple-macosx15.0" -parse-as-library "$project_root/boringNotch/IntegratedModules/Agents/AgentEvent.swift" \
  "$project_root/boringNotch/IntegratedModules/Agents/AgentApplicationRegistry.swift" "$project_root/boringNotch/IntegratedModules/Agents/AgentLocalSocket.swift" "$project_root/boringNotch/IntegratedModules/Agents/AgentHookProjection.swift" "$project_root/Tools/NotchAgentBridge.swift" -o "$app_path/Contents/Helpers/NotchAgentBridge"
swiftc -O -target "${ARCHITECTURE:-arm64}-apple-macosx15.0" -parse-as-library "$project_root/Tools/PowerGuardCore.swift" \
  "$project_root/Tools/NotchPowerGuard.swift" -o "$app_path/Contents/Helpers/NotchPowerGuard"
cp "$project_root/scripts/install-power-authorization.command" "$app_path/Contents/Resources/PowerAuthorization.command"
xattr -cr "$app_path"
bash "$project_root/scripts/sign-local.sh" "$app_path"
codesign --verify --deep --strict "$app_path"
version="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app_path/Contents/Info.plist")"
executable="$(/usr/libexec/PlistBuddy -c 'Print CFBundleExecutable' "$app_path/Contents/Info.plist")"
architectures="$(lipo -archs "$app_path/Contents/MacOS/$executable")"
ditto -c -k --norsrc --noextattr --keepParent "$app_path" "$project_root/dist/Notch-$version-${architectures// /-}.zip"
# Replace the previous bundle rather than merging removed resources back in.
rm -rf "$project_root/dist/Notch.app"
ditto --norsrc --noextattr "$app_path" "$project_root/dist/Notch.app"
printf 'Application : %s\n' "$project_root/dist/Notch.app"
