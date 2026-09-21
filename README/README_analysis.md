# Handgrip + Auditory Task — Analysis Pipeline

**Last updated:** May 2026  
**Task:** Auditory spatial localization + prediction under low/high effort (handgrip). 2 sessions per subject.

---

## Overview

Subjects perform an auditory localization and prediction task while squeezing a handgrip at either LOW (10% MVC) or HIGH (60% MVC) effort. Effort condition is revealed per trial via a cue image. Each session = 1 auditory block (2 effort subblocks × 80 trials each). Pupil data is recorded via EyeLink; grip force via BIOPAC.

---

## Prerequisites Before Running Analysis

1. **Task data**: `<subjectID>_grip_session1.mat` and `_session2.mat` in `subject_task_data/<subjectID>/`
2. **Eye data**: `<subjectID>_eye_session1.asc` (EyeLink EDF exported as ASC via DataViewer)
3. **Convert eye data to CSV** (run once per session from terminal):
   ```
   python3 convert_eyelink_asc.py subject_task_data/<subjectID>/<subjectID>_eye_session1.asc
   ```
   → produces `<subjectID>_session1.csv`

---

## Running the Pipeline

Open `master_handgrip_analysis.m`, set `subjectID`, and run step by step.

---

## Step-by-Step Pipeline

### Step 1 — Build paths
```matlab
paths = effort_auditory_paths(subjectID);
```
Constructs all file paths for the subject. Edit `effort_auditory_paths.m` to change the root folder. All downstream functions take `paths` as their only input — no raw path strings anywhere else.

---

### Step 2 — Per-session preprocessing (run for s = 1 and s = 2)

#### `eyecleaning_handgrip(paths, s)`
- Reads raw pupil CSV (output of `convert_eyelink_asc.py`)
- Sets zero-pupils (blinks) to NaN; pads blink windows by 150 samples either side
- Interpolates linearly over blink gaps
- Computes mean pupil across both eyes
- Saves cleaned CSV + MAT: `<subjectID>_pupil_cleaned_session1.csv/.mat`

#### `check_trigger_alignment(paths, s)`
- Matches trigger codes shared between EyeLink (ms timestamps) and BIOPAC/task (GetSecs absolute timestamps)
- For each trigger code: computes mean and SD of `EyeLink_time_ms − task_time_ms`
- **Best codes for clock offset**: THRESHOLD_CROSS (61–66) — motor-locked, lowest jitter
- **Fallback codes**: EFFORT_CUE (51–56)
- **Exclude**: SOUND_ONSET (71–76, audio latency), LOCALIZATION/PREDICTION_CLICK (response-time variable)
- Saves offset table T to `<subjectID>_trigger_alignment_session1.mat`

#### `check_sampling_rates(paths, s)`
- Prints measured BIOPAC handgrip sampling rate (~27 Hz observed, ~37 ms/sample)
- Prints EyeLink sampling rate
- No files saved; informational only

---

### Step 3 — Single-session pupil + effort figures
```matlab
analyze_pupil_handgrip(paths, '1')   % or '2'
```
See Step 4 below — same function, just single-session mode.

---

### Step 4 — Merge sessions
```matlab
merge_sessions(paths)
```
- Requires both `_grip_session1.mat` and `_grip_session2.mat`
- Stacks `data.trials` tables (adds `sessionNum` column)
- Concatenates `effortLog`, `continuousEffort`, `triggerLog`
- Keeps session 1 scalar metadata (calibration, taskStart, etc.)
- Saves to `<subjectID>_grip_merged.mat`

---

### Step 5 — Pupil + effort analysis (single session or both)
```matlab
analyze_pupil_handgrip(paths, 'both')   % uses merged mat
analyze_pupil_handgrip(paths, '1')      % uses session 1 mat directly
analyze_pupil_handgrip(paths, '2')      % uses session 2 mat directly
```

**What this function does:**

1. **Loads grip mat** and pupil cleaned CSVs
2. **Clock alignment**: applies per-session offset (from trigger alignment T table) to shift EyeLink timestamps into GetSecs absolute time, matching all trial timestamps
3. **Timing sanity check** — printed to console:
   - Threshold → sound onset (~25 ms, = audio hardware latency; expected, not an error)
   - Threshold → Good job screen (~521 ms = holdMs + control-loop quantization; expected)
   - Cue → threshold by effort level (grip reaction time)
   - Voltage at gateEnd as fraction of threshold (proxy for release)
4. **Squeeze onset estimation**: finds first effort sample > 20% threshold between cueOnset and thresholdOnset; uncertainty = 1 BIOPAC sample (~37 ms)
5. **Safe window computation**: determines maximum post-event plotting window based on lag to next cue (5th percentile − 100 ms margin)
6. **Pupil epoch extraction + interpolation**: threshold-aligned and squeeze-aligned, baseline-corrected if enabled
7. **Effort trace extraction**: interpolates sparse 27 Hz effort log onto 1 ms grid per trial
8. **Figures saved to `figures/<subjectID>/`**:
   - `threshold_aligned_pupil.png` — HIGH vs LOW, aligned to threshold crossing
   - `squeeze_aligned_pupil.png` — HIGH vs LOW pupil (top) + effort traces (bottom)
   - `sound_aligned_pupil.png` — HIGH vs LOW aligned to sound onset
   - `cue_aligned_pupil.png` — anticipatory window (fixation → effort cue)

**Key timing nuances:**
- `soundOnset` = actual physical sound onset (PsychPortAudio confirmed DAC time). Use this for auditory ERP/pupil alignment. The 25 ms offset from thresholdOnset is real audio latency, not measurement error.
- `thresholdOnset` = when grip crossed threshold (GetSecs). Use for effort-locked analyses.
- `gateEnd` = when hold requirement completed (thresholdOnset + holdMs + control loop quantization). Effort log ends here — no samples after gateEnd.
- Pupil baseline window: 400 ms pre-cue (condition-blind fixation period). Do NOT baseline-correct using the cue period — it is anticipatory and condition-specific.
- `continuousEffort` (if present in data): full-session grip trace including between-trial periods. Falls back to gate-only `effortLog` for older data.

---

### Step 6 — Auditory accuracy
```matlab
analyze_auditory_accuracy(paths)
analyze_auditory_prediction_accuracy(paths)
```
- Uses `paths.mergedGripMat` (requires `merge_sessions` first)
- `analyze_auditory_accuracy`: localization error by effort condition, by trial type (CP/OB events vs non-events), bias over block
- `analyze_auditory_prediction_accuracy`: prediction error by trial type and effort condition

---

### Step 7 — Perceptual bias
```matlab
analyze_auditory_perceptual_bias(paths)
analyze_auditory_bias_after_surprise(paths)
```
- `analyze_auditory_perceptual_bias`: systematic directional bias in localization (left/right asymmetry) split by effort
- `analyze_auditory_bias_after_surprise`: how bias changes in trials following a changepoint or oddball

---

### Step 8 — Sanity checks
```matlab
plot_task_sequence(paths)
plot_angle_coverage(paths)
```
- `plot_task_sequence`: visualizes trial sequence (effort types, sound angles, events) to verify counterbalancing and block structure
- `plot_angle_coverage`: confirms sound angles cover the full azimuth range

---

### Step 9 — Group averages
```matlab
mean_analyze_pupil_handgrip(paths)
```
- Loops over `paths.allSubjects`, calls per-subject analysis, averages across subjects
- Saves group figures to `figures/group/`
- `mean_analyze_auditory_*` functions: to be added

---

## Key File Locations

| File | Description |
|---|---|
| `effort_auditory_paths.m` | All analysis-side paths — edit root folder here |
| `master_handgrip_analysis.m` | Top-level pipeline script |
| `convert_eyelink_asc.py` | EyeLink ASC → CSV conversion (run from terminal) |
| `eyecleaning_handgrip.m` | Blink removal + interpolation |
| `check_trigger_alignment.m` | EyeLink↔task clock offset computation |
| `check_sampling_rates.m` | BIOPAC + EyeLink rate diagnostics |
| `merge_sessions.m` | Merge session 1 + 2 grip mats |
| `analyze_pupil_handgrip.m` | Main pupil + effort analysis + figures |
| `analyze_auditory_accuracy.m` | Localization error analysis |
| `analyze_auditory_prediction_accuracy.m` | Prediction accuracy analysis |
| `analyze_auditory_perceptual_bias.m` | Directional localization bias |
| `analyze_auditory_bias_after_surprise.m` | Bias after changepoint/oddball |
| `plot_task_sequence.m` | Trial sequence visualization |
| `plot_angle_coverage.m` | Angle distribution check |
| `mean_analyze_pupil_handgrip.m` | Group-average pupil analysis |
| `shadedErrorBar.m` | Plotting utility (mean ± SEM shaded) |
| `subject_task_data/<subjectID>/` | Per-subject data files |
| `figures/<subjectID>/` | Per-subject output figures |
| `figures/group/` | Group-average figures |

---

## Common Issues

**"Trigger alignment mat not found"** — run `check_trigger_alignment(paths, s)` before `analyze_pupil_handgrip`

**"Merged grip mat not found"** — run `merge_sessions(paths)` before `analyze_pupil_handgrip(paths,'both')`

**Effort data warning about taskStart NaN** — the session .mat was saved from an incomplete/aborted run before the task loop started. Effort log cannot be aligned. Pupil analysis still works; effort traces will be skipped.

**Empty idx in effort search** — stale workspace variable. Run `clear` in MATLAB and rerun from the top.

**Unicode/non-ASCII parse error** — run the Python one-liner in the terminal to find and remove any non-ASCII characters that crept in via copy-paste.
