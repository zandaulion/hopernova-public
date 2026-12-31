#!/usr/bin/env bash
# Makes the key that signs your own Android app, once. Keep the folder safe and private: a
# phone accepts an update only if the same key signed it, and nobody can make it again.
#   tools/make-android-key.sh [folder]     default: ~/.config/hopernova-app-key
#   tools/make-android-key.sh --github     also stores it as secrets in your GitHub copy (needs gh)
set -euo pipefail
github=0
if [[ "${1:-}" == --github ]]; then github=1; shift; fi
dir="${1:-$HOME/.config/hopernova-app-key}"
command -v keytool >/dev/null || { echo "keytool is missing: install a JDK (e.g. openjdk-17-jdk-headless)" >&2; exit 1; }
umask 077
mkdir -p "$dir"
if [[ -e "$dir/app.keystore" ]]; then
  echo "Using the key already in $dir"
else
  od -An -N24 -tx1 /dev/urandom | tr -d ' \n' > "$dir/app.pass"
  keytool -genkeypair -keystore "$dir/app.keystore" -alias app -keyalg RSA -keysize 3072 \
    -validity 10000 -dname "CN=Game app" -storepass:file "$dir/app.pass" 2>/dev/null
  echo "Made $dir/app.keystore and its password $dir/app.pass. Back both up."
fi
if (( github )); then
  base64 < "$dir/app.keystore" | tr -d '\n' | gh secret set ANDROID_KEYSTORE
  gh secret set ANDROID_KEYSTORE_PASSWORD < "$dir/app.pass"
  echo "Stored as secrets ANDROID_KEYSTORE and ANDROID_KEYSTORE_PASSWORD."
fi
echo "To build here: KEYSTORE_PATH=$dir/app.keystore KEYSTORE_PASS_FILE=$dir/app.pass KEYSTORE_ALIAS=app tools/build-android.sh"
