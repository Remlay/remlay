#!/usr/bin/env bash
# Local Linux build helper (Flutter). Usage: ./build-local.sh [bridge|rust|flutter|all]
# Optional env: HTTPS_PROXY=http://127.0.0.1:7897  FEATURES="flutter,hwcodec"
set -euo pipefail
cd "$(dirname "$0")"

STEP="${1:-all}"
FEATURES="${FEATURES:-flutter,linux-pkg-config}"
BRIDGE=flutter/lib/generated_bridge.dart

# GCC >= 15: libwebm lacks <cstdint> (does not override a user-set value)
export CXXFLAGS="${CXXFLAGS:--include cstdint}"

# libyuv without .pc (e.g. Arch): generate one into a local dir
ensure_libyuv_pc() {
  pkg-config --exists libyuv 2>/dev/null && return
  local dir="$PWD/target/pkgconfig"
  mkdir -p "$dir"
  cat >"$dir/libyuv.pc" <<EOF
prefix=/usr
libdir=\${prefix}/lib
includedir=\${prefix}/include
Name: libyuv
Description: YUV conversion library
Version: 1.0
Libs: -L\${libdir} -lyuv
Cflags: -I\${includedir}
EOF
  export PKG_CONFIG_PATH="$dir${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
  echo ">> generated fallback libyuv.pc (requires libyuv in /usr)"
}

gen_bridge() {
  command -v cargo-expand >/dev/null || cargo install cargo-expand --locked
  command -v flutter_rust_bridge_codegen >/dev/null ||
    cargo install flutter_rust_bridge_codegen --version 1.80.1 --features uuid --locked
  (cd flutter && flutter pub get)
  flutter_rust_bridge_codegen \
    --rust-input src/flutter_ffi.rs \
    --dart-output "$BRIDGE" \
    --class-name Rustdesk
  # safety net: drop stray `typedef bool = ...` emitted when macro expansion fails
  sed -i '/^typedef bool = ffi\.NativeFunction/d' "$BRIDGE"
  grep -q RustdeskImpl "$BRIDGE" || { echo "RustdeskImpl missing in $BRIDGE" >&2; exit 1; }
}

build_rust() {
  ensure_libyuv_pc
  cargo build --release --features "$FEATURES" --lib
}

build_flutter() {
  [ -f "$BRIDGE" ] || gen_bridge
  python3 build.py --flutter --skip-cargo
}

case "$STEP" in
  bridge)  gen_bridge ;;
  rust)    build_rust ;;
  flutter) build_flutter ;;
  all)     gen_bridge; build_rust; build_flutter ;;
  *) echo "usage: $0 [bridge|rust|flutter|all]" >&2; exit 2 ;;
esac
