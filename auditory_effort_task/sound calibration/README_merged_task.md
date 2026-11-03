# AI README — Merged Auditory + Effort Task (build of 2026-09-21)

**Task family:** auditory localization / prediction + handgrip effort + pupil / EEG trigger synchronization
**Effort loop:** fish-style `getMostRecentSample` (non-daemon BIOPAC), **not** the daemon/`receiveMPData` branch.
**Theme:** animated "bee & picnic" variant (`prefs.animated = true`) with a classic fallback.
**Purpose:** give a developer or AI enough context to modify the task and analyze its output without rediscovering the architecture.

> Regenerated against the current code (September 2026). Where this file differs from older copies, the code wins. Everything new since the previous README is marked **NEW (2026-09)**.

---

## 0. What changed in September 2026

1. **Three runs per subject instead of two.** A separate **training run** (`sessionNum = 0`) does the handgrip calibration, the instructions and the two practice blocks, and is followed automatically by the explainer of the two bee environments. Sessions 1 and 2 load the calibration from the training file and run one main block each. §1, §4.
2. **In-task reminder.** With `prefs.simulationBlock = 1`, each main session starts with a short text + animation reminder of *its own* environment only (`simulation_blockReminder.m`). Logged with `SIM_REMINDER_START/END` marker rows. §4, §6.
3. **Photometer-matched colors.** All condition-relevant colors were measured on the 426C monitor (2026-09-17) and set to one luminance, 29.94 cd/m². Four pref colors changed, the window now loads the identity gamma table, and the sprites (`bee`, `picnic`, `swatter`, `low`, `high`) were redrawn with palette colors only. §4, §10, `README_prefs.md`.
4. **Draw order fix.** Arc labels (`0° front`, `-90° left`, `+90° right`) are drawn before the swatter/bee, so the sprites cover the labels at the arc ends, not the other way round. §4.
5. **Explainer restructured.** All wording and tunables live in `simulation_functions/sim_defaults.m`, shared by the full explainer and the reminder. The intro shown before training no longer mentions the two environments; the explainer opens with "now the main task".

---

## 1. Executive summary

A merged task combining:

1. **Handgrip effort gating** using BIOPAC force data (LOW / HIGH only; `NO_EFFORT` removed).
2. **Auditory spatial playback** from an HRTF-selected wav bank (1° resolution, folder `pulses_5x50ms/`).
3. **Localization response** on a front-plane arc.
4. **Prediction response** for the next sound location, omitted on the final sound trial of each subblock.
5. **Random feedback trials** within each subblock (event-guarded).
6. **EyeLink and optional EEG TTL triggers** sharing numeric codes.

The main task is organized **by auditory model first** (one model per session), then effort subblocks within. **NEW (2026-09):** the run structure is

```text
TRAINING RUN  (sessionNum = 0, once per subject)
  handgrip calibration (rest + 3 MVC squeezes)
  optional baseline fixation
  instructions: picnic, bees, swatter/handgrip, response arc   (nothing about environments)
  HRTF sweep
  TRAINING : RANDOM model, 2 practice subblocks (effort order = session-1 main order), feedback on
  "Practice complete!"  ->  master_script then runs simulation_auditoryTask:
                            "now the main task", the beehive, both environments explained + animated

SESSION 1  (sessionNum = 1)
  calibration loaded from <id>_grip_training.mat
  optional baseline fixation
  HRTF sweep
  short reminder of <session-1 model> only            (prefs.simulationBlock = 1)
  MAIN : <session-1 model> block
           effort subblock 1
           effort subblock 2

SESSION 2  (sessionNum = 2)
  same as session 1, with <session-2 model = the other model>
```

Effort subblocks are LOW-dominant or HIGH-dominant, but **mixed per trial** (≈`effortMixPct` of trials are the dominant type). The block model and per-session effort order are counterbalanced across **8 orders** by subject number (§3).

Master call pattern (`master_script.m`):

```matlab
whichComp = 1; subjectID = 'sub001'; sessionNum = 0;   % 0 = training (+ explainer), then 1, then 2
paths = auditory_paths(whichComp, subjectID, sessionNum);
prefs = auditoryTaskprefs(paths);
data  = run_auditoryTask(paths, prefs);
if sessionNum == 0 && ~data.aborted
    simulation_auditoryTask(prefs, paths);     % explainer, own window, no recording
end
```

For lab handgrip use (non-daemon):

```matlab
SetupBiopac(1,20);
StartAcquisitionNoDaemon();
```

Do **not** mix this with the daemon branch.

---

## 2. File inventory

**Core:** `auditory_paths.m`, `auditoryTaskprefs.m`, `master_script.m`, `run_auditoryTask.m`.

**Helpers (`mergedTask_*`):** `buildSchedule`, `generateSequence`, `eventCode`, `sendTrigger`, `getArcLayout`, `collectArcResponse`, `drawMarker`, `drawFixation`, `circdiffDeg`, `initDevices`, `loadSoundBank`, `playAngleSound`, `playSoundSweep`, `listAudioDevices`, `probeBiopacRate`, `readEffortVolt`, `runCalibration`, `runEffortGate`, `waitAndSampleEffort`, `waitForSpace`, `waitOrAbort`, `saveSession`, `cleanup`, `showBanner`, `showEffortCue`, `showFeedback`, `showIntro`, `openWindow`, `checkSoundMapping`.

**Explainer + reminder (NEW 2026-09):**
- `simulation_auditoryTask.m` — full explainer (own window, audio via `initDevices` with hardware flags off).
- `simulation_blockReminder.m` — in-task reminder of one environment (uses the task's window and audio).
- `simulation_functions/` — `sim_defaults.m` (all tunables + wording, modes `'full'` / `'reminder'`), `sim_textScreen`, `sim_baseScene`, `sim_renderScene`, `sim_changepoint`, `sim_oddball`, `sim_revealBees`, `sim_gaussianCurve`, `sim_stepArrow`, `sim_drawSprite`, `sim_angleXY`, `sim_loadSpriteRGBA`, `sim_playBeeSound`.

**Calibration tools (NEW 2026-09, not called by the task):**
- `colorLumCheck.m` — photometer workflow: `'ramps'` mode characterizes the monitor (17 screens), `'colors'` mode measures a color list against a luminance target and prints corrected RGB values. Keeps `monitorRamps_<label>_<date>.mat` and `colorCheck_<label>_<date>.csv/.png`.
- `recolorToPalette.m` — forces a PNG to contain only listed palette colors (nearest-color replacement + speckle cleanup) and reports each picture's coloured area.

**Images (`Images/`):** `bee.png`, `picnic.png`, `swatter.png`, `low.png`, `high.png` are palette-only redraws (see §10). `hive.png`, `head.png`, `squeezeLow/High.png`, `rest.png` are unchanged originals.

Sanity after pulling a new copy:

```matlab
clear functions; rehash toolboxcache
which run_auditoryTask -all
which auditory_paths -all
which simulation_blockReminder -all
which sim_defaults -all
```

---

## 3. Counterbalancing (8 orders)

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

`paths.subject.effortSubblockOrder` is the order for the **current** run; `paths.subject.effortOrderBothSessions` keeps both for provenance. **NEW (2026-09):** for the training run (`sessionNum = 0`) `auditory_paths` returns the session-1 effort order, so the two practice blocks follow the session-1 order (`mergedTask_buildSchedule`). The explainer shows the two environments in `prefs.main.mainBlockOrder` order, i.e. the order the subject will meet them.

---

## 4. Per-file notes

### `auditory_paths.m`
`selectedHRTF` auto-loaded from `calibration_data/<subjectID>_sonicom_calibration_result.mat`. Sounds resolve to `…/sonicom_front/<HRTF>/pulses_5x50ms/`; errors if missing or empty. Per-machine sound roots are guarded (`whichComp==2` with empty Windows paths errors early). EDF destination is `paths.eyelinkDataDir`.
**NEW (2026-09):** `sessionNum = 0` is the training run. `paths.subject.isTraining`, `paths.subject.runTag` (`'training'`, `'session1'`, `'session2'`). Result files: `<id>_grip_training.mat/.log`, `<id>_grip_session<N>.mat/.log`. `paths.subject.calibrationFile` **always points to the training file**.

### HRTF calibration (separate day, `hrtf_calibration/` folder inside task_code)  (new 2026-09)
Four standalone scripts, all reading paths from `auditory_paths(whichComp)` (no subject):
- `exportHrtfPanel(panelIDs, destRoot)` — run once on the Mac: copies only `pulses_5x50ms` of the shortlisted HRTFs (about 20 MB each) into a small folder; that folder becomes `paths.sounds.sonicomFrontRoot` on the lab computer. The full bank (all donors, both stimuli) stays on the Mac / external disk for screening only.
- `hrtfCalibration(subjectID, whichComp)` — the participant hears the panel HRTFs (4 by default) at 6 angles x 2 reps (48 sounds, fully shuffled) and clicks on a front arc; each HRTF is scored (mean absolute error, bias, slope); best is saved to `<calibrationDataDir>/<id>_sonicom_calibration_result.mat` (+ .json) with `assignmentMethod = 'calibration'`, the trial table, the scores and `poorCalibrationFlag`. No front/back option and no mention of it; only after the confirmation sweep one question (in front / behind / mixed) is stored in `result.frontBack` for the record. `'simulate', true` dry-runs the whole pipeline without a participant.
- `assignHRTF(subjectID, hrtfID, whichComp)` — manual assignment in the same file format; `assignHRTF('list')` shows all assignments.
- `playCalibratedHRTF(subjectID, whichComp)` — session-day check: plays the assigned HRTF left to right from the exact folder the task will load.
The task itself is unchanged: `auditory_paths` reads `result.selectedHRTF` and loads `<sonicomFrontRoot>/<HRTF>/pulses_5x50ms/`.

### `auditoryTaskprefs.m`
All runtime parameters; expects `paths.subject` populated. Default hardware switches are off. See `README_prefs.md`.
**NEW (2026-09):** `prefs.isTraining`, `prefs.simulationBlock` (reminder on/off), `prefs.task.useIdentityClut` (keep true), `prefs.sim.reminder.*` (reminder timing), photometer-matched colors (`effortCue.low/highLabelColor`, `barBackColor`, `barFillColor`, `thrLineColor`). Training EDF names: `S001T` / `sub001_eye_training.edf`.

### `master_script.m`
Sets `whichComp`, `subjectID`, `sessionNum`; prints the run's block/effort order; runs `run_auditoryTask`; **after a training run that was not aborted, runs `simulation_auditoryTask(prefs, paths)`**. If training is aborted with TAB, run the explainer by hand.

### `run_auditoryTask.m`
Runner. Flow: open log/diary → seed RNG → open PTB window (**identity CLUT loaded**) → init devices → load textures (color-keyed sprites when animated) → **training run: `mergedTask_runCalibration`; sessions 1 and 2: load `data.calibration` from the training file** (clear error if the file is missing) → optional baseline fixation → **instructions (training run only)** → HRTF sweep (training run) → schedule loop → save partial/final → cleanup.

In the schedule loop, at the first MAIN spec of a session: HRTF sweep → **reminder (`local_run_block_reminder`)** → `MAIN_BLOCK_START` trigger → block banner. The reminder therefore sits **outside** the block markers; a failure inside it is downgraded to a warning (TAB still aborts). Each run plays exactly one sweep.

Notes:
- `currentMainBlockType` is assigned, so the 2nd effort subblock does not re-fire `MAIN_BLOCK_START`/sweep/banner, and the final `MAIN_BLOCK_END` fires.
- Per-trial effort type comes from the mixed `effortSequence`; trigger codes use the **per-trial** effort type.
- End screen says "Practice complete!" in the training run, "Task complete!" otherwise.

### `mergedTask_openWindow.m`
Opens the PTB window. **NEW (2026-09):** calls `LoadIdentityClut(window.onScreen)` right after opening (guarded by `prefs.task.useIdentityClut`; a failure becomes a warning, `window.identityClutLoaded = false`). The photometer matching was done with this table loaded, so **nothing may load another gamma table afterwards**. Sets the alpha blend function, hides the cursor outside debug.

### `mergedTask_buildSchedule.m`
Training run: 2 practice subblocks (LOW- and HIGH-dominant, session-1 effort order), then **returns with no main block**. Sessions 1 and 2: one main block (the session's model) × 2 effort subblocks. Each subblock carries a per-trial `effortSequence` (dominant/minority mixed at `effortMixPct`, max-consecutive constrained).

### `mergedTask_showIntro.m`
Training run only. Four themed pages: picnic and bees (bee picture), handgrip/effort requirement, the response arc, "you will now do two practice rounds with feedback" + basket. **On purpose it says nothing about the beehive or the two environments**; those are introduced by the explainer after practice. Classic pages likewise end with "two practice blocks".

### `simulation_auditoryTask.m` (explainer)
Own window (`mergedTask_openWindow`, so identity CLUT too), audio through `mergedTask_initDevices` with EyeLink/BIOPAC/port off, no triggers. Screens: "Now the Main Task" (hive picture) → "Two Kinds of Bee Behavior" (bee picture) → per environment, in `mainBlockOrder` order: text screen + animation (`sim_changepoint` / `sim_oddball`) → "You're Ready" (mentions the per-session reminder). Wording and timing from `sim_defaults(prefs, 'full')`; overrides via `prefs.sim.*`.

### `simulation_blockReminder.m` (reminder)
`info = simulation_blockReminder(window, prefs, devices, blockType, abortKey)`. For `'CHANGEPOINT'` or `'ODDBALL'` shows one text screen ("Reminder: …", SPACE to continue) and the shortened animation of that environment only; anything else returns immediately. Draws into the task's window, plays bee sounds through `devices.pah`/`soundBank`, restores text size/style/font, closes its textures. Settings from `sim_defaults(prefs, 'reminder')`: 3 bees per phase, 3 + 2 drift steps, 20-frame fades, instant bell curve, ~35–40 % of the full animation's length. Returns `shown`, `blockType`, `tStart`, `tEnd`, `durationSec`.

### `simulation_functions/sim_defaults.m`
Single source of every explainer/reminder tunable and text. Precedence: built-in defaults → `prefs.sim.<field>` → (reminder mode only) reminder defaults → `prefs.sim.reminder.<field>`. Curve and arrow colors are palette colors (mustard `[143 129 29]`, gray `[128 128 128]`).

### `mergedTask_generateSequence.m`
Internal angles `90..270` (display = internal − 180). `RANDOM` draws i.i.d. from `frontSoundDeg = 90:1:270`. `CHANGEPOINT`/`ODDBALL` use a hazard process with run-length floor/cap (`minSoundsBetweenEvents`/`maxSoundsBetweenEvents`); a solved free-coin probability keeps the realized event rate centered on `hazardRate`. Out-of-range draws are reflected into `[90,270]`. Quality criteria (event count within `hazardRate ± eventCountTolerance`, min angular jump `minEventAngleDist`) retried up to 1000×. ODDBALL walk trials are labelled `"Step"` (`"Initial"`/`"Oddball"` unchanged).

### `mergedTask_runCalibration.m`
**Training run only.** Rest baseline → 3 MVC squeezes → `zeroOffset` from rest, `mvcReferencePeak` = best peak. `lowThr = max(minThresholdVolts, lowThresholdPctOfMVC·peak)`, similarly high. Skipped when `~useHandgrip && skipCalibrationWhenNoHandgrip`. Sessions 1 and 2 reuse the saved struct (thresholds are not remeasured on later days).

### `mergedTask_runEffortGate.m`
Online effort requirement (LOW/HIGH). Raw reads free-run and are logged; a smoothed control signal at `effortControlHz` drives the bar and threshold logic with an `effortDipGraceMs` dip grace. **Sound is played the instant `displayEff` first crosses threshold**, then a `holdMs = 500` ms hold yields the "Let go — Good job!" release screen (release samples captured). Simulated path (`~useHandgrip && simulateEffortWhenNoHandgrip`) draws the cue, waits `simulatedEffortDelaySec`, fires triggers, plays sound, simulates the hold. Threshold/sound triggers are emitted from inside the gate.

### `mergedTask_loadSoundBank.m` / `mergedTask_playAngleSound.m`
Loader preloads wavs, maps filenames to internal `90..270` (parser favors `az_([+-]\d+)`, `internal = az + 180`), resamples via `interp1` if needed, channel-matches to `prefs.audio.channels`. Player stops any prior stream, fills, starts; nearest-angle fallback only if an exact angle is missing.

### `mergedTask_collectArcResponse.m`
Mouse-on-arc localization/prediction. Lower-half-plane clamp is directional (lower-left → left end, lower-right → right end). macOS disables `SetMouse` warping and draws a clamped marker. Returns on click; ignores a button already down at onset. `resp.angleDeg = 270 − angle` (internal 90..270). **NEW (2026-09):** draw order is arc → basket → instruction → **arc labels → swatter/dot** → status line, so the marker covers the labels at the ends.

### `mergedTask_showFeedback.m`
Shown only when `spec.doFeedback`; computes error regardless. Correct if `|errorDeg| < rad2deg(prefs.fdbk.cThresh)`. Animated theme hovers a bee at the true angle and shows the swatter at the reported angle. **NEW (2026-09):** labels are drawn before the swatter and the bee.

### `mergedTask_cleanup.m`
Stops/receives EyeLink EDF to `devices.edfOutDir` (= `paths.eyelinkDataDir`), renamed to `prefs.edfFullName`; closes audio; stops/unloads BIOPAC; closes screen (restores the original gamma table); restores cursor/keyboard.

### `mergedTask_eventCode.m` / `mergedTask_sendTrigger.m`
Code generation and TTL+EyeLink dispatch. See §6.

---

## 5. Trial flow (delivered sound trial)

```text
1. Pre-trial fixation (pupil baseline, bg [15 15 15])
2. Dedicated effort-cue screen (bg [12 12 12], low.png / high.png) + EFFORT_CUE trigger
3. Effort gate (LOW/HIGH): squeeze to threshold
4. THRESHOLD_CROSS trigger at first crossing
5. Sound playback at threshold cross + SOUND_ONSET trigger
6. Hold (holdMs) -> release screen
7. Post-sound fixation (bg [10 10 10])
8. LOCALIZATION_ONSET trigger -> localization response -> LOCALIZATION_CLICK
9. Feedback (only if this trial was randomly selected, event-guarded)
10. PREDICTION_ONSET -> prediction response -> PREDICTION_CLICK  (skipped on the final sound of the subblock)
11. Trial row appended; effort + continuous traces logged
12. Minimum sound-to-sound interval (minITIsec) enforced
```

Failed effort (threshold not reached within `squeezeWindowMax`): sound NOT played, no localization/prediction, trial row saved with `success=false`, `soundPlayed=false`, `failureReason="THRESHOLD_NOT_REACHED"`. The same planned sound repeats until delivered; failed attempts don't consume a sound or feedback slot.

---

## 6. Triggers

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

Codes use the **per-trial** effort type. Training trials are RANDOM, so they take combo 1 (LOW) or 4 (HIGH). Main-task trials are CP/OB → combos 2,3,5,6. (These numbers date from the NO_EFFORT removal; audit any older hard-coded analysis.)

**NEW (2026-09): log-only reminder markers.** `SIM_REMINDER_START_<CHANGEPOINT|ODDBALL>` and `SIM_REMINDER_END_<…>` are appended to `data.triggerLog` with **`code = NaN`** (no parallel-port pulse) and, when `sendEyelinkMsgs` is on, sent as EyeLink messages with the same label. They bracket the reminder, which precedes `MAIN_BLOCK_START` (12/13). Filter `isfinite(triggerLog.code)` before matching against EEG TTL codes.

**Suggested alignment anchors:** main-task threshold codes **62, 63, 65, 66**; effort cues 52/53/55/56 as a cross-check; sound onsets 72/73/75/76. EyeLink receives the numeric code only; readable labels live in `data.triggerLog`.

---

## 7. Angle conventions

```text
internal 90  = displayed -90 = left
internal 180 = displayed   0 = front
internal 270 = displayed +90 = right
displayedAngle = internalAngle - 180
```

Trial fields: `soundAngleDeg` (internal 90..270), `playedAngle` (= resolved − 180), `desiredAngle` (= planned − 180), `perceptualReportDeg` / `predictedNextDeg` (internal). WAV filenames: `az_-090…→90`, `az_+000…→180`, `az_+090…→270`. The explainer/reminder work in display degrees (`prefs.sim.*` angles: −90 left, 0 front, +90 right) and add 180 when playing a sound. If angles look flipped, inspect `loadSoundBank`, `collectArcResponse`, `showFeedback` together.

---

## 8. Feedback logic

`local_make_feedback_mask` (in `run_auditoryTask`) selects feedback trials per subblock: training uses `prefs.training.nFeedbackTrialsPerSubblock` (or all trials if that's empty and `doFeedback`); main uses `prefs.main.nFeedbackTrialsPerSubblock`. Eligibility excludes changepoint/oddball event trials and the `feedbackEventGuard` trials after them; lead-in trials before the first event stay eligible. The schedule-level `doFeedback=false` for MAIN is not the gate; the mask is. Failed attempts don't consume a feedback slot. Trial fields: `feedbackPlanned`, `feedbackEnabledInSubblock`, `feedbackShown`, `correct`.

---

## 9. Output `data` structure

Saved (atomically, temp-then-rename) to `paths.subject.results.sessionFile`: `<id>_grip_training.mat`, `<id>_grip_session1.mat`, `<id>_grip_session2.mat`. Top level: `paths`, `prefs`, `selectedHRTF`, `sessionFile`, `logFile`, `startDateTime`, `taskStart/taskEnd`, `schedule`, `calibration`, `triggerLog`, `trials`, `effortLog`, `continuousEffort`, `subblockSequences`, `notes`, `cleanup`, `aborted`, and `error` on crash.

- **`triggerLog`** — table `timestamp` (absolute GetSecs), `code`, `label`. **NEW:** contains NaN-code marker rows for the reminder (§6).
- **`notes.simReminder`** (sessions 1 and 2, NEW) — struct array from `simulation_blockReminder`: `shown`, `blockType`, `tStart`, `tEnd`, `durationSec`. `notes.trainingFirst` = `prefs.training.enable`.
- **`calibration`** — `zeroOffset`, `mvcReferencePeak`, `lowThr`, `highThr`, etc. Measured in the training run; copied into the session files.
- **`effortLog`** — gate-window samples; `t_trial` (s from attempt start), `t_task` (s from `taskStart`), `v` (eff units = `max(0, raw − zeroOffset)`), plus indices/effortType/subblockType/phase.
- **`continuousEffort`** — whole-run grip trace; `t_task`, `v` (eff units), `phase` ∈ {`fixation`,`effort_cue`,`gate`,`release`,`failure_screen`,`post_sound`,`iti`}. `data.effortUnits='eff'`, `data.effortRecordingVersion=2`. The reminder is not sampled.
- **`subblockSequences(schedIdx)`** — `spec`, `sequence` (with `soundAnglesDeg`, `generativeMeanDeg`, `hazardTrue`, `trialType`, `isRandom`), `feedbackMask`.
- **`trials`** — one row per delivered sound AND per failed attempt; columns identical across both paths. Key fields: `phase` (`TRAINING`/`MAIN`), `mainBlockType`, `effortType` (per-trial), `dominantEffortType`, `subblockType`, feedback/prediction fields, `success`, `soundPlayed`, `failureReason`, `thresholdOnset`, `soundOnset`, `soundAngleDeg`/`playedAngle`, `perceptualReportDeg`/`Error`, `predicted*`, `meanEffort`/`peakEffort`, timestamps.

Time bases: `triggerLog.timestamp` and most `trials` timing fields are **absolute GetSecs**; `effortLog.t_task` and `continuousEffort.t_task` are **relative to `taskStart`**.

---

## 10. Hardware and display notes

- **BIOPAC (non-daemon):** `SetupBiopac(1,20); StartAcquisitionNoDaemon();` then `getMostRecentSample`. Don't call the daemon.
- **Parallel port / EEG:** `prefs.useParallelPort=true`, `LPTaddr=hex2dec('3FB8')`, `triggerPulseMs=20`. `ioObj` is returned separately from `initDevices`.
- **EyeLink:** `useEyeLink=true`, `sendEyelinkMsgs=true`. Messages carry numeric codes (plus the reminder labels); EDF lands in `paths.eyelinkDataDir` as `<id>_eye_training.edf` / `<id>_eye_session<N>.edf`.
- **Audio:** PsychPortAudio. On Windows use `PsychPortAudio('GetDevices')`. Helpful: `latencyClass=0`, `sampleRate=44100`, `allowChannelFallback=true`, `debugListDevices=true`.
- **Screen/debug:** `task.debug=true` → transparent window + visible cursor; `task.fullScreen` toggles fullscreen vs `debugRect`; `skipSyncTests` for dev only.
- **Display calibration (NEW 2026-09).** Room 426C monitor, measured 2026-09-17 with the identity gamma table loaded: black 1.28 cd/m², gun maxima above black R 23.81 / G 84.79 / B 8.01, white 120.7 cd/m² (guns add to within 2.3 %). Every condition-relevant color sits at **29.94 cd/m² ± 3 %** (the luminance of the localization arc). The matching holds only with the identity CLUT, the same monitor settings and the same room lighting; re-run `colorLumCheck.m` (`'colors'` mode, 20 screens) after any change and before data collection. Full color table in `README_prefs.md`.
- **Sprites.** `bee.png` (mustard + gray/light edges), `picnic.png` (brown, beige, a dimmer red blanket, black gaps), `swatter.png` (teal-gray), `low.png`/`high.png` (slate blue on `[12 12 12]`) contain only palette colors, so their light output equals coloured area × target luminance. Coloured share of each image: bee ≈ 12 %, basket ≈ 26 %, swatter ≈ 8 %, low 4.1 %, high 4.6 %. New pictures must go through `recolorToPalette.m`; an image tool never hits exact RGB values.

---

## 11. Common modifications

```matlab
prefs.main.nSoundTrialsPerSubblock = 85;          % trials per effort subblock
prefs.training.nSoundTrials = 6;                  % per practice subblock
prefs.main.nFeedbackTrialsPerSubblock = 5;
prefs.task.hazardRate = 0.15;
prefs.task.sigma = 15;                            % generative SD (deg); also the explainer's bell spread
prefs.lowThresholdPctOfMVC = 0.05;
prefs.highThresholdPctOfMVC = 0.40;
prefs.holdMs = 500;
prefs.animated = true;                            % false -> classic theme
prefs.simulationBlock = 1;                        % 0 = no in-task reminder
prefs.sim.reminder.nBeesCP = 3;                   % reminder length knobs (see README_prefs)
prefs.anim.basketScale = 1.00;                    % basket size vs head size (0.65 puts it near the swatter's size)
```

Block/effort order are set by subject number; to force a layout for testing, override `prefs.main.mainBlockOrder` / `prefs.main.effortSubblockOrder` after building prefs. Explainer/reminder wording: `sim_defaults.m` or `prefs.sim.txt.*` / `prefs.sim.reminder.txt.*`. Arc labels: `mergedTask_getArcLayout`.

---

## 12. Pitfalls

1. **Run order matters.** Sessions 1 and 2 refuse to start without `<id>_grip_training.mat`. Run `sessionNum = 0` first.
2. **Never load a gamma table after `mergedTask_openWindow`.** `LoadIdentityClut` returns the *old* table; loading that back undoes the calibration. The old `colorSandbox` scripts did exactly this.
3. **The color matching is tied to the rig.** Different monitor, brightness setting, computer or room light → re-measure with `colorLumCheck.m`.
4. **`triggerLog` has NaN codes** (reminder markers). Filter with `isfinite(code)` before aligning to EEG.
5. **Trigger numbers changed** with NO_EFFORT removal (§6). Audit hard-coded analysis codes.
6. **Internal vs display angle** (90/180/270 vs −90/0/+90): change all angle sites together or not at all.
7. **Per-trial vs dominant effort:** triggers and `trials.effortType` are per-trial; `dominantEffortType` is the subblock label.
8. **Failed attempts are saved rows**: exclude with `success & soundPlayed` for auditory analyses.
9. **Final sound of a subblock has no prediction** (`predictionAsked=false`).
10. **Nearest-angle fallback** can make `resolvedAngle ≠ planned`; analyze from `soundAngleDeg`/`playedAngle`.
11. **`taskBarMaxMinimum` can override `taskBarMaxFixed`.**
12. **Effort units:** v2 makes all `continuousEffort` phases eff units; guard old v1 data.
13. **Mac vs Windows arc:** macOS uses the no-warp directional-clamp path by design.
14. **Pictures must be palette-only.** Averaging two palette RGBs does not give a mid-luminance color; add a new color and measure it instead.
15. **Don't mix daemon and non-daemon BIOPAC.**

---

## 13. Smoke test (Mac, no hardware)

```matlab
clear functions; rehash toolboxcache
subjectID = 'sub001';      % needs calibration_data/sub001_sonicom_calibration_result.mat
for sessionNum = [0 1 2]   % training (+ explainer), then the two sessions
    paths = auditory_paths(1, subjectID, sessionNum);
    prefs = auditoryTaskprefs(paths);
    prefs.useHandgrip = false; prefs.useEyeLink = false; prefs.useParallelPort = false;
    prefs.task.debug = true;   prefs.task.fullScreen = false;
    data = run_auditoryTask(paths, prefs);
    if sessionNum == 0, simulation_auditoryTask(prefs, paths); end
end
```

Lab handgrip: `SetupBiopac(1,20); StartAcquisitionNoDaemon();` then run with `whichComp=2`, `prefs.useHandgrip=true`. The reminder and the identity-CLUT step have been tested with stubbed Psychtoolbox calls only; do one full pass on the rig before the first participant.

---

## 14. Invariants

1. Internal auditory angles are `90..270`; display is internal − 180.
2. One auditory model per session; subblocks are effort conditions (LOW/HIGH). The training run has practice blocks only.
3. Trigger meanings are fixed across order randomization.
4. Effort-trace time is task-relative; triggers/trial timestamps are absolute GetSecs.
5. Non-daemon `getMostRecentSample` branch.
6. Every color that differs between conditions is at the 29.94 cd/m² target; things that are not (text, white fixation, dark backgrounds) are identical across conditions.
