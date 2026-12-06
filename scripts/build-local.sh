#!/bin/bash
set -euo pipefail
project_root="$(cd "$(dirname "$0")/.." && pwd)"
build_root="${NOTCH_BUILD_ROOT:-}"
if [ -z "$build_root" ]; then
  build_root="$(mktemp -d "${TMPDIR%/}/notch-unified-build.XXXXXX")"
fi
configuration="${CONFIGURATION:-Release}"
architecture="${ARCHITECTURE:-arm64}"
mkdir -p "$project_root/dist"
export CLANG_MODULE_CACHE_PATH="$build_root/ModuleCache"
export SWIFTPM_MODULECACHE_OVERRIDE="$build_root/ModuleCache"
export SWIFTPM_TESTS_PACKAGECACHE="$build_root/PackageCache"
xcodebuild -project "$project_root/boringNotch.xcodeproj" -scheme boringNotch \
  -configuration "$configuration" -destination "platform=macOS,arch=$architecture" \
  -derivedDataPath "$build_root/DerivedData" -packageCachePath "$build_root/PackageCache" \
  -skipPackageUpdates CODE_SIGNING_ALLOWED=NO build \
  > "$project_root/dist/build.log" 2>&1
bash "$project_root/scripts/package-local.sh" "$build_root/DerivedData/Build/Products/$configuration/Notch Unified.app"
