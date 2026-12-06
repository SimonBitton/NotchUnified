#!/bin/bash
set -euo pipefail
project_root="$(cd "$(dirname "$0")/.." && pwd)"
engine_root="$project_root/.vendor/AIUsageEngine"
version="0.61.0"
expected="5ddf35802e605e90fbdde194c464922b3734d96d9a3e62de9e4efecfa7d40f59"
archive="$engine_root/CodexBarCLI-$version-macos-arm64.tar.gz"
mkdir -p "$engine_root"
if [ ! -f "$archive" ]; then
  curl --fail --location --retry 2 --silent --show-error \
    "https://github.com/steipete/CodexBar/releases/download/v$version/CodexBarCLI-v$version-macos-arm64.tar.gz" -o "$archive.download"
  mv "$archive.download" "$archive"
fi
actual="$(shasum -a 256 "$archive" | awk '{print $1}')"
if [ "$actual" != "$expected" ]; then
  printf 'AI engine checksum mismatch\n' >&2
  exit 1
fi
tar -xzf "$archive" -C "$engine_root"
printf '%s\n' "$engine_root"
