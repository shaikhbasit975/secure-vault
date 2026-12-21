#!/bin/sh
# Run from the project root AFTER `flutter create` (see README, step 2).
set -e
[ -d android/app ] || { echo "android/app not found. Run flutter create first (README step 2)."; exit 1; }

# 1) Manifest, MainActivity (FLAG_SECURE + file channel), theme, icons, rules.
cp -R android_overlay/app/. android/app/

# 2) Light mode only + smaller APK: remove generated dark/legacy resources and PNG icons.
rm -rf android/app/src/main/res/values-night \
       android/app/src/main/res/drawable-night \
       android/app/src/main/res/drawable-v21 \
       android/app/src/main/res/values-v* \
       android/app/src/main/res/mipmap-*

# 3) Gradle: minSdk 23, shrinking, compressed libs, desugaring, release signing.
python3 tools/patch_gradle.py

echo
echo "Done. Confirm in android/app/build.gradle(.kts): applicationId/namespace is"
echo "com.securevault.secure_vault and every line above says OK."
