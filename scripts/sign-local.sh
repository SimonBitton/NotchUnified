#!/bin/bash
set -euo pipefail
app_path="${1:?Application requise}"
signing_root="$HOME/Library/Application Support/NotchUnified/Signing"
identity_file="$signing_root/identity"
mkdir -p "$signing_root"
chmod 700 "$signing_root"
signing_identity="${NOTCH_SIGN_IDENTITY:-}"
if [ -z "$signing_identity" ] && [ -f "$identity_file" ]; then
    signing_identity="$(cat "$identity_file")"
fi
if [ -z "$signing_identity" ]; then
    signing_identity="$(security find-identity -v -p codesigning | sed -nE 's/^[[:space:]]*[0-9]+\) ([A-Fa-f0-9]{40}) "Apple Development:.*$/\1/p' | head -1)"
fi
if [ -z "$signing_identity" ] || [ "$signing_identity" = "-" ]; then
    echo "Un certificat de signature stable est nécessaire. Définissez NOTCH_SIGN_IDENTITY." >&2
    exit 1
fi
# Persist the selected certificate fingerprint outside Git. Never silently
# replace it with a different certificate or an ad-hoc signature.
codesign --force --deep --sign "$signing_identity" --timestamp=none "$app_path"
codesign --verify --deep --strict "$app_path"
printf '%s\n' "$signing_identity" > "$identity_file"
chmod 600 "$identity_file"
