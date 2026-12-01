#!/usr/bin/env bash
# Memory regression check for compiled Vigil: runs scripts/leak_probe.march
# (4 series) for SHORT and LONG steps and fails if the peak resident set grows
# by more than LIMIT_MB. A detector's state is fixed-size, so peak memory must
# not grow with the number of steps.
#
# Vigil 0.1.0 leaked about 160 bytes per step here (about 4 KB per step with 26
# series): growth was ~32 MB between 50,000 and 250,000 steps. After the fix it
# is under 2 MB (allocator settling).
#
# Needs `march` on PATH (or MARCH=/path/to/march) and macOS or GNU time.
# MARCH_Z3=/usr/bin/false skips refinement solving if z3 is slow.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
march="${MARCH:-march}"
short="${SHORT:-50000}"
long="${LONG:-250000}"
limit_mb="${LIMIT_MB:-6}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

if ! MARCH_LIB_PATH="$root/lib" "$march" --compile -o "$work/leak_probe" "$root/scripts/leak_probe.march" >"$work/build.log" 2>&1; then
  cat "$work/build.log" >&2
  exit 1
fi

peak_kb() {
  if [ "$(uname)" = Darwin ]; then
    /usr/bin/time -l "$work/leak_probe" "$1" 2>&1 >/dev/null | awk '/maximum resident set size/ { print int($1 / 1024) }'
  else
    /usr/bin/time -v "$work/leak_probe" "$1" 2>&1 >/dev/null | awk -F: '/Maximum resident set size/ { print int($2) }'
  fi
}

a=$(peak_kb "$short")
b=$(peak_kb "$long")
growth=$(( (b - a) / 1024 ))
echo "peak RSS: ${a} KB at ${short} steps, ${b} KB at ${long} steps (growth ${growth} MB, limit ${limit_mb} MB)"
if [ "$growth" -gt "$limit_mb" ]; then
  echo "LEAK: peak memory grows with steps" >&2
  exit 1
fi
echo "flat"
