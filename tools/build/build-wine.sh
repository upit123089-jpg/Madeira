#!/usr/bin/env bash
set -euo pipefail
ROOT="${ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
JOBS="${JOBS:-$(sysctl -n hw.ncpu 2>/dev/null || echo 8)}"
WINE="$ROOT/wine"
MINGW="$ROOT/toolchains/llvm-mingw-20260421-ucrt-macos-universal/bin"
export PATH="$MINGW:$PATH"

[[ -x "$WINE/configure" ]] || { echo "ERROR: wine submodule is missing" >&2; exit 1; }

# Madeira CRT diagnostics.
PATCH="$ROOT/patches/wine-crt-diagnostics.patch"

if git -C "$WINE" apply --reverse --check "$PATCH" 2>/dev/null; then
  echo "Wine CRT diagnostics already applied"
elif git -C "$WINE" apply --check "$PATCH"; then
  git -C "$WINE" apply "$PATCH"
  echo "Wine CRT diagnostics applied"
else
  echo "ERROR: Wine CRT diagnostics patch cannot be applied" >&2
  exit 1
fi

# Native macOS build tree.
if [[ ! -f "$WINE/build-macos/Makefile" ]]; then
  echo "Configuring Wine (macOS/aarch64)..."
  mkdir -p "$WINE/build-macos"
  (
    cd "$WINE/build-macos"
    ../configure --enable-archs=aarch64 --disable-tests --without-x \
      --without-freetype --without-gnutls --enable-winegstreamer
  )
fi

make -C "$WINE/build-macos" -j"$JOBS" tools/all tools/widl/all tools/winebuild/all include/all

# ARM64EC generated headers.
if [[ ! -f "$WINE/build-arm64ec/Makefile" ]]; then
  echo "Configuring Wine (ARM64EC headers)..."
  mkdir -p "$WINE/build-arm64ec"
  (
    cd "$WINE/build-arm64ec"
    ../configure --enable-archs=arm64ec --without-x --disable-tests \
      --without-freetype --without-gnutls --enable-winegstreamer
  )
fi

make -C "$WINE/build-arm64ec" -j"$JOBS" include/dwrite.h include/dwrite_3.h
