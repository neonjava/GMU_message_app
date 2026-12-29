#!/usr/bin/env bash
# Creates the key that signs Android releases. Run it once, keep a backup of
# both files: without them, installed apps can never be updated.
set -euo pipefail
cd "$(dirname "$0")/../app/android"

for file in app/release.jks key.properties; do
  if [[ -e $file ]]; then
    echo "app/android/$file already exists. Nothing was changed." >&2
    exit 1
  fi
done

read -rsp 'Choose a password for the key (at least 6 characters): ' password
echo
read -rsp 'Type it again: ' again
echo
[[ $password == "$again" ]] || { echo 'The passwords differ.' >&2; exit 1; }
((${#password} >= 6)) || { echo 'That password is too short.' >&2; exit 1; }
[[ $password != *\\* ]] || { echo 'Choose one without backslashes.' >&2; exit 1; }

umask 077
export password
keytool -genkeypair -keystore app/release.jks -storetype PKCS12 \
  -alias release -keyalg RSA -keysize 4096 -validity 10000 \
  -dname 'CN=GMU Message' -storepass:env password
cat > key.properties <<PROPERTIES
storeFile=release.jks
storePassword=$password
keyAlias=release
keyPassword=$password
PROPERTIES

cat <<'NEXT'

Created app/android/app/release.jks and app/android/key.properties.
Git ignores both. To let the release workflow sign too:

  base64 -w0 app/android/app/release.jks | gh secret set ANDROID_KEYSTORE
  gh secret set ANDROID_KEY_PROPERTIES < app/android/key.properties
NEXT
