#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
export ROOT

export HOMEBREW_NO_INSTALL_CLEANUP=1
export HOMEBREW_NO_AUTO_UPDATE=1
export HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK=1
export HOMEBREW_NO_INSTALL_UPGRADE=1

install_meson() {
    if command -v meson >/dev/null 2>&1; then
        echo "=== Using existing Meson ==="
        meson --version
        return 0
    fi

    echo "=== Installing Meson without Homebrew ==="

    local venv="${RUNNER_TEMP:-/tmp}/madeira-meson"

    python3 -m venv "$venv"
    "$venv/bin/python" -m pip install \
        --disable-pip-version-check meson

    export PATH="$venv/bin:$PATH"

    meson --version
}

install_deps() {
    local missing=()
    local dep

    for dep in "$@"; do
        if [ "$dep" = "meson" ]; then
            install_meson
            continue
        fi

        if brew list --versions "$dep" >/dev/null 2>&1; then
            echo "=== Already installed: $dep ==="
            continue
        fi

        case "$dep" in
            cmake|ninja|pkg-config|glslang)
                if command -v "$dep" >/dev/null 2>&1; then
                    echo "=== Using existing $dep ==="
                    continue
                fi
                ;;
        esac

        missing+=("$dep")
    done

    if [ ${#missing[@]} -eq 0 ]; then
        echo "=== All dependencies already installed ==="
        return 0
    fi

    echo "=== Installing missing dependencies ==="
    printf '%s\n' "${missing[@]}"

    if ! brew install --overwrite "${missing[@]}"; then
        echo "=== Checking Python link conflicts ==="

        if brew list --versions python@3.15 >/dev/null 2>&1; then
            brew link --overwrite python@3.15
        fi

        echo "=== Retrying dependency installation ==="
        brew install --overwrite "${missing[@]}"
    fi
}

case "${1:-}" in
  dock) deps=() ;;
  windows) deps=(cmake ninja meson pkg-config bison flex) ;;
  moltenvk) deps=(cmake ninja) ;;
  zink) deps=(bison flex pkg-config) ;;
  kosmickrisp) deps=(cmake ninja pkg-config llvm@21 spirv-tools) ;;
  mesa-d3d12) deps=(ninja bison) ;;
  vulkan-pe) deps=(meson ninja glslang) ;;
  *) echo "Unknown runtime component: ${1:-}" >&2; exit 2 ;;
esac

if [ ${#deps[@]} -gt 0 ]; then
    if [ "${1:-}" = "kosmickrisp" ]; then
        echo "=== Checking prebuilt LLVM 21 ==="

        if ! brew list --versions llvm@21 >/dev/null 2>&1; then
            brew install --overwrite --force-bottle llvm@21
        fi

        install_deps cmake ninja pkg-config spirv-tools
    else
        install_deps "${deps[@]}"
    fi
fi

if brew list --versions bison >/dev/null 2>&1; then
    export PATH="$(brew --prefix bison)/bin:$PATH"
fi

if brew list --versions flex >/dev/null 2>&1; then
    export PATH="$(brew --prefix flex)/bin:$PATH"
fi

echo "=== Dependency installation completed ==="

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
