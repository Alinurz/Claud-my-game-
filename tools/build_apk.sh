#!/usr/bin/env bash
# Сборка тестового APK в Linux-облаке. Нужны godot 4.8 с шаблонами экспорта, JDK и пакеты Ubuntu apksigner, zipalign, adb.
# Ключ подписи хранится вне репозитория: TIDE_KEYSTORE=/путь/tide.keystore (пароль в TIDE_KEYPASS).
set -euo pipefail
cd "$(dirname "$0")/.."
: "${TIDE_KEYSTORE:?укажите путь к ключу подписи}" "${TIDE_KEYPASS:?укажите пароль ключа}"
SDK="${ANDROID_SDK:-$HOME/.tide-sdk}"
if [ ! -d "$SDK/build-tools" ]; then   # Godot ищет инструменты в раскладке Android SDK
  mkdir -p "$SDK/build-tools/36.1.0" "$SDK/platform-tools" "$SDK/platforms/android-36" "$SDK/cmdline-tools/latest"  # две последние папки Godot лишь проверяет: сборка без Gradle их не читает
  for t in apksigner zipalign aapt; do ln -sf "$(command -v $t)" "$SDK/build-tools/36.1.0/$t"; done
  ln -sf "$(command -v adb)" "$SDK/platform-tools/adb"
fi
JAVA_HOME="${JAVA_HOME:-$(dirname "$(dirname "$(readlink -f "$(command -v java)")")")}"
CFG="${XDG_CONFIG_HOME:-$HOME/.config}/godot"; mkdir -p "$CFG" build
S="$CFG/editor_settings-4.8.tres"
[ -f "$S" ] || printf '[gd_resource type="EditorSettings" format=3]\n\n[resource]\n' > "$S"
sed -i '/^export\/android\/\(java\|android\)_sdk_path/d' "$S"
printf 'export/android/java_sdk_path = "%s"\nexport/android/android_sdk_path = "%s"\n' "$JAVA_HOME" "$SDK" >> "$S"
if [ ! -f "$TIDE_KEYSTORE" ]; then
  keytool -genkeypair -keystore "$TIDE_KEYSTORE" -storepass "$TIDE_KEYPASS" -keypass "$TIDE_KEYPASS" \
    -alias tide -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=TIDE"
fi
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$TIDE_KEYSTORE" GODOT_ANDROID_KEYSTORE_RELEASE_USER=tide GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$TIDE_KEYPASS"
godot --headless --path . --import >/dev/null 2>&1
# tide.apk для обычных телефонов, tide32.apk для старых и самых дешёвых, где Android 32-битный
for p in Android:tide Android32:tide32; do
  godot --headless --path . --export-release "${p%:*}" "build/${p#*:}.apk"
  apksigner verify --print-certs "build/${p#*:}.apk" | head -2
  ls -lh "build/${p#*:}.apk"
done
