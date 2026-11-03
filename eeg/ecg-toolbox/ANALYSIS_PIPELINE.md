# ECG Analysis Pipeline — Reference Documentation

## Toolbox Structure and Entry Points (2026 Update)

**Folder Structure:**

   detection/   — R/T-peak, T-end, missed beat detection
   systole/     — cardiac phase computation
   hrgroup/     — heart-rate banding/tagging
   hrv/         — HRV metrics (time, freq, nonlinear, Poincaré)
   hrv/archive/ — legacy/unused HRVAS scripts
   erp/         — condition-based ERP and statistical comparison
   utils/       — file I/O helpers
   data/raw/    — input .mat files  (git-ignored)
   data/results/— output .mat and .csv files  (git-ignored)

**Master Entry Points:**

   runAnalysis.m            — run full pipeline from file (edit FILE_NAME)
   runAnalysisFromVector.m  — run full pipeline from raw ECG vector
   erp/runErpDemo.m         — ERP condition comparison demo

**Path setup:** `ecgPipelineConfig.m` adds all subfolders to the MATLAB path
automatically — no manual `addpath` needed.

**HRV Analysis:**

   Integrated as Step 4 in the pipeline via `hrv/runStep4_ComputeHRV.m`.
   Output nested in `results.hrv.time`, `results.hrv.freq`,
   `results.hrv.nonlinear`, `results.hrv.poincare`, and
   `results.hrv.autonomic` (CSI/CPI — see below).

**Cardiac Autonomic Indices (CSI / CPI):**

   Computed inside Step 4 using the sliding-window Poincaré method of
   Candia-Rivera et al. (2023, doi:10.1101/2023.11.18.567211).
   Outputs a time series of sympathetic (CSI) and parasympathetic (CPI)
   activity at 4 Hz. See the [Autonomic Indices section](#hrv-step-4--autonomic-indices-csi--cpi) below.

**ERP / Condition Comparison Analysis:**

   A separate second-pass analysis — call `runErpAnalysis` after
   `runEcgAnalysis`. See the [ERP Analysis section](#erp-analysis--condition-comparison) below.

**Deprecated Scripts:**

   Legacy HRVAS scripts are moved to hrv/archive/ and are not used in the main pipeline.


This document describes every step of the ECG analysis pipeline implemented in
this toolbox: what each step does, **why** it is conducted, and **which
function** is responsible. The pipeline is orchestrated by
[`runEcgAnalysis.m`](runEcgAnalysis.m).

---

## Quick Start

- For file-based analysis: use `runAnalysis.m` (edit `FILE_NAME` at the top)
- For vector-based analysis: use `runAnalysisFromVector.m` (provide ECG vector and sampling rate)
- For ERP / condition comparison: call `runErpAnalysis(results, conditions)` after the pipeline
- Saving is controlled by `cfg.saveResults` in `ecgPipelineConfig.m`
  (default `false`); `SAVE_RESULTS` in `runAnalysis.m` overrides it
- Output is written to `data/results/` as `.mat` and `.csv` files
- HRV metrics live in `results.hrv` (computed by `hrv/runStep4_ComputeHRV.m`)
- Cardiac autonomic indices (CSI / CPI) live in `results.hrv.autonomic`


## Overview

```
ECG vector + fs
   ↓
[ R-peak detection ]   ──→ idxRPeak           (detectRPeaks.m)
   ↓
[ T-peak detection ]   ──→ idxTPeak           (detectTPeaks.m)
   ↓
[ T-end detection (3 methods, see step 8) ]
   ├─ Trapezium (default)     ──→ idxTEnd          (detectTEnd.m)
   ├─ Tangent / CSE           ──→ idxTEndTangent   (detectTEndTangent.m)
   └─ Wavelet (Martinez)      ──→ idxTEndWavelet   (detectTEndWavelet.m)
[ Cross-validation Wavelet vs Trapezium ]
                              ──→ tEndComparison   (compareTEndMethods.m)
   ↓
[ RT interval computation ]   ──→ diffRT       (computeRtIntervals.m)
[ Missed-beat detection   ]   ──→ missedBeats  (detectMissedBeats.m)
   ↓
[ Cardiac-phase normalisation ] ──→ phase, isSystole, durations
                                                    (computeCardiacPhase.m)
   ↓
[ Save MAT + CSVs ]                              (saveEcgResults.m)
```

---

## Step 0 — Configuration

**Purpose.** Centralise default parameters so every function shares the same
baseline.

**Defaults.**
- `samplingrate` — expected sampling frequency (Hz)
- `showPlots` — global plot toggle
- `systoleDefinition` — `'rToTPeak'` or `'rToTEnd'` (default: `'rToTEnd'`)

**Function:** [`ecgPipelineConfig.m`](ecgPipelineConfig.m)

---

## Step 1 — Input parsing and validation

**Purpose.** Accept either a numeric ECG vector or a struct with
`{ecg, samplingrate, time}` fields. Reject malformed input early.

**Checks.**
- Numeric, nonempty, single vector
- All samples finite (no `NaN`/`Inf`)
- Sampling rate is a positive finite scalar
- Time axis (if supplied) matches the ECG length

**Function:** `localParseInput()` inside [`runEcgAnalysis.m`](runEcgAnalysis.m)

For loading from file with auto variable detection see
[`loadEcgFile.m`](loadEcgFile.m); for a one-line wrapper see
[`runFromFile.m`](runFromFile.m).

---

## Step 2 — Baseline removal and detection signal construction

**Purpose.** Remove low-frequency baseline wander, then produce a signal in
which QRS complexes are maximally amplified relative to T-waves. The same
filtered signal (`corrected`) is reused for snap, refractory comparison, and
all downstream peak-detection functions.

### 2a — Zero-phase HP-5 Hz with reflection padding

**Method.** Before applying the FFT, the signal is reflected at both ends
(2 s mirror at each boundary). This prevents the circular periodicity of the
FFT from wrapping the last QRS complex to the signal start, which would create
a spurious peak near *t* = 0. After IFFT the padding is removed.

```
ecgPad = [ecg(end:-1:end-padLen+1), ecg, ecg(1:padLen)]   % reflection
fresult = fft(ecgPad)
fresult(1 : hpBin5) = 0           % zero DC + <5 Hz (both sides)
corrected = real(ifft(fresult))[padLen+1 : padLen+N]
```

**Why 5 Hz.** QRS spectral content starts at ~8–10 Hz; T-waves peak at
0.5–7 Hz; baseline wander is < 0.5 Hz. A 5 Hz cut removes baseline without
attenuating the QRS complex, even in EEG-derived recordings where the QRS can
be morphologically broad.

### 2b — Derivative + squaring + 30 ms integration (T-wave suppression)

This is the core innovation of **Pan & Tompkins (1985)**. Three sequential
operations make T-wave detection energetically negligible:

| Operation | Effect on T-wave | Effect on QRS |
|-----------|-----------------|---------------|
| First difference `deriv = diff(corrected)` | dV/dt typically 5–10× smaller than QRS | Emphasises steep QRS upslope |
| Squaring `detSig = deriv.^2` | Quadratic suppression: T at 30% QRS slope → 9% in detSig | Amplifies QRS peak further |
| 30 ms `movmean` | Smooths slow T-wave ramp | Preserves QRS peak location |

**Key consequence for EEG-derived ECG.** Using HP-5 Hz as the base (rather
than a strict 8–25 Hz bandpass) preserves QRS energy in participants whose
broad QRS morphology has most energy below 8 Hz. A 8 Hz high-pass risks
attenuating the QRS itself, paradoxically making steep T-waves the dominant
feature in `detSig`.

**Reference.** Pan J., Tompkins W.J. (1985). *A real-time QRS detection
algorithm.* IEEE Trans. Biomed. Eng. 32(3): 230–236.

**Function:** [`detectRPeaks.m`](detectRPeaks.m) — HP filter and detSig construction

---

## Step 3 — First-pass windowed local-maximum filter (571 ms)

**Purpose.** Coarsely locate R-peak candidates in the detection signal
`detSig`.

**Method.** `islocalmax(detSig, 'MinSeparation', halfWindow)` with a 571 ms
window; all other samples are zeroed.

**Why 571 ms.** Corresponds to ~105 bpm — wide enough to prevent
double-detecting one QRS, narrow enough to allow tachycardia.

**Function:** [`detectRPeaks.m`](detectRPeaks.m)

---

## Step 4 — 95th-percentile threshold + provisional RR

**Purpose.** Convert candidates to a binary mask and estimate a provisional
minimum RR interval.

**Method.** Sort candidate amplitudes descending; use the 5th-largest
(95th-percentile) as the reference rather than the global maximum:

```
refIdx = max(1, round(0.05 * numel(posVals)))
maxRef = posVals(refIdx)       % 95th-percentile
peaks1 = filtered1 / (maxRef / 7)
peaks1( < 4) = 0               % threshold at ~57% of reference
```

**Why percentile, not global max.** A single artefact spike (e.g. electrode
pop) can inflate the global maximum by 10×, suppressing every real R-peak
below the threshold. The 95th-percentile is robust as long as fewer than 5%
of detected local maxima are artefacts.

**Function:** [`detectRPeaks.m`](detectRPeaks.m)

---

## Step 5 — Second-pass adaptive filter

**Purpose.** Refine R-peak locations using a window tuned to the actual
heart rate.

**Method.** Using the provisional minimum RR from Step 4:

```
WinSize = max(3, 2 × RRdistance − QRSduration)   % QRS = 40 ms
```

The same sparse local-max filter on `detSig` is re-applied with this
narrower window.

**Function:** [`detectRPeaks.m`](detectRPeaks.m)

---

## Step 6 — R-peak post-processing

Three sequential passes clean up the raw detection output:

### 6a — Refractory period filter (200 ms)

Adjacent candidates closer than 200 ms cannot both be true R-peaks
(physiological minimum RR ≈ 250 ms). The lower-amplitude candidate (in
`corrected`) is discarded:

```
while any(diff(idxRPeak) < refractoryMin)
    drop the lower-amplitude of the too-close pair
end
```

The 200 ms threshold follows the Pan & Tompkins (1985) recommendation.

### 6b — Snap to raw-ECG maximum (±40 ms)

The derivative peak in `detSig` sits at the QRS *upslope*, typically 20–30 ms
before the R-tip. Each candidate is snapped to the actual raw-ECG maximum
within ±40 ms:

```
[~, relIdx] = max(ecg(idxRPeak(k) - 40ms : idxRPeak(k) + 40ms))
```

A 40 ms window reliably captures any real R-tip and cannot reach a T-wave
(which starts ≥ 80 ms after R, enforced by `detectTPeaks`).

### 6c — T-wave elimination pass

**Why this is needed.** Even after derivative + squaring, steep T-waves in
some participants (especially EEG-derived ECG where electrode placement varies)
produce `detSig` peaks large enough to survive the refractory filter (T-waves
typically sit 280–380 ms after R, well beyond the 200 ms refractory window).

**Method.** Iteratively drop the lower-amplitude peak from any R-R pair whose
interval is shorter than 55% of the 80th-percentile RR:

```
while any(diff(idxRPeak) < 0.55 × prctile(diff(idxRPeak), 80))
    drop the lower-amplitude of the short pair
end
```

**Why p80, not median.** When T-waves are being detected, roughly half the
"RR" intervals are R→T and half are T→R, so the median falls near the R→T
distance and is unreliable as a reference. The 80th-percentile still sits in
the true-beat cluster provided fewer than ~40% of peaks are T-waves.

**Output.** `idxRPeak` — 1×M sample indices of verified ventricular
depolarisations. This is the timing anchor for all downstream steps.

**Function:** [`detectRPeaks.m`](detectRPeaks.m)

---

## Step 6d — Ectopic beat detection

**Purpose.** Flag beats whose timing is physiologically implausible, so they
can be excluded from statistical analyses without being removed from the
output (their timing is still valid for phase / ERP alignment).

**Method.** Two independent criteria, both using MAD-based thresholds to be
robust against outliers:

1. **RR criterion.** A beat is ectopic if its adjacent RR interval deviates
   by more than `ectopicRR_MAD` (default 7.0) MADs from the median *and* the
   absolute deviation exceeds `ectopicMinDev_ms` (default 200 ms). The floor
   prevents false positives during mild rate variation.

2. **RT criterion.** A beat is ectopic if its R→T-peak interval deviates by
   more than `ectopicRT_MAD` (default 3.5) MADs from the median *and* the
   absolute deviation exceeds `ectopicRT_minDev_ms` (default 50 ms). This
   catches ectopic morphology (e.g. premature ventricular contractions with
   abnormal QT).

A beat is flagged if *either* criterion fires.

**Output.**
- `isEctopicBeat` (1×M logical) — true for ectopic/compensatory beats
- `isValidBeat = ~isEctopicBeat` — use this mask for all statistical analyses
- `idxRPeakValid` — R-peak sample indices for beats where `isValidBeat` is true; ready to use as EEG epoch event times after converting to seconds via `myTime(idxRPeakValid)`
- `idxTPeakValid` — T-peak sample indices where the beat is valid **and** T-peak detection succeeded (non-NaN); may be shorter than `idxRPeakValid` when T-peaks are missing on individual beats

**Function:** `localTagEctopicBeats()` inside [`runStep1_DetectPeaks.m`](runStep1_DetectPeaks.m)

---

## Step 7 — T-peak detection (RR-adaptive)

**Purpose.** Locate the apex of the T-wave (ventricular repolarisation peak)
in each RR interval.

**Method.** For each beat `i` with `RR = R(i+1) − R(i)`:

1. **Primary RR-adaptive window:**
   ```
   sStart = R(i) + max(80 ms,  0.15·RR)
   sEnd   = R(i) + min(500 ms, 0.55·RR)
   sEnd   = min(sEnd, R(i+1) − 50 ms)             % guard before next R
   ```
   Rationale: T-peak ≈ 0.75·QT and QT ≈ 0.4·√RR (Bazett) ⇒ peak at
   ~30–50 % of RR. The window therefore scales with heart rate.
2. **Refractory floor.** Enforce `idxTPeak ≥ R(i) + 120 ms` — a strict
   physiological minimum even during tachycardia.
3. **Max search.** Take the sample of maximum amplitude in the window.
4. **Boundary reject.** If the maximum sits on the first or last sample
   of the window, the true peak is outside ⇒ return `NaN`.
5. **Re-search fallback.** If steps 3–4 yield `NaN` but the beat still
   has room, retry with `[R + 150 ms, min(R + 0.55·RR, R + 400 ms)]`.
6. Beats whose window is narrower than 40 ms return `NaN`.

**Why the redesign.** A previous fixed window (`R + 50 ms … R(i+1) − 400 ms`)
produced two failure modes on real data:
- T-peak placed on the S-wave flank (R + 52 ms) when the fixed start was
  too short and the window contained no real peak.
- True T-peak excluded by a fixed 400 ms right-margin at short RR
  (< 600 ms).
Validation on a 27 min recording (n = 2596) reduced beats with implausible
`R→T < 150 ms` from **140 → 0** and shrank RT std from 23.7 ms → 8.7 ms.

**Function:** [`detectTPeaks.m`](detectTPeaks.m)

---

## Step 8 — T-end detection (three complementary methods)

T-end (the foot of the descending T-wave) marks the **end of electrical
systole**. On a surface ECG this transition is asymptotic, so different
mathematical definitions yield systematically different times. The
pipeline computes **three independent estimates** so the user can pick
the one whose semantics matches their research question:

| Field                | Method                | What it really marks                | When to use                                       |
|----------------------|-----------------------|-------------------------------------|---------------------------------------------------|
| `idxTEndWavelet`     | Martinez 2004 MODWT   | **Inflection point** of T-tail (max \|dV/dt\|) | Comparison with QT/CSE database annotations       |
| `idxTEndTangent`     | Lepeschkin / CSE      | **Tangent intersection** with baseline         | Classical clinical QT measurement                 |
| `idxTEnd` *(default)*| Vazquez-Seisdedos 2011 trapezium | **True end** (knee point near baseline) | Cardiac-phase / systole-diastole split           |

Measured ordering on real data (n = 2596, 250 Hz):
```
R -> T-peak     209 ±   9 ms
R -> Wavelet    233 ±   3 ms   (+24 ms after peak  = inflection)
R -> Tangent    352 ± 103 ms   (clinical T-end)
R -> Trapezium  374 ±  29 ms   (true end of repolarisation)
```

### Physiological background

T-end electrically corresponds to the moment **the last ventricular cell
(typically an M-cell) completes its action potential**. The repolarisation
gradient across the myocardial wall produces the T-wave; the very end is
asymptotic and not crisply visible on the surface ECG.

- The **Wavelet** modulus maximum is mathematically the point where
  `|dV/dt|` of the T-tail is largest — the **maximum repolarisation
  rate**, *not* the end of repolarisation. Martinez et al. labelled it
  "T-end" because it agrees with the CSE database annotations, which were
  created with the tangent method by human experts.
- The **Tangent** method captures the **clinical** definition: extrapolate
  the steepest descent of the T-tail to the isoelectric line. This is the
  reference used in textbooks and most QT-interval studies.
- The **Trapezium** method finds the **knee** where the T-tail joins the
  baseline — the *latest* of the three estimates and closest to the
  actual biophysical end of repolarisation. It is also more robust than
  the tangent on flat or noisy T-waves.

### Why Trapezium is the default for cardiac-phase analysis

For separating systole and diastole, the goal is the **end of electrical
systole** as a physiological transition, not the inflection point.
Trapezium markers therefore yield a more accurate systole duration. The
Wavelet result is retained as cross-validation; the Tangent result is
available for users who want to reproduce clinical CSE-style annotations.

### 8a. Trapezium method (Vazquez-Seisdedos 2011)

**Method.** For each beat, define reference point `xR` at the end of the
search window. For every candidate `xᵢ` on the descending limb between
T-peak and `xR`, compute the area of the triangle
`(T-peak, (xᵢ, ecg(xᵢ)), xR)`. The `xᵢ` maximising this area is the T-end.

**Strengths.** Robust on noisy / low-amplitude T-waves; deterministic;
no toolbox required.

**Function:** [`detectTEnd.m`](detectTEnd.m)

### 8b. Tangent method (Lepeschkin / CSE)

**Method.**
1. On the descending limb of the T-wave find the sample of steepest
   negative slope (`min(dV/dt)`).
2. Build the local tangent line at that inflection.
3. Estimate the baseline from a ~30 ms median window before the next R.
4. T-end = intersection of the tangent with the baseline.

**Strengths.** This is the *de-facto* clinical reference and the basis of
most published QT databases.

**Function:** [`detectTEndTangent.m`](detectTEndTangent.m)

### 8c. Wavelet method (Martinez 2004)

**Method.** MODWT of the ECG with `sym4` at level *L* chosen so the
analysed scale ≈ 64 ms (≈ scale 2⁴ at fs = 250 Hz). Within the post-peak
search window:
1. Find the modulus maximum of the detail coefficients.
2. T-end candidate = first sample **after** the maximum where either
   - the wavelet coefficient crosses zero, OR
   - `|w[n]| < γ · |w_max|` with `γ = 0.25` (Martinez 2004).

**Caveat on semantics.** This locates the **inflection** of the T-tail,
not the true end. Martinez 2004 labelled it as T-end because that is what
the CSE annotators marked when they applied the tangent method.

**Function:** [`detectTEndWavelet.m`](detectTEndWavelet.m)
(requires Wavelet Toolbox)

### 8d. Cross-validation (Wavelet vs Trapezium)

Bland-Altman comparison with robust (MAD-based) sigma:

```
medDiff  = median(idxWave − idxTrap)   in ms       (systematic offset)
madSigma = 1.4826 · median(|diff − medDiff|)
outlier  = |diff − medDiff| > 3 · madSigma        (beat-level outliers)
```

A stable bias is expected (~140 ms in our data because Wavelet finds the
inflection while Trapezium finds the knee). Only **beat-level** outliers
indicate problematic detections.

**Function:** [`compareTEndMethods.m`](compareTEndMethods.m)

---

## Step 9 — RT-interval computation

**Purpose.** Compute the R-to-T-peak interval as a surrogate for the QT
interval — the primary clinical timing output.

**Method.**
```
diffRT(i) = time(idxTPeak(i)) − time(idxRPeak(i))
```
Beats with `NaN` T-peak are propagated as `NaN`. Pairs are truncated to
`min(numel(idxRPeak), numel(idxTPeak))`.

**Clinical relevance.** Prolonged QT (RT) indicates delayed ventricular
repolarisation, a risk factor for ventricular arrhythmia (Torsade de
Pointes). Normal QTc < 440 ms (men) / < 460 ms (women).

**Function:** [`computeRtIntervals.m`](computeRtIntervals.m)

---

## Step 10 — Missed-beat detection

**Purpose.** Flag suspiciously long R-R intervals that likely contain an
undetected beat.

**Method.** Compute the median RR; flag every gap `≥ 1.8 × medianRR` as a
missed beat. Interpolate the expected missing R-peak position(s).

**Function:** [`detectMissedBeats.m`](detectMissedBeats.m)

---

## Step 10b — Heart-rate tagging

**Purpose.** Assign each beat a categorical label (slow / medium / fast) based
on its local instantaneous heart rate. This allows trial-level analyses to be
conditioned on the HR regime the participant was in.

**Method (two parallel strategies):**

| Method | Description | When to use |
|--------|-------------|-------------|
| **Tertile** | Within-subject balanced thirds of smoothed HR | Between-subject comparisons where absolute bpm differs |
| **Absolute** | Fixed bpm edges (default: < 60 / 60–80 / > 80 bpm) | Pooled analyses requiring a common physiological anchor |

Both methods smooth the instantaneous HR (60 000 / RR) with a 30 s median
window before classifying, making the label robust to single ectopic beats
or transient HR spikes.

**NaN propagation.** Ectopic beats (`~isValidBeat`) and the first beat (no
preceding RR) receive `NaN` tags and do not influence the tertile boundaries
or absolute bin counts.

**Output fields in `results`:**
- `beatTagTertile` (1×M) — 1 / 2 / 3 or NaN
- `beatTagAbsolute` (1×M) — 1 / 2 / 3 or NaN

**Function:** [`tagBeatsByHeartRate.m`](tagBeatsByHeartRate.m) called from
[`runStep3_TagHeartRate.m`](runStep3_TagHeartRate.m)

---

## Step 11 — Cardiac-phase normalisation

**Purpose.** Label every sample as systole or diastole and assign a phase in
`[0, 1]` per cardiac cycle so that beats of different lengths can be
compared on a common scale (e.g. for ERP / SCR / pupil-dilation alignment).

**Method.**
- Cycle k = samples between `idxRPeak(k)` and `idxRPeak(k+1) − 1`.
- `phase(n) = linspace(0, 1−1/L, L)` within each cycle (length L).
- `isSystole(n) = true` for `n ≤ boundary(k)` where `boundary(k)` is
  `idxTPeak(k)` (if `systoleDefinition == 'rToTPeak'`) or the
  ground-truth T-end (if `'rToTEnd'`).
- `NaN` boundary → cycle labelled but no systole/diastole split.

**Output per cycle (in `results`):**
- `cycleSystole_s`, `cycleDiastole_s`, `cycleSystoleFrac`
- `phase`, `isSystole` (sample-wise vectors)

**Function:** [`computeCardiacPhase.m`](computeCardiacPhase.m)

---

## Step 12 — Visualisation

The pipeline produces three figures when `showPlots = true`:

1. **ECG with R-peaks, T-peaks, and all three T-end estimates.**
   Triangle = R, circle = T-peak, square = T-end (Trapezium, blue),
   diamond = T-end (Tangent, magenta), down-triangle = T-inflection
   (Wavelet, orange). Drawn in
   [`runEcgAnalysis.m`](runEcgAnalysis.m).
2. **RT-interval and RR-interval time series.**
   Two subplots over the whole recording.
   [`computeRtIntervals.m`](computeRtIntervals.m).
3. **ECG with systole/diastole shading + normalised cardiac phase.**
   Top: ECG with blue patches over systole regions and R-peak markers.
   Bottom: per-sample phase 0→1.
   [`computeCardiacPhase.m`](computeCardiacPhase.m).

---

## Step 13 — Save results

**Purpose.** Persist all numeric output to disk.

**Outputs (in `results/`).**
- `ecg_results.mat` — full results struct
- `rr_intervals.csv`, `tt_intervals.csv`, `rt_intervals.csv`
- `systole_diastole.csv` — per-cycle systole, diastole, fraction

**Function:** [`saveEcgResults.m`](saveEcgResults.m)

---

## Result struct (returned by `runEcgAnalysis`)

| Field                | Meaning                                                |
|----------------------|--------------------------------------------------------|
| `ecg`, `myTime`      | Input ECG and time vector                              |
| `samplingrate`       | Sampling rate (Hz)                                     |
| `idxRPeak`           | R-peak sample indices                                  |
| `idxTPeak`           | T-peak sample indices (NaN where missing)              |
| `idxTEnd`            | T-end indices (Trapezium, **default**)                 |
| `idxTEndTangent`     | T-end indices (Tangent / CSE clinical standard)        |
| `idxTEndWavelet`     | T-inflection indices (Wavelet / Martinez)              |
| `tEndComparison`     | Bland-Altman cross-validation struct                   |
| `diffRT`, `diffRR`, `diffTT` | Interval vectors in seconds (NaN for invalid beats) |
| `isEctopicBeat`      | 1×M logical — RR or RT outlier; exclude from stats    |
| `isValidBeat`        | 1×M logical — `~isEctopicBeat`                        |
| `idxRPeakValid`      | R-peak indices for valid beats only (subset of `idxRPeak`) |
| `idxTPeakValid`      | T-peak indices where beat is valid **and** detection succeeded |
| `beatTagTertile`     | 1×M numeric — within-subject HR band (1/2/3 or NaN)  |
| `beatTagAbsolute`    | 1×M numeric — absolute-bpm HR band (1/2/3 or NaN)    |
| `phase`              | Per-sample cardiac phase 0–1                          |
| `isSystole`          | Per-sample systole flag (logical)                     |
| `cycleSystole_s`     | Per-cycle systole duration (s)                        |
| `cycleDiastole_s`    | Per-cycle diastole duration (s)                       |
| `cycleSystoleFrac`   | Systole / RR ratio per cycle                          |
| `missedBeats`        | Struct with interpolated positions of missed beats    |
| `hrv`                | Nested struct — `.time` `.freq` `.nonlinear` `.poincare` `.autonomic` |
| `options`            | Resolved option struct                                |

---

## HRV Step 4 — Autonomic Indices (CSI / CPI)

**Method.** Candia-Rivera, de Vico Fallani & Chavez (2023).
*Robust and time-resolved estimation of cardiac sympathetic and parasympathetic indices.*
Royal Society Open Science. doi: [10.1098/rsos.240750](https://doi.org/10.1098/rsos.240750)

Reference code: [github.com/diegocandiar/robust_hrv](https://github.com/diegocandiar/robust_hrv)
(bundled in `hrv/robust_hrv-main/`).

### Core idea

The Poincaré plot of consecutive IBI pairs captures both **short-term** (beat-to-beat, SD1)
and **long-term** (slower oscillations, SD2) heart-rate variability.
By computing SD1 and SD2 inside a **sliding time window** and tracking how
the centre of the ellipse moves (CCD distance), the method produces
time-resolved estimates of:

- **SD2(t)** — long-term variability → scales with **sympathetic** modulation
- **SD1(t)** — short-term variability → scales with **parasympathetic** (vagal) modulation
- **CCD(t)** — distance from origin to ellipse centre ≈ inverse of mean HR
  → captures the HR component of autonomic tone

### Algorithm (step by step)

**Step 1 — Global baseline Poincaré plot (full recording)**

Pairs: `ibi1 = IBI(1:end-1)`, `ibi2 = IBI(2:end)`.
Covariance matrix `C = cov([ibi1, ibi2])`.
Eigendecomposition gives global baseline values:
- `SD0_1 = sqrt(λ₁)` — minor semi-axis (SD1, perpendicular to identity line)
- `SD0_2 = sqrt(λ₂)` — major semi-axis (SD2, along identity line)
- `D0 = sqrt(mean(ibi1)² + mean(ibi2)²)` — CCD distance from origin

**Step 2 — Sliding-window SD1(t), SD2(t), D(t)**

A causal trailing window of `wind` seconds is stepped beat-by-beat.
The same covariance / eigendecomposition is applied to each window.
Results are then **anchored to the global baseline**:

```matlab
SD1(t) = SD1_window(t) − mean(SD1_window) + SD0_1
SD2(t) = SD2_window(t) − mean(SD2_window) + SD0_2
D(t)   = D_window(t)   − mean(D_window)   + D0
```

This preserves the absolute scale of the baseline while tracking
time-varying deviations.

**Step 3 — Compute indices**

```
CSI_HRV(t) = k_s × SD2(t)           % k_s = 1   (HRV component)
CPI_HRV(t) = k_p × SD1(t)           % k_p = 10  (HRV component)

D_sympath(t) = flipsig(D(t))         % HR component for sympathetic
                                     % (mean-centred mirror of D)
D_vagal(t)   = D(t)                  % HR component for parasympathetic

rCSI(t) = D_sympath(t) + CSI_HRV(t) % full Cardiac Sympathetic Index
rCPI(t) = D_vagal(t)   + CPI_HRV(t) % full Cardiac Parasympathetic Index
```

**Step 4 — Interpolate to uniform 4 Hz grid** via cubic spline.

### Output fields — `hrv.autonomic`

| Field | Type | Meaning |
|-------|------|---------|
| `CSI` | 1×T | **Cardiac Sympathetic Index** time series (a.u., 4 Hz). Increases with sympathetic activation. Rises during cold-pressor test, upright tilt, stress. |
| `CPI` | 1×T | **Cardiac Parasympathetic Index** time series (a.u., 4 Hz). Increases with parasympathetic (vagal) activation. Rises at rest, drops during stress. |
| `CSI_HR` | 1×T | HR contribution to CSI (`D_sympath`). Reflects changes in mean heart rate (inverse). Inverted so ↑ HR → ↑ CSI_HR. |
| `CPI_HR` | 1×T | HR contribution to CPI (`D_vagal`). Reflects CCD distance: ↓ mean RR (faster HR) → ↓ CPI_HR. |
| `CSI_HRV` | 1×T | HRV contribution to CSI (`k_s × SD2(t)`). Captures slow LF-band oscillations in HRV (0.04–0.15 Hz). Pure HRV component, without HR offset. |
| `CPI_HRV` | 1×T | HRV contribution to CPI (`k_p × SD1(t)`). Captures fast HF-band oscillations (RSA, 0.15–0.4 Hz). Pure HRV component, without HR offset. |
| `time` | 1×T | Time axis in seconds (4 Hz uniform grid). Aligns to original IBI timestamps. |
| `wind_s` | scalar | Window length used (seconds). Default: 15 s. |
| `method` | string | Covariance estimator used (see below). |

### Interpreting summary statistics

Because CSI and CPI are time series, you typically summarise them per
epoch or condition. Useful summaries:

```matlab
au = hrv.autonomic;

% Overall means (single number per recording)
mean_CSI = mean(au.CSI);
mean_CPI = mean(au.CPI);

% Ratio — overall sympathovagal balance (> 1 = sympathetic dominance)
balance = mean_CSI / mean(au.CPI);

% Condition contrast (e.g. baseline vs stress epoch)
t_base   = au.time >= 0  & au.time < 120;
t_stress = au.time >= 120 & au.time < 240;
ΔCSI = mean(au.CSI(t_stress)) - mean(au.CSI(t_base));
ΔCPI = mean(au.CPI(t_stress)) - mean(au.CPI(t_base));

% Decompose into HR vs HRV contributions
pct_HR_CSI  = 100 * mean(abs(au.CSI_HR))  / mean(abs(au.CSI));
pct_HRV_CSI = 100 * mean(abs(au.CSI_HRV)) / mean(abs(au.CSI));
```

**Expected physiological direction:**

| Condition | CSI | CPI | Mechanism |
|-----------|-----|-----|-----------|
| Stress / cold pressor | ↑ | ↓ | Sympathetic surge, vagal withdrawal |
| Rest / relaxation | ↓ | ↑ | Vagal dominance (RSA) |
| Upright tilt | ↑ | ↓ | Baroreflex → sympathetic compensation |
| Deep breathing | — | ↑ | RSA amplification → HF HRV ↑ → SD1 ↑ |
| Exercise | ↑↑ | ↓↓ | Dual sympathetic/vagal drive |

**Separating HR from HRV components:**

- `CSI_HR` and `CPI_HR` reflect **mean heart rate shifts** (CCD movement).
  If an intervention only changes HR without changing HRV, changes will be
  visible in `_HR` but not `_HRV`.
- `CSI_HRV` and `CPI_HRV` capture **variability around the mean**.
  A drug blocking HRV (e.g. atenolol) would reduce these selectively.

### Configuration options

```matlab
opts.csi_wind_s = 15;      % window length in seconds (paper default: 15 s)
                           % < 7 s: too noisy; > 25 s: over-smoothed
opts.csi_method = 'exact'; % covariance estimator:
                           %   'exact'       — standard cov() [default]
                           %   'approximate' — analytic SD1/SD2 formulas (faster)
                           %   'robust'      — shrinkage estimator (recommended
                           %                   for noisy/ectopic-prone data)
                           %   '95%'         — FMCD 5% outlier rejection
                           %                   (requires Statistics Toolbox)
```

**Choosing window length.** The paper shows 15 s captures gradual autonomic
shifts (including ~0.1 Hz LF oscillations) while preserving sufficient
temporal resolution. Windows < 7 s conflate HR and HRV; windows > 25 s
over-smooth CPI in particular (RSA operates at 0.15–0.4 Hz).

### Reference

Candia-Rivera D., de Vico Fallani F., Chavez M. (2024).
*Robust and time-resolved estimation of cardiac sympathetic and parasympathetic indices.*
Royal Society Open Science 11, 240750.
[doi:10.1098/rsos.240750](https://doi.org/10.1098/rsos.240750)

Original MATLAB code: [`hrv/robust_hrv-main/compute_rCSI_rCVI_type.m`](hrv/robust_hrv-main/compute_rCSI_rCVI_type.m)

---

## ERP Analysis — Condition Comparison

**Purpose.** Test whether cardiac parameters differ significantly across
experimental conditions (e.g. fear vs safe, task blocks, coupling states),
and visualise the average ECG waveform per condition.

This is a *second-pass* analysis that takes the `results` struct from
`runEcgAnalysis` and a `conditions` struct array describing the timing of
each experimental block.

### Inputs

**`results`** — output of `runEcgAnalysis` (no re-processing needed).

**`conditions`** — struct array, one element per condition:

```matlab
conditions(1).label   = 'Fear';
conditions(1).onsets  = [10, 120, 230];   % block start times (s)
conditions(1).offsets = [70, 180, 290];   % block end times   (s)

conditions(2).label   = 'Safe';
conditions(2).onsets  = [75, 185];
conditions(2).offsets = [115, 225];
```

Multiple blocks of the same condition are pooled. Use
`beatTableToConditions` to build this automatically from a beat-level
log table (columns: beat time, condition label, block number).

**`opts`** (optional):

| Field | Default | Meaning |
|-------|---------|---------|
| `epochPre_s` | 0.2 | seconds before R-peak for ERP window |
| `epochPost_s` | 0.6 | seconds after R-peak for ERP window |
| `showPlots` | true | generate figures |
| `alpha` | 0.05 | significance threshold |

### Analysis steps

**1. Beat assignment.** Each valid R-peak is mapped to whichever condition
window it falls in. Beats outside all windows are unassigned (excluded).
Overlapping windows produce a warning; the first match is kept.

**2. Parameter extraction.** For each condition the following are collected
beat-by-beat:

| Parameter | Field | Source |
|-----------|-------|--------|
| RR interval | `rr_ms` | `results.diffRR` |
| RT interval | `rt_ms` | `results.diffRT` |
| TT interval | `tt_ms` | `results.diffTT` |
| Instantaneous HR | `hr_bpm` | 60 / (RR/1000) |
| Systole fraction | `systoleFrac` | `results.cycleSystoleFrac` |

**3. Cardiac ERP.** The raw ECG is epoched ± window around every valid
R-peak in each condition. Each epoch is baseline-corrected to the mean of
the pre-R-peak window. The grand-average waveform ± SEM is computed per
condition (analogous to an EEG ERP locked to the heartbeat).

**4. Statistical tests.** Non-parametric between-condition tests are applied
to each cardiac parameter:

- **2 conditions** → Wilcoxon rank-sum test (`ranksum`)
- **>2 conditions** → Kruskal-Wallis test (`kruskalwallis`)
- **No Statistics Toolbox** → permutation test on median difference (2000 permutations)

### Outputs (`erpResults` struct)

```
erpResults
  .nCond              number of conditions
  .erp(c)
      .label          condition name
      .nBeats         valid beats in this condition
      .meanWave       1 × nSamples mean ERP waveform
      .semWave        1 × nSamples SEM
      .timeAxis_s     time relative to R-peak (s)
      .rr_ms / .rt_ms / .tt_ms / .hr_bpm / .systoleFrac
  .stats(p)
      .param          parameter name
      .test           'Kruskal-Wallis' / 'Wilcoxon' / 'Permutation'
      .p              p-value
      .h              reject null at alpha (logical)
      .groupMeans     1 × nCond means
      .groupSDs       1 × nCond SDs
      .groupNs        1 × nCond sample sizes
```

### Plots

**Figure 1 — Cardiac ERP waveforms.** Overlaid mean ECG epoch ± 1 SEM per
condition, baseline-corrected to the pre-R-peak window, with a vertical
marker at R-peak (t = 0).

**Figure 2 — Cardiac parameter distributions.** Violin + box plots per
condition for each cardiac parameter. Significant pairs are annotated with
`*` / `**` / `***`.

### Usage example

```matlab
% 1. Run the standard pipeline
results = runEcgAnalysis(data, opts);

% 2. Build conditions from a beat-level log table
%    (columns: beatTime, condLabel, blockNum)
conditions = beatTableToConditions(beatTimes, condLabels, blockNums);

% 3. Run ERP analysis
erpOpts    = struct('epochPre_s', 0.2, 'epochPost_s', 0.6, ...
                    'showPlots', true, 'alpha', 0.05);
erpResults = runErpAnalysis(results, conditions, erpOpts);
```

**Functions:**
[`erp/runErpAnalysis.m`](erp/runErpAnalysis.m) —
[`erp/plotErpResults.m`](erp/plotErpResults.m) —
[`erp/beatTableToConditions.m`](erp/beatTableToConditions.m) —
[`erp/runErpDemo.m`](erp/runErpDemo.m)

---

## Function index

| File                              | Role                                       |
|-----------------------------------|--------------------------------------------|
| [`runEcgAnalysis.m`](runEcgAnalysis.m)               | Orchestrator                |
| [`runAnalysis.m`](runAnalysis.m)                     | Master entry (file)         |
| [`runAnalysisFromVector.m`](runAnalysisFromVector.m) | Master entry (vector)       |
| [`loadEcgFile.m`](loadEcgFile.m)                     | Auto-detect ECG variables   |
| [`ecgPipelineConfig.m`](ecgPipelineConfig.m)         | Defaults + path setup       |
| [`detectRPeaks.m`](detectRPeaks.m)                   | R-peak detection            |
| [`detectTPeaks.m`](detectTPeaks.m)                   | T-peak detection            |
| [`detectTEnd.m`](detectTEnd.m)                       | T-end (Trapezium, default)  |
| [`detectTEndTangent.m`](detectTEndTangent.m)         | T-end (Tangent / CSE)       |
| [`detectTEndWavelet.m`](detectTEndWavelet.m)         | T-inflection (Wavelet)      |
| [`compareTEndMethods.m`](compareTEndMethods.m)       | Cross-validation            |
| [`computeRtIntervals.m`](computeRtIntervals.m)       | RT/RR intervals             |
| [`detectMissedBeats.m`](detectMissedBeats.m)         | Missed-beat detection       |
| [`computeCardiacPhase.m`](computeCardiacPhase.m)     | Phase 0–1 + systole label   |
| [`saveEcgResults.m`](saveEcgResults.m)               | Persist results             |
| [`plotEcgPeaks.m`](plotEcgPeaks.m)                   | Full-trace overlay plot     |
| [`generateDemoEcg.m`](generateDemoEcg.m)             | Synthetic test ECG          |
| [`runEcgDemo.m`](runEcgDemo.m)                       | Run on bundled demo data    |
| [`runStep1_DetectPeaks.m`](runStep1_DetectPeaks.m)   | R + T + T-end + ectopic     |
| [`runStep2_SystoleDiastole.m`](runStep2_SystoleDiastole.m) | Systole/diastole    |
| [`runStep3_TagHeartRate.m`](runStep3_TagHeartRate.m) | HR-band tagging             |
| [`hrv/runStep4_ComputeHRV.m`](hrv/runStep4_ComputeHRV.m) | HRV metrics + CSI/CPI     |
| [`hrv/robust_hrv-main/compute_rCSI_rCVI_type.m`](hrv/robust_hrv-main/compute_rCSI_rCVI_type.m) | Candia-Rivera CSI/CPI core |
| [`tagBeatsByHeartRate.m`](tagBeatsByHeartRate.m)     | Tertile / absolute tagging  |
| [`runEcgTests.m`](runEcgTests.m)                     | Smoke tests                 |
| [`erp/runErpAnalysis.m`](erp/runErpAnalysis.m)       | ERP condition comparison    |
| [`erp/plotErpResults.m`](erp/plotErpResults.m)       | ERP figures                 |
| [`erp/beatTableToConditions.m`](erp/beatTableToConditions.m) | Build conditions struct |
| [`erp/runErpDemo.m`](erp/runErpDemo.m)               | ERP demo script             |

---

## References

- **Pan J., Tompkins W.J. (1985).** *A real-time QRS detection algorithm.*
  IEEE Trans. Biomed. Eng. 32(3): 230–236.
  [doi:10.1109/TBME.1985.325370](https://doi.org/10.1109/TBME.1985.325370)
  — Derivative + squaring + MWI for T-wave suppression; 200 ms refractory period.

- **Bazett H.C. (1920).** *An analysis of the time-relations of
  electrocardiograms.* Heart 7: 353–370.
  — Original QTc = QT / √RR rate-correction formula; motivates the
  RR-adaptive T-peak search window (T-peak ≈ 0.3–0.5 × RR).

- **Vazquez-Seisdedos C.R., Neto J.E., Reyes E.J.M., Klautau A., Limão de
  Oliveira R.C. (2011).** *New approach for T-wave end detection on
  electrocardiogram: Performance in noisy conditions.* BioMed Eng OnLine 10:77.
  [doi:10.1186/1475-925X-10-77](https://doi.org/10.1186/1475-925X-10-77)
  — Trapezium (knee-point) T-end method.

- **Martinez J.P., Almeida R., Olmos S., Rocha A.P., Laguna P. (2004).**
  *A wavelet-based ECG delineator: Evaluation on standard databases.*
  IEEE Trans. Biomed. Eng. 51(4): 570–581.
  [doi:10.1109/TBME.2003.821031](https://doi.org/10.1109/TBME.2003.821031)
  — MODWT T-inflection (labelled T-end in CSE sense); `sym4` wavelet.

- **Lepeschkin E., Surawicz B. (1952).** *The measurement of the Q-T interval
  of the electrocardiogram.* Circulation 6: 378–388.
  — Original description of the tangent method (clinical T-end).

- **The CSE Working Party (1985).** *Recommendations for measurement standards
  in quantitative electrocardiography.* Eur. Heart J. 6: 815–825.
  — Standard annotation protocol underlying all CSE-compatible QT databases.
