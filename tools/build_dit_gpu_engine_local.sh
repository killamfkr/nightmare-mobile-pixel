#!/usr/bin/env bash
# Local dit-engine GPU build (series-gpu + OpenCL). Usage:
#   tools/build_dit_gpu_engine_local.sh [cmake_extra] [output_zip_name]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_ROOT="${DIT_BUILD_ROOT:-/tmp/dit-engine-build}"
NDK_VER="${NDK_VER:-29.0.14206865}"
HEX_TAG="${HEX_TAG:-v0.7}"
CMAKE_EXTRA="${1:-}"
OUT_ZIP="${2:-dit-engine-abi111.zip}"

mkdir -p "$BUILD_ROOT"
export ANDROID_HOME="${ANDROID_HOME:-$BUILD_ROOT/android-sdk}"
export ANDROID_NDK_ROOT="${ANDROID_NDK_ROOT:-$ANDROID_HOME/ndk/$NDK_VER}"

if [ ! -x "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" ]; then
  echo "Installing Android cmdline-tools + NDK $NDK_VER…"
  mkdir -p "$ANDROID_HOME/cmdline-tools"
  curl -fsSL https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip -o "$BUILD_ROOT/cmdtools.zip"
  rm -rf "$BUILD_ROOT/cmdtools"
  unzip -q "$BUILD_ROOT/cmdtools.zip" -d "$BUILD_ROOT/cmdtools"
  mv "$BUILD_ROOT/cmdtools/cmdline-tools" "$ANDROID_HOME/cmdline-tools/latest"
  yes | "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" --licenses >/dev/null 2>&1 || true
  "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" "ndk;$NDK_VER" || \
    "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" --channel=3 "ndk;$NDK_VER"
fi

if [ -z "${HEXAGON_SDK_ROOT:-}" ]; then
  echo "Extracting Hexagon SDK ($HEX_TAG)…"
  sudo docker rm -f hexsdk 2>/dev/null || true
  sudo docker create --name hexsdk "ghcr.io/snapdragon-toolchain/arm64-android:$HEX_TAG"
  DEST="$BUILD_ROOT/hexsdk"
  rm -rf "$DEST" && mkdir -p "$DEST"
  sudo docker cp hexsdk:/opt/hexagon - | tar -x -C "$DEST" --no-same-permissions --no-same-owner
  sudo docker rm hexsdk
  chmod -R u+rwX "$DEST"
  MARK=$(find "$DEST" -maxdepth 3 -name setup_sdk_env.source | sort -V | tail -1)
  export HEXAGON_SDK_ROOT=$(dirname "$MARK")
fi

LD="$BUILD_ROOT/local-dream"
if [ ! -d "$LD/.git" ]; then
  git clone --depth 1 --branch v3.0.0-alpha.4 https://github.com/xororz/local-dream.git "$LD"
  cd "$LD"
  git submodule update --init --recursive --depth 1 app/src/main/cpp/3rdparty/stable-diffusion.cpp
  SDCPP=app/src/main/cpp/3rdparty/stable-diffusion.cpp
  for rel in $(grep -v '^#' "$ROOT/backend-patches/dit/series-gpu" | sed '/^$/d'); do
    case "$rel" in
      *.ggml.patch) repo="$SDCPP/ggml"; args="" ;;
      *.sdcpp.patch) repo="$SDCPP"; args="" ;;
      *) repo="$LD"; args="--directory=app/src/main/cpp" ;;
    esac
    git -C "$repo" apply -q $args "$ROOT/$rel"
  done
fi

CL="$BUILD_ROOT/opencl"
if [ ! -f "$CL/lib/libOpenCL.so" ]; then
  git clone --depth 1 https://github.com/KhronosGroup/OpenCL-Headers "$BUILD_ROOT/ocl-h"
  git clone --depth 1 https://github.com/KhronosGroup/OpenCL-ICD-Loader "$BUILD_ROOT/ocl-icd"
  CXX_HOST="${CXX_HOST:-g++}"
  cmake -S "$BUILD_ROOT/ocl-h" -B "$BUILD_ROOT/ocl-h/b" -DCMAKE_INSTALL_PREFIX="$CL" \
    -DCMAKE_CXX_COMPILER="$CXX_HOST" -DBUILD_TESTING=OFF
  cmake --install "$BUILD_ROOT/ocl-h/b"
  cmake -S "$BUILD_ROOT/ocl-icd" -B "$BUILD_ROOT/ocl-icd/b" -G Ninja \
    -DCMAKE_TOOLCHAIN_FILE="$ANDROID_NDK_ROOT/build/cmake/android.toolchain.cmake" \
    -DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM=android-28 -DCMAKE_BUILD_TYPE=Release \
    -DOPENCL_ICD_LOADER_HEADERS_DIR="$CL/include" -DBUILD_TESTING=OFF
  cmake --build "$BUILD_ROOT/ocl-icd/b"
  mkdir -p "$CL/lib" && cp "$BUILD_ROOT/ocl-icd/b/libOpenCL.so" "$CL/lib/"
fi
export OPENCL_ARGS="-DGGML_OPENCL=ON -DGGML_OPENCL_USE_ADRENO_KERNELS=ON -DGGML_OPENCL_EMBED_KERNELS=ON -DOpenCL_INCLUDE_DIR=$CL/include -DOpenCL_LIBRARY=$CL/lib/libOpenCL.so"

cd "$LD/app/src/main/cpp"
rm -rf dit/build
bash dit/build.sh $CMAKE_EXTRA ${OPENCL_ARGS}
for V in v69 v73 v75; do
  cmake --build dit/build/android --target "htp-$V" -j "$(nproc)"
done

OUT="$BUILD_ROOT/out"
mkdir -p "$OUT"
cp "$LD/app/src/main/jniLibs/arm64-v8a/libdit_engine.so" "$OUT/libdit_engine.so"
(cd "$OUT" && zip -j -X "$OUT_ZIP" libdit_engine.so)
echo "ZIP=$OUT/$OUT_ZIP BYTES=$(stat -c%s "$OUT/$OUT_ZIP") SO=$(stat -c%s "$OUT/libdit_engine.so") SHA=$(sha256sum "$OUT/$OUT_ZIP" | awk '{print $1}')"