# Changelog

## 0.2.0 — 2026-12-02

- **`Stuck` is judged on the reported value.** It compared value - baseline,
  so a frozen feed scored against a moving baseline never repeated and was
  never reported. Series without a baseline behave as before.
- **New `score_cap` setting (off by default): a long anomaly need not hide
  the next one.** Every score joins its calibration window, so an anomaly
  lasting tens of steps fills the window's top, and for the next `window`
  steps a later anomaly has to beat all of those scores to be flagged. With
  `score_cap` set, scores enter capped at that many times the window's 90th
  percentile. On 1,078 reporting errors planted in two years of hourly US grid
  demand (EIA-930), `alpha = 0.001`, `stuck_steps = 4`, the share caught was
  44% with 0.1.1, 60% with this release's stuck fix alone, and 73% with
  `score_cap = 5`, at about the same false-alarm rate (one-hour spikes 70% to
  94%, scale shifts 43% to 74%). It is off by default because it hurt a
  heavy-tailed ranking use: on a year of NYC subway running times, the daily
  top-ranked incidents matched disruption alerts less well with a cap of 5.
  See the README for when to use it.
- `Config` has a new field, `score_cap`; code that builds a `Config` with
  `default_config` and `with` needs no change, and its results do not change
  unless a series has a baseline and a frozen value. Snapshots are now version 2
  (they store each series' cap); version 1 snapshots still restore.
- New tests for the cap, stuck values under a baseline, and old snapshots.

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
