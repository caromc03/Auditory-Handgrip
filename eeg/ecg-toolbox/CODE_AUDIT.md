# Code Audit — ECG Toolbox

Date: 2026
Scope: 33 `.m` files, ~5700 lines (excludes `hrv/archive/`, `hrv/robust_hrv-main/`, `hrv/sampleData/`).

This audit was a systematic pass over every module: entry scripts, the
orchestrator, every detection step, the systole / HR-tagging / HRV /
ERP modules, the utilities, and the documentation.

---

## Summary

| Severity | Count | Status |
|----------|------:|--------|
| 🔴 Critical (silent wrong-behaviour risk) | 2 | **fixed** |
| 🟡 Bug / inconsistency                     | 3 | **fixed** |
| 🟢 Documentation / hygiene                 | 4 | **fixed** |
| ⚪ Notes / accepted as-is                  | 5 | documented below |

No new bugs were found in the numerical core (R/T detection, T-end methods,
cardiac phase, HRV time/freq/nonlinear, CSI/CPI).  All input validation,
NaN propagation, and beat-validity bookkeeping is consistent across modules.

---

## 🔴 Critical (fixed)

### A1. Stale duplicate of `runEcgAnalysis.m` in `detection/`
- `detection/runEcgAnalysis.m` was an **older "three-step" version**
  describing `analyzeEcg.m` (a file that no longer exists).
- Depending on MATLAB path order, this could silently shadow the real
  orchestrator at the toolbox root → wrong behaviour with no error.
- **Fix:** deleted `detection/runEcgAnalysis.m`.

### A2. Stale duplicate of `ecgPipelineConfig.m` in `detection/`
- `detection/ecgPipelineConfig.m` was an older config (no
  `cfg.saveResults`, no `hrv/robust_hrv-main` on path).
- Same shadowing risk as A1.
- **Fix:** deleted `detection/ecgPipelineConfig.m`.

---

## 🟡 Bug / inconsistency (fixed)

### B1. `runAnalysisFromVector.m` always saved results
- Hard-coded `saveEcgResults(...)` call with no opt-out — ignored
  `cfg.saveResults` and any user preference.
- Did not print the standardised one-line `=== ECG analysis: ... ===`
  header, so its console output diverged from `runAnalysis.m`.
- **Fix:** rewritten to accept an optional `saveResults` argument that
  defaults to `cfg.saveResults`, and to emit the same compact summary
  line as `runAnalysis.m`.

### B2. Dead reference to `computeHRV.m`
- `runAnalysis.m` header comment listed
  `hrv/  ← HRV metrics (computeHRV.m)`.
- `ANALYSIS_PIPELINE.md` Quick Start said “see `computeHRV.m`”.
- That file does not exist — HRV is computed by `hrv/runStep4_ComputeHRV.m`.
- **Fix:** both references updated.

### B3. Redundant console echo in `heartrateplot.m`
- Printed `=== Plotting heart-rate summary ===` even though `runAnalysis.m`
  already prints `=== Step 7: HR summary plot ===` immediately before
  calling it, doubling the output.
- **Fix:** removed.

---

## 🟢 Documentation / hygiene (fixed)

### C1. Stale duplicate `detection/ANALYSIS_PIPELINE.md`
- Older (622 lines) compared to the up-to-date root copy (960 lines).
- **Fix:** deleted.

### C2. Duplicate `%% 10` section header in `ecgPipelineConfig.m`
- Both *“Output / saving”* and *“Add subfolders to path”* were labelled
  `%% 10`, breaking the section index.
- **Fix:** path-setup section renumbered to `%% 11`.

### C3. Manual `addpath` block in `runAnalysis.m`
- Duplicated logic that `ecgPipelineConfig.m` already performs in
  Section 11 (single source of truth).  Out-of-sync risk if a new folder
  is added (the new ERP/CSI integration only added it to the config).
- **Fix:** removed the manual block; `runAnalysis.m` now only adds the
  toolbox root, then calls `ecgPipelineConfig()` which fans out from there.

### C4. Top-of-doc “Quick Start” modernised
- Now mentions ERP entry point, `cfg.saveResults`, and points HRV
  readers to `runStep4_ComputeHRV.m`.

---

## ⚪ Notes — accepted as-is

These are observations from the audit that are **not bugs** but are
worth knowing.

1. **`hrv.time.pNN50` label is fixed regardless of threshold.**
   `runStep4_ComputeHRV.m` uses `opts.nnsThreshold_ms` (default 50) for
   the count, but always names the output field `pNN50`.  Comment in
   code explicitly flags this.  Acceptable because (a) the default is 50
   and (b) the threshold is echoed in `hrv.opts`.

2. **`detectMissedBeats.m` uses `median(diff(myTime))` to convert ms→samples.**
   Assumes a roughly regular time axis; fine for all current loaders
   (`loadEcgFile.m` always builds `myTime` from `samplingrate` or from a
   monotonic file column).

3. **`detectRPeaks.m` uses 95th-percentile reference + threshold of 4** in
   peak amplitude units.  This is intentional and documented inline — it
   replaces the older max-based threshold to be robust against single
   high-amplitude artifacts.  No bug.

4. **Lomb-Scargle PSD scaling in `localLombScargle`** uses
   `pxx * totalPow / max(sum(pxx) * df, eps)` to convert normalised
   `plomb` output to ms²/Hz.  This preserves total power (Parseval) but
   is not strictly identical to a Welch-style PSD; band-power ratios
   (LF/HF) and relative changes between conditions are unaffected, which
   is the actual use case.

5. **`detection/runEcgDemo.m`, `runHRTagDemo.m`** live in `detection/`
   rather than at the toolbox root.  Not relocated to avoid breaking
   anyone's working calls; documented in the Function index.

---

## Verification

After the fixes:

```text
ecgtoolbox/
├── runAnalysis.m              ← updated
├── runAnalysisFromVector.m    ← rewritten (saveResults toggle)
├── runEcgAnalysis.m           (unchanged — was already correct)
├── ecgPipelineConfig.m        ← section renumbered
├── ANALYSIS_PIPELINE.md       ← Quick Start updated
├── CODE_AUDIT.md              ← this file
├── detection/
│   ├── (17 files — 2 stale duplicates removed)
│   ...
└── (other folders unchanged)
```

Total files removed: **3** (two stale `.m`, one stale `.md`).
No new files added except this audit report.
