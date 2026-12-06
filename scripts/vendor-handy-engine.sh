#!/bin/bash
set -euo pipefail
project_root="$(cd "$(dirname "$0")/.." && pwd)"
engine_root="$project_root/.vendor/HandyEngine"
archive="$engine_root/Handy-0.10.1-arm64.tar.gz"
expected="51270e566ccc7be1b3aec15a0e62c3df7281565084a7a204507b333e0bf0f9b5"
mkdir -p "$engine_root"
if [ ! -f "$archive" ]; then
  curl -fLsS --retry 2 'https://github.com/cjpais/Handy/releases/download/v0.10.1/Handy_aarch64.app.tar.gz' -o "$archive.download"
  mv "$archive.download" "$archive"
fi
actual="$(shasum -a 256 "$archive" | awk '{print $1}')"
[ "$actual" = "$expected" ] || { printf 'Handy checksum mismatch\n' >&2; exit 1; }
tar -xzf "$archive" -C "$engine_root"
printf '%s\n' "$engine_root"
