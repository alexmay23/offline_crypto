#!/usr/bin/env bash
# Builds the shared Rust offline core and packages it for Flutter platforms.
#
# Usage: scripts/build_native.sh [host] [macos] [ios] [android] [all]
set -euo pipefail

APP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SHARED_DIR="$(cd "$APP_DIR/../shared" && pwd)"
PLUGIN_DIR="$APP_DIR/packages/offline_core_ffi"
TARGET_DIR="$SHARED_DIR/target"

if [[ $# -eq 0 ]]; then
  set -- all
fi

build_rust() {
  local triple="$1"
  if [[ -n "$triple" ]]; then
    (cd "$SHARED_DIR" && cargo build --release -p offline-ffi --target "$triple")
  else
    (cd "$SHARED_DIR" && cargo build --release -p offline-ffi)
  fi
}

target_lib() {
  local triple="$1"
  local name="$2"
  echo "$TARGET_DIR/$triple/release/liboffline_ffi.$name"
}

build_host() {
  echo "==> Building host library"
  build_rust ""
  mkdir -p "$APP_DIR/native"
  if [[ -f "$TARGET_DIR/release/liboffline_ffi.dylib" ]]; then
    cp "$TARGET_DIR/release/liboffline_ffi.dylib" "$APP_DIR/native/liboffline_ffi.dylib"
  elif [[ -f "$TARGET_DIR/release/liboffline_ffi.so" ]]; then
    cp "$TARGET_DIR/release/liboffline_ffi.so" "$APP_DIR/native/liboffline_ffi.so"
  fi
}

build_macos() {
  echo "==> Building macOS static archives"
  build_rust aarch64-apple-darwin
  build_rust x86_64-apple-darwin
  mkdir -p "$PLUGIN_DIR/macos/Libraries"
  lipo -create \
    "$(target_lib aarch64-apple-darwin a)" \
    "$(target_lib x86_64-apple-darwin a)" \
    -output "$PLUGIN_DIR/macos/Libraries/liboffline_ffi.a"
}

build_ios() {
  echo "==> Building iOS static archives"
  build_rust aarch64-apple-ios
  build_rust aarch64-apple-ios-sim
  build_rust x86_64-apple-ios
  mkdir -p "$PLUGIN_DIR/ios/Libraries"
  cp "$(target_lib aarch64-apple-ios a)" \
    "$PLUGIN_DIR/ios/Libraries/liboffline_ffi_device.a"
  lipo -create \
    "$(target_lib aarch64-apple-ios-sim a)" \
    "$(target_lib x86_64-apple-ios a)" \
    -output "$PLUGIN_DIR/ios/Libraries/liboffline_ffi_simulator.a"
}

find_android_ndk() {
  if [[ -n "${ANDROID_NDK_HOME:-}" && -d "$ANDROID_NDK_HOME" ]]; then
    echo "$ANDROID_NDK_HOME"
    return
  fi
  local ndk_root="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}/ndk"
  if [[ -d "$ndk_root" ]]; then
    ls -1 "$ndk_root" | sort -V | tail -n 1 | xargs -I{} echo "$ndk_root/{}"
    return
  fi
  echo ""
}

build_android() {
  echo "==> Building Android libraries"
  local ndk
  ndk="$(find_android_ndk)"
  if [[ -z "$ndk" || ! -d "$ndk" ]]; then
    echo "error: Android NDK not found; set ANDROID_NDK_HOME" >&2
    exit 1
  fi

  local prebuilt_tag
  case "$(uname -s)" in
    Darwin) prebuilt_tag="darwin-x86_64" ;;
    Linux) prebuilt_tag="linux-x86_64" ;;
    *)
      echo "error: unsupported host for Android NDK" >&2
      exit 1
      ;;
  esac
  local bin="$ndk/toolchains/llvm/prebuilt/$prebuilt_tag/bin"

  build_android_abi() {
    local triple="$1"
    local abi="$2"
    local clang="$3"
    local linker="$4"
    local env_name
    env_name="CARGO_TARGET_$(echo "$triple" | tr '[:lower:]-' '[:upper:]_')_LINKER"
    (
      cd "$SHARED_DIR"
      env "$env_name=$clang" cargo build --release -p offline-ffi --target "$triple"
    )
    mkdir -p "$PLUGIN_DIR/android/src/main/jniLibs/$abi"
    cp "$(target_lib "$triple" so)" \
      "$PLUGIN_DIR/android/src/main/jniLibs/$abi/liboffline_ffi.so"
    echo "    built $abi -> $linker"
  }

  build_android_abi aarch64-linux-android arm64-v8a \
    "$bin/aarch64-linux-android24-clang" aarch64-linux-android
  build_android_abi armv7-linux-androideabi armeabi-v7a \
    "$bin/armv7a-linux-androideabi24-clang" armv7-linux-androideabi
  build_android_abi x86_64-linux-android x86_64 \
    "$bin/x86_64-linux-android24-clang" x86_64-linux-android
}

for platform in "$@"; do
  case "$platform" in
    host) build_host ;;
    macos) build_macos ;;
    ios) build_ios ;;
    android) build_android ;;
    all)
      build_host
      build_macos
      build_ios
      build_android
      ;;
    *)
      echo "error: unknown platform '$platform'" >&2
      exit 1
      ;;
  esac
done
