#!/usr/bin/env bash
# Runs examples/wasm_smoke interpreted, compiled native, and compiled to
# browser wasm32 under Node, and requires all three to report the same numbers.
#
# Needs `forge`/`march` on PATH from a March with browser wasm32 builds
# (march-language/march#1364 and the wasm runtime numeric support), Node, and
# a wasm32-capable Clang (set MARCH_WASM_CLANG if the default lacks wasm-ld).
set -euo pipefail
cd "$(dirname "$0")/../examples/wasm_smoke"

interp=$(forge run 2>/dev/null | tail -3)
forge build --release >/dev/null
native=$(./.march/build/release/wasm_smoke)
forge build --target wasm32-unknown-unknown --release >/dev/null
wasm=$(node - .march/build/release/wasm_smoke.wasm <<'JS'
const fs = require("node:fs");
const module_ = new WebAssembly.Module(fs.readFileSync(process.argv[2]));
const math = {};
for (const { module, name } of WebAssembly.Module.imports(module_)) {
  if (module !== "math") throw new Error(`unexpected import ${module}.${name}`);
  math[name] = name === "exp2" ? (x) => 2 ** x : Math[name];
}
const { exports } = new WebAssembly.Instance(module_, { math });
exports._start();
for (let i = 0; i < 3; i++) console.log(String(exports.result(i)));
JS
)
echo "interpreted: $(echo $interp)"
echo "native:      $(echo $native)"
echo "wasm32:      $(echo $wasm)"
if [ "$interp" = "$native" ] && [ "$native" = "$wasm" ]; then
  echo "identical"
else
  echo "MISMATCH" >&2
  exit 1
fi
