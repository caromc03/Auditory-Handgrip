# AI README — Merged Auditory + Effort Task (current build)

**Task family:** auditory localization / prediction + handgrip effort + pupil / EEG trigger synchronization
**Effort loop:** fish-style `getMostRecentSample` (non-daemon BIOPAC), **not** the daemon/`receiveMPData` branch.
**Theme:** animated "bee & picnic" variant (`prefs.animated = true`) with a classic fallback.
**Purpose:** give a developer or AI enough context to modify the task and analyze its output without rediscovering the architecture.

> This README was regenerated against the current code. Where it differs from older copies, the code wins. Key differences from pre-2026 docs are called out inline (search "CHANGED").

---

## 1. Executive summary

A merged task combining:

1. **Handgrip effort gating** using BIOPAC force data (LOW / HIGH only — **CHANGED:** `NO_EFFORT` removed).
2. **Auditory spatial playback** from an HRTF-selected wav bank (**CHANGED:** 1° resolution, folder `pulses_5x50ms/`).
3. **Localization response** on a front-plane arc.
4. **Prediction response** for the next sound location, omitted on the final sound trial of each subblock.
5. **Random feedback trials** within each subblock (event-guarded).
6. **EyeLink and optional EEG TTL triggers** sharing numeric codes.

The main task is organized **by auditory model first** (one model per session), then effort subblocks within:

```text
SESSION 1 (training enabled):
  TRAINING  : RANDOM model, 2 practice subblocks (effort order = session-1 main order)
  MAIN      : <session-1 model> block
                effort subblock 1
                effort subblock 2

SESSION 2 (no training):
  MAIN      : <session-2 model = the other model> block
                effort subblock 1
                effort subblock 2
```

Effort subblocks are LOW-dominant or HIGH-dominant, but **mixed per trial** (≈`effortMixPct` of trials are the dominant type). The block model and per-session effort order are counterbalanced across **8 orders** by subject number (see §3).

Master call pattern:

```matlab
paths = auditory_paths(whichComp, subjectID, sessionNum);   % CHANGED signature
prefs = auditoryTaskprefs(paths);
data  = run_auditoryTask(paths, prefs);
```

For lab handgrip use (non-daemon):

```matlab
SetupBiopac(1,20);
StartAcquisitionNoDaemon();
```

Do **not** mix this with the daemon branch.

---

## 2. File inventory

Core: `auditory_paths.m`, `auditoryTaskprefs.m`, `master_script.m`, `run_auditoryTask.m`.

Helpers (`mergedTask_*`): `buildSchedule`, `generateSequence`, `eventCode`, `sendTrigger`, `getArcLayout`, `collectArcResponse`, `drawMarker`, `drawFixation`, `circdiffDeg`, `initDevices`, `loadSoundBank`, `playAngleSound`, `playSoundSweep`, `listAudioDevices`, `probeBiopacRate`, `readEffortVolt`, `runCalibration`, `runEffortGate`, `waitAndSampleEffort`, `waitForSpace`, `waitOrAbort`, `saveSession`, `cleanup`, `showBanner`, `showEffortCue`, `showFeedback`, `showIntro`, `checkSoundMapping`.

Sanity after pulling a new copy:

```matlab
clear functions; rehash toolboxcache
which run_auditoryTask -all
which auditory_paths -all
which mergedTask_runEffortGate -all
which mergedTask_readEffortVolt -all
```

---

## 3. Counterbalancing (8 orders) — CHANGED

`auditory_paths` assigns an order from the subject number: `orderIdx = mod(subjectNumber - 1, 8) + 1`. Full factorial of three binary factors: session-1 block (the other runs in session 2), session-1 effort order, session-2 effort order (independent).

| Order | S1 block | S2 block | S1 effort | S2 effort |
|---|---|---|---|---|
| 1 | CHANGEPOINT | ODDBALL | LOW→HIGH | LOW→HIGH |
| 2 | CHANGEPOINT | ODDBALL | LOW→HIGH | HIGH→LOW |
| 3 | CHANGEPOINT | ODDBALL | HIGH→LOW | LOW→HIGH |
| 4 | CHANGEPOINT | ODDBALL | HIGH→LOW | HIGH→LOW |
| 5 | ODDBALL | CHANGEPOINT | LOW→HIGH | LOW→HIGH |
| 6 | ODDBALL | CHANGEPOINT | LOW→HIGH | HIGH→LOW |
| 7 | ODDBALL | CHANGEPOINT | HIGH→LOW | LOW→HIGH |
| 8 | ODDBALL | CHANGEPOINT | HIGH→LOW | HIGH→LOW |

`paths.subject.effortSubblockOrder` is the order for the **current** `sessionNum`; `paths.subject.effortOrderBothSessions` keeps both for provenance. Training (session 1 only) takes its effort order from the session-1 main order (`mergedTask_buildSchedule`).

---

## 4. Per-file notes

### `auditory_paths.m`
`selectedHRTF` auto-loaded from `calibration_data/<subjectID>_sonicom_calibration_result.mat`. Sounds resolve to `…/sonicom_front/<HRTF>/pulses_5x50ms/` (**CHANGED:** not `pinkNoise_750ms`); errors if missing or empty. Per-machine sound roots are guarded: running `whichComp==2` with empty Windows paths errors early. EDF destination is `paths.eyelinkDataDir` (one shared folder; the EDF filename encodes subject+session). Session files: `<id>_grip_session<N>.mat` / `.log`; `calibrationFile` always points to session 1.

### `auditoryTaskprefs.m`
All runtime parameters; expects `paths.subject` populated. Default hardware switches are off (`useHandgrip/useEyeLink/useParallelPort/sendEyelinkMsgs = false`). See `README_prefs.md` for the field-by-field reference. **CHANGED:** removed `displayInterval`, `images.squeezeMed`, `images.effortCueNo`, `effortCue.noBgColor/noLabelColor` (unused after NO_EFFORT/15° removal).

### `run_auditoryTask.m`
Runner. Flow: open log/diary → seed RNG → open PTB window → init devices (audio, sound bank, EyeLink, BIOPAC check, parallel port) → load textures (color-keyed sprites when animated) → **session 1: run calibration; session 2: load calibration from the session-1 `.mat`** → optional baseline fixation → **instructions (session 1 only)** → HRTF sweep → run the session's one main block (2 effort subblocks) → save partial/final → cleanup.

Notes:
- **CHANGED (bug fix):** `currentMainBlockType` is now assigned, so the 2nd effort subblock no longer re-fires `MAIN_BLOCK_START`/sweep/banner and the final `MAIN_BLOCK_END` fires.
- Sweep count: **session 1 plays two sweeps** (before training and before the main block); session 2 plays one. Intended.
- Per-trial effort type comes from the mixed `effortSequence`; trigger codes use the **per-trial** effort type, not the subblock dominant.

### `mergedTask_buildSchedule.m`
Builds the schedule. Training first (session 1). Training effort order = `prefs.main.effortSubblockOrder` (**CHANGED:** was subject parity). Each session emits one main block (the session's model) × 2 effort subblocks. Each subblock carries a per-trial `effortSequence` (dominant/minority mixed at `effortMixPct`, max-consecutive constrained).

### `mergedTask_generateSequence.m`
Internal angles `90..270` (display = internal − 180). `RANDOM` draws i.i.d. from `frontSoundDeg = 90:1:270`. `CHANGEPOINT`/`ODDBALL` use a hazard process with run-length floor/cap (`minSoundsBetweenEvents`/`maxSoundsBetweenEvents`); a solved free-coin probability keeps the realized event rate centered on `hazardRate`. Out-of-range draws are reflected into `[90,270]`. Quality criteria (event count within `hazardRate ± eventCountTolerance`, min angular jump `minEventAngleDist`) retried up to 1000×. **CHANGED:** the 15°-grid `local_step_type` labels are gone; ODDBALL walk trials are labelled `"Step"` (`"Initial"`/`"Oddball"` unchanged).

### `mergedTask_runCalibration.m`
Session-1 only. Rest baseline → 3 MVC squeezes → `zeroOffset` from rest, `mvcReferencePeak` = best peak. `lowThr = max(minThresholdVolts, lowThresholdPctOfMVC·peak)`, similarly high. Free-running reads, smoothed control signal for display. Skipped when `~useHandgrip && skipCalibrationWhenNoHandgrip`.

### `mergedTask_runEffortGate.m`
Online effort requirement (**CHANGED:** vestigial NO_EFFORT switch removed; LOW/HIGH only). Raw reads free-run and are logged; a smoothed control signal at `effortControlHz` drives the bar and threshold logic with a `effortDipGraceMs` dip grace. **Sound is played the instant `displayEff` first crosses threshold**, then a `holdMs`-long hold (**CHANGED: 500 ms**, not 200) yields the "Let go — Good job!" release screen (release samples captured). Simulated path (`~useHandgrip && simulateEffortWhenNoHandgrip`) draws the cue, waits `simulatedEffortDelaySec`, fires triggers, plays sound, simulates the hold. Threshold/sound triggers are emitted from inside the gate.

### `mergedTask_loadSoundBank.m` / `mergedTask_playAngleSound.m`
Loader preloads wavs, maps filenames to internal `90..270` (parser favors `az_([+-]\d+)`, mapping `internal = az + 180`), resamples via `interp1` if needed, channel-matches to `prefs.audio.channels`. Player stops any prior stream, fills, starts; nearest-angle fallback only if an exact angle is missing (with 1° bank it normally never triggers). **CHANGED:** the dead `OutDeviceChannels` GetStatus recheck was removed.

### `mergedTask_collectArcResponse.m`
Mouse-on-arc localization/prediction. **CHANGED (bug fix):** lower-half-plane clamp is directional (lower-left → left end, lower-right → right end) instead of snapping both to the right. macOS disables `SetMouse` warping (Retina/scaled-display fix) and draws a clamped marker. Returns immediately on click; ignores a button already down at window onset. `resp.angleDeg = 270 − angle` (internal 90..270).

### `mergedTask_showFeedback.m`
Shown only when `spec.doFeedback`; computes error regardless. Correct if `|errorDeg| < rad2deg(prefs.fdbk.cThresh)`. Animated theme hovers a bee at the true angle and uses the swatter marker. Internal `90=left / 180=front / 270=right`; display `−90/0/+90`.

### `mergedTask_cleanup.m`
Stops/receives EyeLink EDF to `devices.edfOutDir` (= `paths.eyelinkDataDir`), renamed to `prefs.edfFullName`; closes audio; stops/unloads BIOPAC; closes screen; restores cursor/keyboard.

### `mergedTask_eventCode.m` / `mergedTask_sendTrigger.m`
Code generation and TTL+EyeLink dispatch. See §6.

---

## 5. Trial flow (delivered sound trial)

```text
1. Pre-trial fixation (pupil baseline)
2. Dedicated effort-cue screen + EFFORT_CUE trigger
3. Effort gate (LOW/HIGH): squeeze to threshold
4. THRESHOLD_CROSS trigger at first crossing
5. Sound playback at threshold cross + SOUND_ONSET trigger
6. Hold (holdMs) -> release screen
7. Post-sound fixation
8. LOCALIZATION_ONSET trigger -> localization response -> LOCALIZATION_CLICK
9. Feedback (only if this trial was randomly selected, event-guarded)
10. PREDICTION_ONSET -> prediction response -> PREDICTION_CLICK  (skipped on the final sound of the subblock)
11. Trial row appended; effort + continuous traces logged
12. Minimum sound-to-sound interval (minITIsec) enforced
```

Failed effort (threshold not reached within `squeezeWindowMax`): sound NOT played, no localization/prediction, trial row saved with `success=false`, `soundPlayed=false`, `failureReason="THRESHOLD_NOT_REACHED"`. The same planned sound repeats until delivered; failed attempts don't consume a sound or feedback slot.

---

## 6. Triggers — CHANGED (renumbered after NO_EFFORT removal)

Codes come from `mergedTask_eventCode(prefs, eventName, effortType, subblockType)` and are dispatched/logged by `mergedTask_sendTrigger`. All stay in 1–255. Combo index:

```text
canonicalEffortTypes   = {LOW_EFFORT, HIGH_EFFORT}     -> LOW=1, HIGH=2
canonicalSubblockTypes = {RANDOM, CHANGEPOINT, ODDBALL} -> RND=1, CP=2, OB=3
comboIdx = (effortIdx-1)*3 + subIdx       % 1..6
```

| effort × model | combo |
|---|---|
| LOW + RANDOM | 1 |
| LOW + CHANGEPOINT | 2 |
| LOW + ODDBALL | 3 |
| HIGH + RANDOM | 4 |
| HIGH + CHANGEPOINT | 5 |
| HIGH + ODDBALL | 6 |

Block markers use the model only (`subIdx`): `MAIN_BLOCK_START = 10+subIdx` → CP **12**, OB **13**; `MAIN_BLOCK_END = 20+subIdx` → CP **22**, OB **23**. Training: `TRAINING_START=100`, `TRAINING_END=101`.

Combo-based events (base + combo):

| Event | base | LOW+RND | LOW+CP | LOW+OB | HIGH+RND | HIGH+CP | HIGH+OB |
|---|---|---|---|---|---|---|---|
| SUBBLOCK_START | 30 | 31 | 32 | 33 | 34 | 35 | 36 |
| SUBBLOCK_END | 40 | 41 | 42 | 43 | 44 | 45 | 46 |
| EFFORT_CUE | 50 | 51 | 52 | 53 | 54 | 55 | 56 |
| THRESHOLD_CROSS | 60 | 61 | 62 | 63 | 64 | 65 | 66 |
| SOUND_ONSET | 70 | 71 | 72 | 73 | 74 | 75 | 76 |
| LOCALIZATION_CLICK | 80 | 81 | 82 | 83 | 84 | 85 | 86 |
| PREDICTION_CLICK | 90 | 91 | 92 | 93 | 94 | 95 | 96 |
| LOCALIZATION_ONSET | 110 | 111 | 112 | 113 | 114 | 115 | 116 |
| PREDICTION_ONSET | 120 | 121 | 122 | 123 | 124 | 125 | 126 |

Codes use the **per-trial** effort type. Training trials are RANDOM, so they take combo 1 (LOW) or 4 (HIGH). Main-task trials are CP/OB → combos 2,3,5,6.

**Suggested alignment anchors:** main-task threshold codes **62, 63, 65, 66** (was 64/65/66/68/69 in the old 3-effort scheme — audit any hard-coded analysis). Effort cues 52/53/55/56 as a cross-check. Sound onsets 72/73/75/76. EyeLink receives the numeric code only; readable labels live in `data.triggerLog`.

---

## 7. Angle conventions

```text
internal 90  = displayed -90 = left
internal 180 = displayed   0 = front
internal 270 = displayed +90 = right
displayedAngle = internalAngle - 180
```

Trial fields: `soundAngleDeg` (internal 90..270), `playedAngle` (= resolved − 180), `desiredAngle` (= planned − 180), `perceptualReportDeg` / `predictedNextDeg` (internal). WAV filenames: `az_-090…→90`, `az_+000…→180`, `az_+090…→270`. If angles look flipped, inspect `loadSoundBank`, `collectArcResponse`, `showFeedback` together — do not change one in isolation.

---

## 8. Feedback logic

`local_make_feedback_mask` (in `run_auditoryTask`) selects feedback trials per subblock: training uses `prefs.training.nFeedbackTrialsPerSubblock` (or all trials if that's empty and `doFeedback`); main uses `prefs.main.nFeedbackTrialsPerSubblock`. Eligibility excludes changepoint/oddball event trials and the `feedbackEventGuard` trials after them (so feedback lands at event+guard+1 or later); lead-in trials before the first event stay eligible. The schedule-level `doFeedback=false` for MAIN is not the gate — the mask is. Failed attempts don't consume a feedback slot. Trial fields: `feedbackPlanned`, `feedbackEnabledInSubblock`, `feedbackShown`, `correct`.

---

## 9. Output `data` structure

Saved (atomically, temp-then-rename) to `paths.subject.results.sessionFile`. Top level: `paths`, `prefs`, `selectedHRTF`, `sessionFile`, `logFile`, `startDateTime`, `taskStart/taskEnd`, `schedule`, `calibration`, `triggerLog`, `trials`, `effortLog`, `continuousEffort`, `subblockSequences`, `notes`, `cleanup`, `aborted`, and `error` on crash.

- **`triggerLog`** — table `timestamp` (absolute GetSecs), `code`, `label`.
- **`effortLog`** — gate-window samples; `t_trial` (s from attempt start), `t_task` (s from `taskStart`), `v` (eff units = `max(0, raw − zeroOffset)`), plus indices/effortType/subblockType/phase.
- **`continuousEffort`** — whole-session grip trace; `t_task`, `v` (eff units), `phase` ∈ {`fixation`,`effort_cue`,`gate`,`release`,`failure_screen`,`post_sound`,`iti`}. `data.effortUnits='eff'`, `data.effortRecordingVersion=2` (v2: every phase is zero-offset-subtracted; v1 left non-gate phases raw). Guard with `isfield(data,'continuousEffort')`.
- **`calibration`** — `zeroOffset`, `mvcReferencePeak`, `lowThr`, `highThr`, etc.
- **`subblockSequences(schedIdx)`** — `spec`, `sequence` (with `soundAnglesDeg`, `generativeMeanDeg`, `hazardTrue`, `trialType`, `isRandom`), `feedbackMask`.
- **`trials`** — one row per delivered sound AND per failed attempt; columns identical across both paths (defaults set before the failure branch). Key fields: `phase`, `mainBlockType`, `effortType` (per-trial), `dominantEffortType`, `subblockType`, feedback/prediction fields, `success`, `soundPlayed`, `failureReason`, `thresholdOnset`, `soundOnset`, `soundAngleDeg`/`playedAngle`, `perceptualReportDeg`/`Error`, `predicted*`, `meanEffort`/`peakEffort`, timestamps.

Time bases: `triggerLog.timestamp` and most `trials` timing fields are **absolute GetSecs**; `effortLog.t_task` and `continuousEffort.t_task` are **relative to `taskStart`** (`abs = t_task + data.taskStart`).

---

## 10. Hardware notes

- **BIOPAC (non-daemon):** `SetupBiopac(1,20); StartAcquisitionNoDaemon();` then `getMostRecentSample`. Don't call the daemon. `readEffortVolt` returns the channel-`biopacInputChannel` voltage with a sanity clamp.
- **Parallel port / EEG:** `prefs.useParallelPort=true`, `LPTaddr=hex2dec('3FB8')`, `triggerPulseMs=20`. `ioObj` is returned separately from `initDevices` (not stored in `devices`).
- **EyeLink:** `useEyeLink=true`, `sendEyelinkMsgs=true`. Messages carry numeric codes; EDF lands in `paths.eyelinkDataDir`.
- **Audio:** PsychPortAudio. On Windows use `PsychPortAudio('GetDevices')` (not `audiodevinfo`). Helpful: `latencyClass=0`, `sampleRate=44100`, `allowChannelFallback=true`, `debugListDevices=true`.
- **Screen/debug:** `task.debug=true` → transparent window + visible cursor; `task.fullScreen` toggles fullscreen vs `debugRect`; `skipSyncTests` for dev only.

---

## 11. Common modifications

```matlab
prefs.main.nSoundTrialsPerSubblock = 85;          % trials per effort subblock
prefs.training.nSoundTrials = 6;                  % per practice subblock
prefs.main.nFeedbackTrialsPerSubblock = 5;
prefs.task.hazardRate = 0.15;
prefs.task.sigma = 15;                            % generative SD (deg) — placeholder for piloting
prefs.lowThresholdPctOfMVC = 0.05;                % current values; confirm for real runs
prefs.highThresholdPctOfMVC = 0.40;
prefs.holdMs = 500;
prefs.animated = true;                            % false -> classic theme
```

Block/effort order are set by subject number — to force a layout for testing, override `prefs.main.mainBlockOrder` / `prefs.main.effortSubblockOrder` after building prefs. Move arc labels in `mergedTask_getArcLayout`. Cue images come from `paths.task.images.effortCueLow/High`.

---

## 12. Pitfalls

1. **Trigger numbers changed** with NO_EFFORT removal (§6). Audit hard-coded analysis codes.
2. **Internal vs display angle** (90/180/270 vs −90/0/+90) — change all four angle sites together or not at all.
3. **Per-trial vs dominant effort:** triggers and `trials.effortType` are per-trial; `dominantEffortType` is the subblock label.
4. **Failed attempts are saved rows** — exclude with `success & soundPlayed` for auditory analyses.
5. **Final sound of a subblock has no prediction** (`predictionAsked=false`).
6. **Nearest-angle fallback** can make `resolvedAngle ≠ planned`; always analyze from `soundAngleDeg`/`playedAngle`.
7. **`taskBarMaxMinimum` can override `taskBarMaxFixed`** — lower both to zoom the bar below it.
8. **Effort units:** v2 makes all `continuousEffort` phases eff units; guard old v1 data.
9. **Mac vs Windows arc:** macOS uses the no-warp directional-clamp path by design.
10. **Don't mix daemon and non-daemon BIOPAC.**

---

## 13. Smoke test (Mac, no hardware)

```matlab
clear functions; rehash toolboxcache
subjectID = 'sub001';      % needs calibration_data/sub001_sonicom_calibration_result.mat
paths = auditory_paths(1, subjectID, 1);
prefs = auditoryTaskprefs(paths);
prefs.useHandgrip = false; prefs.useEyeLink = false; prefs.useParallelPort = false;
prefs.task.debug = true;   prefs.task.fullScreen = false;
data = run_auditoryTask(paths, prefs);
```

Lab handgrip: `SetupBiopac(1,20); StartAcquisitionNoDaemon();` then run with `whichComp=2`, `prefs.useHandgrip=true`.

---

## 14. Invariants

1. Internal auditory angles are `90..270`; display is internal − 180.
2. One auditory model per session; subblocks are effort conditions (LOW/HIGH).
3. Trigger meanings are fixed across order randomization (but changed once, when NO_EFFORT was removed).
4. Effort-trace time is task-relative; triggers/trial timestamps are absolute GetSecs.
5. Non-daemon `getMostRecentSample` branch.
