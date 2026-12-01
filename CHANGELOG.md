# Changelog

## 0.1.1 — 2026-12-01

- **Fixed a memory leak in compiled builds.** `Vigil.observe` leaked about
  32 bytes per scored series per step, plus 32 bytes per step for the group
  score: about 4 KB per step with 26 series, or roughly 200 MB over a year of
  10-minute steps. Results are unchanged.

  The cause is a March 0.8.0 compiler bug: matching a nested pattern such as
  `Some((_, v))` or `Some((g, parts))` on a freshly built `Option` whose tuple
  holds a `Float` leaks 32 bytes per match. Vigil hit it in the per-series
  group contributions (a `List.find` per series per step) and in `observe`'s
  match on the group score. Vigil now binds the payload and destructures it in
  a separate match, and computes contributions with one linear walk instead
  of a search per series.
- Added `scripts/leak_check.sh`, which compiles `scripts/leak_probe.march`
  and fails if peak memory grows between 50,000 and 250,000 steps, and a test
  that group contributions line up with their series.

## 0.1.0

- First release.
