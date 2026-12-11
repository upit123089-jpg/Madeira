#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
export ROOT

export HOMEBREW_NO_INSTALL_CLEANUP=1
export HOMEBREW_NO_AUTO_UPDATE=1

case "${1:-}" in
  dock) deps=() ;;
  windows) deps=(cmake ninja meson pkg-config bison flex) ;;
  moltenvk) deps=(cmake ninja) ;;
  zink) deps=(bison flex pkg-config) ;;
  kosmickrisp) deps=(cmake ninja pkg-config spirv-tools) ;;
  mesa-d3d12) deps=(ninja bison) ;;
  vulkan-pe) deps=(meson ninja glslang) ;;
  *) echo "Unknown runtime component: ${1:-}" >&2; exit 2 ;;
esac

if [ ${#deps[@]} -gt 0 ]; then
    brew install --overwrite "${deps[@]}"
fi

if [ "${1:-}" = "kosmickrisp" ]; then
    echo "=== Checking LLVM 21 ==="

    if ! brew list --versions llvm@21 | grep -q .; then
        brew install --force-bottle --overwrite llvm@21
    fi

    LLVM_PREFIX="$(brew --prefix llvm@21)"
    export PATH="$LLVM_PREFIX/bin:$PATH"
    export LLVM_DIR="$LLVM_PREFIX/lib/cmake/llvm"
    export CMAKE_PREFIX_PATH="$LLVM_PREFIX${CMAKE_PREFIX_PATH:+:$CMAKE_PREFIX_PATH}"

    "$LLVM_PREFIX/bin/llvm-config" --version
fi

if brew --prefix bison >/dev/null 2>&1; then
    export PATH="$(brew --prefix bison)/bin:$PATH"
fi

case "${1:-}" in
  dock|windows|mesa-d3d12|vulkan-pe)
    "$ROOT/tools/build/setup-llvm-mingw.sh"
    ;;
esac

case "${1:-}" in
  windows)
    git -C "$ROOT" submodule update --init --recursive wine dxmt FEX
    xcodebuild -downloadComponent MetalToolchain
    "$ROOT/tools/build/build-shader-headers.sh"
    ;;
  dock)
    git -C "$ROOT" submodule update --init madeira-dock
    ;;
esac

case "${1:-}" in
  dock)
    bash "$ROOT/build/madeira-dock/build.sh" --check
    ;;
  windows)
    bash "$ROOT/build/windows-runtime/build.sh"
    ;;
  moltenvk|zink|kosmickrisp)
    bash "$ROOT/tools/build/prepare-graphics.sh" "$1"
    ;;
  mesa-d3d12)
    bash "$ROOT/build/mesa-d3d12/build.sh"
    ;;
  vulkan-pe)
    bash "$ROOT/build/dxvk/build.sh"
    bash "$ROOT/build/vkd3d-proton/build.sh"
    ;;
  *)
    echo "Unknown runtime component: ${1:-}" >&2
    exit 2
    ;;
esac
