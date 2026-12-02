# Changelog

## 0.2.0 — unreleased

- **A long anomaly no longer hides the next one.** Every score joined its
  calibration window, so an anomaly lasting tens of steps filled the window's
  top, and for the next `window` steps a later anomaly had to beat all of
  those scores to be flagged. Scores now enter capped at `score_cap` (new
  setting, default 5.0; 0 restores 0.1.x) times the window's 90th
  percentile. On a benchmark of 1,078 reporting errors planted in two years of
  hourly US grid demand (EIA-930), Vigil caught 61% at `alpha = 0.001`, up
  from 44%, at about the same false-alarm rate (1.0 against 0.85 per series
  per month): one-hour spikes 68% to 94%, zero runs 72% to 94%, scale shifts
  46% to 75%. Flag rates on Gaussian noise are unchanged; on Student-t(3)
  noise they rise by about a quarter at `alpha = 0.001`.
- **`Stuck` is judged on the reported value.** It compared value - baseline,
  so a frozen feed scored against a moving baseline never repeated and was
  never reported. With `stuck_steps = 4`, the benchmark's stuck feeds went from
  35% to 96% caught.
- `Config` has a new field, `score_cap`; code that builds a `Config` with
  `default_config` and `with` needs no change. Snapshots are now version 2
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
