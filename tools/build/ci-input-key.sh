#!/usr/bin/env bash
set -euo pipefail

xcode=$(xcodebuild -version)
sdk=$(xcrun --sdk iphoneos --show-sdk-version)
compiler=$(xcrun clang --version)
sdk_build=$(xcrun --sdk iphoneos --show-sdk-build-version)
macos_sdk=$(xcrun --sdk macosx --show-sdk-version)
macos_sdk_build=$(xcrun --sdk macosx --show-sdk-build-version)
repo_root=$(git rev-parse --show-toplevel)
rustc=$(cd "$repo_root/build/rppairing-ios" && rustc -vV)

fingerprint() {
    shasum -a 256 | cut -c1-20
}

flags() {
    env | LC_ALL=C sort | awk -F= -v pattern="$1" '$1 ~ pattern'
}

sdk_inputs() {
    printf '%s\n' "$xcode" "$sdk" "$sdk_build" \
        "$macos_sdk" "$macos_sdk_build" "$compiler"

    uname -sm

    flags '^(CC|CXX|AR|RANLIB|CFLAGS|CXXFLAGS|CPPFLAGS|LDFLAGS|SDKROOT|MACOSX_DEPLOYMENT_TARGET|IPHONEOS_DEPLOYMENT_TARGET|ImageOS)$'
}

key=$(sdk_inputs | fingerprint)

rust=$(
    {
        printf '%s\n' "$key" "$rustc"
        flags '^(RUSTFLAGS|CARGO_ENCODED_RUSTFLAGS|RUSTUP_TOOLCHAIN)$'
    } | fingerprint
)

graphics=$(
    {
        printf '%s\n' "$key"
        flags '^(DXMT_METAL_STD|MADEIRA_ONLY|MADEIRA_MSC_ROOT)$'
    } | fingerprint
)

ipa=$(
    {
        printf '%s\n' "$key" "$rust" "$graphics"
        flags '^(CONFIGURATION|MADEIRA_MOLTENVK)$'
    } | fingerprint
)

echo "=== Build environment ==="
sdk_inputs

echo "=== Build fingerprints ==="
echo "Runner architecture: $(uname -m)"
echo "Current SDK key: $key"
echo "Planned SDK key: ${MADEIRA_PLANNED_SDK:-not set}"
echo "Current IPA key: $ipa"
echo "Planned IPA key: ${MADEIRA_PLANNED_IPA:-not set}"

if [[ -n "${MADEIRA_PLANNED_SDK:-}" && "$key" != "$MADEIRA_PLANNED_SDK" ]]; then
    echo "ERROR: SDK fingerprint mismatch" >&2
    exit 1
fi

if [[ -n "${MADEIRA_PLANNED_IPA:-}" && "$ipa" != "$MADEIRA_PLANNED_IPA" ]]; then
    echo "ERROR: IPA fingerprint mismatch" >&2
    exit 1
fi

printf 'key=%s\nrust=%s\ngraphics=%s\nipa=%s\n' \
    "$key" "$rust" "$graphics" "$ipa" >> "$GITHUB_OUTPUT"
