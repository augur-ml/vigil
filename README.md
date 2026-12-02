# Vigil

Vigil finds anomalies in groups of related time series as they stream in,
with calibrated p-values. It is pure [March](https://github.com/march-language/march):
no native code, no dependencies beyond the standard library. The same code
runs in the interpreter, compiled natively, and compiled to WebAssembly for
the browser.

For each step it tells you, per series, whether the value is normal, unusually
high or low, a sustained shift, stuck, or missing, with an expected value and
interval. For the group as a whole, it says whether the series still move
together the way they usually do, which catches problems no single series
shows.

**In practice:** [grid-watch](https://github.com/augur-ml/grid-watch) runs Vigil
on two years of hourly US grid demand and audits what it flags. Its
[findings page](https://augur-ml.github.io/grid-watch/) shows the reporting
errors left in EIA's published data, and how Vigil compares with simpler
detectors on real errors, not just planted ones.

## Install

```toml
[deps]
vigil = { registry = "forge", version = "0.2.0" }
```

Requires March 0.8.0 or later. Browser builds need a March with
march-language/march#1372 (WebAssembly runtime support for native arrays and
Float boxes).

## Use

```march
let series = [
  { name: "north", role: Vigil.Scored, baseline: None, seasons: [24] },
  { name: "south", role: Vigil.Scored, baseline: None, seasons: [24] },
  { name: "schedule", role: Vigil.Input, baseline: None, seasons: [] }
]
match Vigil.new(Vigil.default_config(series)) do
  Ok(detector) ->
    let (next, verdict) = Vigil.observe(detector, [Some(12.0), Some(11.5), Some(10.0)])
    -- verdict.series: one SeriesVerdict per scored series, with kind,
    -- p_value, expected, lower, upper and its contribution to the group score.
    -- verdict.group_p and verdict.group_flag: the group as a whole.
  Err(message) -> ...
end
```

Feed one value per configured series, in order, each step (`None` when
missing). `Vigil.observe` is pure: keep the detector it returns.

- **`Scored` series** can raise anomalies. **`Input` series** never do; a
  scored series can name one as its `baseline`, and is then modelled as
  `value - baseline` (for example observed minus scheduled), so planned
  changes are not anomalies.
- **`seasons`** lists seasonal periods in steps (24 for hourly data with a
  daily cycle, `[24, 168]` for daily and weekly).
- **Kinds:** `Normal`, `High`, `Low`, `Shift` (a sustained level change),
  `Stuck` (the same reported value 30 times, judged on the value itself even
  when the series has a baseline), `Gap` (missing or non-finite), and
  `WarmingUp` (not enough history yet, or not yet enough scores to resolve
  `alpha`; a series never reports `Normal` while it could not have flagged).
- **Incidents:** `VigilIncidents.merge(verdicts, max_gap, min_duration)`
  turns runs of flagged steps into incidents with the series involved.
- **Snapshots:** `VigilSnapshot.snapshot(detector)` returns JSON;
  `VigilSnapshot.restore(config, json)` rebuilds it exactly (same verdicts
  afterwards). It refuses a snapshot taken for different series, seasons,
  window or lag; other settings may change, and the restored thresholds
  follow the new `alpha`.

## How it works

1. **Each scored series** gets a robust Holt-Winters forecast: level,
   optional trend, and additive seasons, with each update capped at two
   scales so one outlier cannot drag the state (Gelper, Fried and Croux
   2010). With robustness off the updates match statsmodels exactly; the
   tests check this value by value.
2. **Each one-step error** is standardized and turned into a **conformal
   p-value** against a window of recent errors. Under exchangeability,
   flagging at `p <= alpha` flags a fraction `alpha` of normal points.
3. **The group stage** scores the vector of errors with a shrinkage
   covariance and Mahalanobis distance, and gives each series its share of
   the score. Two series that always move together and suddenly move
   apart are flagged even when each looks normal alone.
4. **Adaptive conformal inference** (Gibbs and Candès 2021) nudges each
   threshold so the realized rate tracks `alpha` as data drifts, within
   `[alpha/4, 4*alpha]` so a long anomaly cannot switch detection off.
5. **CUSUM** (Page 1954) catches sustained shifts. Its statistic is
   calibrated conformally too and counts against the same threshold, so
   autocorrelated errors cannot turn shift alarms into a second stream of
   false flags. Simple rules catch stuck values and gaps.

Model state learns only from unsuspicious data: a flagged series coasts,
and the group covariance skips steps whose group p-value is below
`4 * alpha` and series that are flagged, stuck or warming up. Calibration
windows, by contrast, take every score, but each score waits `lag` steps
before it joins the window. An anomaly is therefore judged against what came
before it and cannot raise the bar for itself until it has lasted `lag`
steps; after that it is treated as the new normal.

With `score_cap` set (it is off by default), a series' score enters its
window capped at `score_cap` times the window's 90th percentile. Without the
cap, an anomaly that lasts many steps fills the top of the window with its own
scores, and for the next `window` steps a later anomaly must beat all of them
to be flagged. The cap is set from the 90th percentile, which a few extreme
scores do not move, so it cannot ratchet down.

Turn it on when anomalies are frequent and each one matters, as in
data-quality monitoring; leave it off when errors are heavy-tailed and you
rank anomalies rather than act on each. On 1,078 reporting errors planted in
two years of hourly grid demand, `alpha = 0.001`, the share caught was 60%
with no cap, 63% at 20, 67% at 10 and 73% at 5, at about the same false-alarm
rate. On a year of NYC subway running times (heavy-tailed real delays), a cap
of 5 made the daily top-ranked incidents match disruption alerts less well
(34% near one against 40%), because many more steps tied at the smallest
p-value. Gaussian errors never reach a cap of 5; Student-t(3) errors raised
the flag rate at `alpha = 0.001` by about a quarter at 5 and not at all at 10.

## Defaults

| Setting | Default | Meaning |
| --- | --- | --- |
| `alpha` | 0.01 | target false-alarm rate per series per step |
| `window` | 1000 | scores kept for calibration |
| `lag` | 120 | steps a score waits before joining the window |
| `aci_rate` | 0.0005 | how fast the threshold adapts (`alpha / 20`) |
| `warmup` | `max(100, 2 × longest season)` | values a series needs before it can flag |
| `level_rate`, `trend_rate`, `season_rate` | 0.1, 0.0, 0.1 | smoothing rates (trend off) |
| `huber_k` | 2.0 | errors are capped at this many scales |
| `scale_rate` | 0.1 | how fast the error scale adapts |
| `cov_rate` | 0.01 | how fast the group covariance adapts |
| `shrinkage` | 0.1 | covariance shrinkage toward the diagonal |
| `cusum_k`, `cusum_h` | 0.5, 5.0 | CUSUM allowance and threshold, in scales |
| `stuck_steps` | 30 | repeats before `Stuck` |
| `score_cap` | 0 (off) | scores join a window capped at this many times its 90th percentile |
| `max_skip` | 30 | flagged steps before the forecast learns the new values anyway |

`alpha` must be at least `1 / (window + 1)`, the smallest p-value the window
can produce; `Vigil.validate` rejects smaller values.

## Guarantees and limits

- **Calibrated per step, not per incident.** With many series, a 1% rate
  per series per step still adds up; tune `alpha` against the number of
  false incidents you can accept, using `VigilIncidents.merge`.
- **A score cap trades calibration for recall.** With `score_cap` on, an
  error beyond the cap is always flagged, so heavy-tailed errors flag more
  often than `alpha` (see How it works).
- **Drift is tracked, not guaranteed.** Conformal calibration assumes recent
  errors look like current ones; adaptive inference corrects slow drift.
- **Groups up to about 50 series.** The group stage factors a k×k matrix
  each step.
- **Constant memory.** A detector's state does not grow with the number of
  steps; `scripts/leak_check.sh` checks this for compiled builds (0.1.0
  leaked about 4 KB per step with 26 series).
- **WebAssembly:** an `Int` held in a tuple or list is pointer-width on
  wasm32, so keep such values below 2^30. Vigil's own integers stay far
  below that.

## Development

```sh
forge test                               # 59 tests, including calibration properties
scripts/leak_check.sh                    # compiled peak memory stays flat over 250,000 steps
uv run --python 3.11 scripts/hw_reference.py > test/hw_fixture.march   # regenerate the statsmodels reference
scripts/wasm_smoke.sh                    # identical results interpreted, native and wasm32
```

`scripts/wasm_smoke.sh` needs a March with browser wasm32 builds on `PATH`,
Node, and a wasm32-capable Clang (`MARCH_WASM_CLANG`).

Vigil is released under the [MIT License](LICENSE).
