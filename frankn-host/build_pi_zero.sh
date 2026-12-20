#!/usr/bin/env bash
set -euo pipefail

# Cross-compile frankn-host for Raspberry Pi Zero / Zero W (32-bit ARMv6, Raspbian).
# Requires:
#   - zig + cargo-zigbuild (`cargo install cargo-zigbuild --locked`)
#   - Rust target (`rustup target add arm-unknown-linux-gnueabihf`)
#   - Local Raspbian Trixie ARMv6 sysroot at ~/.cache/pi-zero-sysroot

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SYSROOT="${PI_ZERO_SYSROOT:-$HOME/.cache/pi-zero-sysroot}"
TARGET="arm-unknown-linux-gnueabihf"
GLIBC_TARGET="${GLIBC_TARGET:-2.41}"

if [ ! -d "$SYSROOT/usr/lib/arm-linux-gnueabihf/pkgconfig" ]; then
  echo "ERROR: Raspbian ARMv6 sysroot not found at: $SYSROOT" >&2
  echo "Set PI_ZERO_SYSROOT or populate ~/.cache/pi-zero-sysroot with libasound2-dev, libudev-dev, and the Pi's .so files." >&2
  exit 1
fi

if ! command -v zig >/dev/null 2>&1; then
  echo "ERROR: zig is not installed or not on PATH." >&2
  exit 1
fi

if ! command -v cargo-zigbuild >/dev/null 2>&1; then
  echo "ERROR: cargo-zigbuild is not installed. Run: cargo install cargo-zigbuild --locked" >&2
  exit 1
fi

cd "$SCRIPT_DIR"

export PKG_CONFIG_ALLOW_CROSS=1
export PKG_CONFIG_SYSROOT_DIR="$SYSROOT"
export PKG_CONFIG_LIBDIR="$SYSROOT/usr/lib/arm-linux-gnueabihf/pkgconfig"
export RUSTFLAGS="-L native=$SYSROOT/usr/lib/arm-linux-gnueabihf"

echo "Building frankn-host for ${TARGET}.${GLIBC_TARGET} (no default features)..."
cargo zigbuild --release --no-default-features --target "${TARGET}.${GLIBC_TARGET}"

BIN="$SCRIPT_DIR/target/${TARGET}/release/frankn-host"
echo ""
echo "Built: $BIN"
ls -lh "$BIN"
echo ""
echo "Deploy to Pi Zero:"
echo "  scp \"$BIN\" olivia:/home/luffy/.local/bin/frankn-host"
echo "  ssh olivia 'systemctl --user restart frankn-host'"
