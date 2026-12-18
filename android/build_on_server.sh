#!/usr/bin/env bash
# Builds the Airplane Mode AI APK on the Linux server. Everything stays inside
# $ROOT/android: JDK, Android SDK/NDK, Gradle, caches, outputs.
# Expects scripts/server_quantize.sh to have run first (it creates $ROOT/venv and $ROOT/llama.cpp).
# Signing: KS_FILE, KS_ALIAS and KS_PASS select the release key (created on first run if missing).
# No apt, no sudo, no services. Run under nice/ionice.
set -euo pipefail
ROOT="${ROOT:-$HOME/airplane-mode-ai}"
A="$ROOT/android"
T="$A/toolchain"
export GRADLE_USER_HOME="$A/cache/gradle" ANDROID_USER_HOME="$A/cache/android-user"
export XDG_CACHE_HOME="$A/cache" CUDA_VISIBLE_DEVICES=""
mkdir -p "$T" "$A/cache" "$A/out"
step() { echo; echo "=== [$(date '+%H:%M:%S')] $* ==="; }

step "toolchain: JDK 17, Android cmdline-tools, Gradle"
if [ ! -d "$T/jdk" ]; then
  mkdir -p "$T/jdk" && curl -sL "https://api.adoptium.net/v3/binary/latest/17/ga/linux/x64/jdk/hotspot/normal/eclipse" \
    | tar xz -C "$T/jdk" --strip-components=1
fi
export JAVA_HOME="$T/jdk" PATH="$T/jdk/bin:$ROOT/venv/bin:$PATH"
export ANDROID_HOME="$T/sdk" ANDROID_SDK_ROOT="$T/sdk"
if [ ! -x "$T/sdk/cmdline-tools/latest/bin/sdkmanager" ]; then
  mkdir -p "$T/sdk/cmdline-tools" && cd "$T"
  curl -sL -o clt.zip https://dl.google.com/android/repository/commandlinetools-linux-13114758_latest.zip
  "$ROOT/venv/bin/python" -c "import zipfile;zipfile.ZipFile('clt.zip').extractall('clt')"
  mv clt/cmdline-tools "$T/sdk/cmdline-tools/latest" && rm -rf clt clt.zip
  chmod +x "$T/sdk/cmdline-tools/latest/bin/"*
fi
SDKM="$T/sdk/cmdline-tools/latest/bin/sdkmanager"
NDK_VER=27.2.12479018
if [ ! -d "$T/sdk/ndk/$NDK_VER" ]; then
  yes | "$SDKM" --licenses >/dev/null || true
  "$SDKM" "platforms;android-35" "build-tools;35.0.0" "ndk;$NDK_VER" >/dev/null
fi
export ANDROID_NDK="$T/sdk/ndk/$NDK_VER"
if [ ! -x "$T/gradle/bin/gradle" ]; then
  cd "$T" && curl -sL -o g.zip https://services.gradle.org/distributions/gradle-8.11.1-bin.zip
  "$ROOT/venv/bin/python" -c "import zipfile;zipfile.ZipFile('g.zip').extractall('.')"
  mv gradle-8.11.1 gradle && rm g.zip && chmod +x gradle/bin/gradle
fi

step "llama-server for Android arm64 (static, KleidiAI, i8mm/dotprod for Snapdragon 8 Elite Gen 5)"
SRC="$ROOT/llama.cpp"
cmake -S "$SRC" -B "$A/build-android" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_TOOLCHAIN_FILE="$ANDROID_NDK/build/cmake/android.toolchain.cmake" \
  -DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM=android-31 -DANDROID_STL=c++_static \
  -DBUILD_SHARED_LIBS=OFF -DGGML_NATIVE=OFF -DGGML_CPU_ARM_ARCH=armv8.6-a+dotprod+i8mm+fp16 \
  -DGGML_CPU_KLEIDIAI=ON -DGGML_OPENMP=OFF -DGGML_LLAMAFILE=OFF \
  -DLLAMA_OPENSSL=OFF -DLLAMA_CURL=OFF -DLLAMA_BUILD_TESTS=OFF -DLLAMA_BUILD_EXAMPLES=OFF \
  -DLLAMA_BUILD_UI=OFF -DLLAMA_USE_PREBUILT_UI=OFF >/dev/null
cmake --build "$A/build-android" -j 48 --target llama-server
BIN="$A/build-android/bin/llama-server"
"$ANDROID_NDK/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-strip" "$BIN"
file "$BIN" || true; ls -lh "$BIN"
"$ANDROID_NDK/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-readelf" -d "$BIN" | grep NEEDED

step "APK"
APP="$A/app-src"
mkdir -p "$APP/app/src/main/jniLibs/arm64-v8a"
# Executables must live in nativeLibraryDir to be runnable on Android 10+, hence the lib*.so name.
cp "$BIN" "$APP/app/src/main/jniLibs/arm64-v8a/libllamaserver.so"
echo "sdk.dir=$ANDROID_HOME" > "$APP/local.properties"
KS="${KS_FILE:-$A/release.jks}"
KS_ALIAS="${KS_ALIAS:-release}"
: "${KS_PASS:?set KS_PASS to the signing key password}"
[ -f "$KS" ] || keytool -genkeypair -keystore "$KS" -alias "$KS_ALIAS" -keyalg RSA -keysize 2048 \
  -validity 10000 -storepass "$KS_PASS" -keypass "$KS_PASS" -dname "CN=Airplane Mode AI" >/dev/null
cd "$APP" && "$T/gradle/bin/gradle" --no-daemon -q assembleRelease -PksFile="$KS" -PksAlias="$KS_ALIAS" -PksPass="$KS_PASS"
cp app/build/outputs/apk/release/app-release.apk "$A/out/AirplaneModeAI.apk"
ls -lh "$A/out"
step "DONE"
