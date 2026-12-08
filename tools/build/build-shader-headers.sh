#!/usr/bin/env bash
set -euo pipefail

ROOT="${ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
SRC="$ROOT/dxmt/src/airconv/shaders"
OUT="$ROOT/build/dxmt-ios/shader-headers"
SHADERS=(air_msad air_samplepos air_tessellation)

python3 - "$SRC/air_tessellation.metal" <<'PY'
import sys
from pathlib import Path

p = Path(sys.argv[1])
s = p.read_text()

old = "  return __metal_atomic_fetch_add_explicit(out_count, 1, int(memory_order_relaxed), __METAL_MEMORY_SCOPE_THREADGROUP__);\n"

if old not in s:
    raise SystemExit(f"Expected atomic call not found in {p}")

print("Using original four-argument Metal atomic call")
PY

mkdir -p "$OUT"

for name in "${SHADERS[@]}"; do
  [[ -f "$SRC/$name.metal" ]] || exit 1

  echo "shader $name: compiling"

  xcrun -sdk macosx metal \
    -o "$OUT/$name.air" \
    -c "$SRC/$name.metal" \
    -std=metal3.1 \
    --target=air64-apple-macos14.0

  xxd -n "$name" -i \
    "$OUT/$name.air" "$OUT/$name.h"
done
