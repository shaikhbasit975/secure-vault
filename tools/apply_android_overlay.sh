#!/bin/sh
# Run from the project root AFTER `flutter create` (see README, step 2).
set -e
[ -d android/app ] || { echo "android/app not found. Run flutter create first (README step 2)."; exit 1; }

# 1) Copy manifest, MainActivity (FLAG_SECURE + file channel), theme, icon, rules.
cp -R android_overlay/app/. android/app/

# 2) Light mode only + smaller APK: remove generated dark/legacy resources and PNG icons.
rm -rf android/app/src/main/res/values-night \
       android/app/src/main/res/drawable-night \
       android/app/src/main/res/drawable-v21 \
       android/app/src/main/res/mipmap-*

# 3) minSdk 23 and release shrinking (idempotent).
for f in android/app/build.gradle.kts android/app/build.gradle; do
  [ -f "$f" ] || continue
  sed -i 's/minSdk = flutter.minSdkVersion/minSdk = 23/; s/minSdkVersion flutter.minSdkVersion/minSdkVersion 23/' "$f"
  if ! grep -q "ShrinkResources\|shrinkResources" "$f"; then
    case "$f" in
      *.kts)
        sed -i '/signingConfig = signingConfigs.getByName("debug")/a\
            isMinifyEnabled = true\
            isShrinkResources = true\
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")' "$f" ;;
      *)
        sed -i '/signingConfig signingConfigs.debug/a\
            minifyEnabled true\
            shrinkResources true\
            proguardFiles getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro"' "$f" ;;
    esac
  fi
  echo "Updated $f"
done

echo
echo "Done. Please open android/app/build.gradle(.kts) and confirm:"
echo "  - applicationId / namespace is com.securevault.secure_vault"
echo "  - minSdk is 23, and the release block has minify + shrinkResources enabled"
echo "  - for a store release, replace the debug signing config with your own keystore"
