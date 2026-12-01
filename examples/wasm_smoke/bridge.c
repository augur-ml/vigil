/* Reports the smoke results: printed natively, exported in the browser build. */
#include <stdint.h>
#ifdef __wasm__
static int64_t results[3];
static int count;
void wasm_smoke_report(int64_t x) { if (count < 3) results[count++] = x; }
__attribute__((export_name("result"))) int64_t wasm_smoke_result(int32_t i) { return results[i]; }
#else
#include <stdio.h>
#include <inttypes.h>
void wasm_smoke_report(int64_t x) { printf("%" PRId64 "\n", x); }
#endif
