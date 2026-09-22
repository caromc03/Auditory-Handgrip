# Task prefs reference (2026-09-21)

Reference for fields set in `auditoryTaskprefs.m` (merged auditory + effort task,
animated bee/picnic variant). Subject identity and all file-system paths live in
`paths.subject.*` returned by `auditory_paths`. Call paths first:

```matlab
paths = auditory_paths(whichComp, subjectID, sessionNum);   % sessionNum: 0 = training run, 1 / 2 = main sessions
prefs = auditoryTaskprefs(paths);
```

`selectedHRTF` is auto-loaded from the HRTF calibration result; block order and effort
order are counterbalanced by subject number (8 orders) and session number.

## Subject identity (read from paths)
- `prefs.subjectID` — subject identifier.
- `prefs.sessionNum` — **0 = training run** (calibration + intro + practice blocks), 1 or 2 = main session.
- `prefs.isTraining` — `sessionNum == 0`.
- `prefs.selectedHRTF` — calibrated HRTF folder name.
- `prefs.subjectHRTF` — alias of `selectedHRTF`.

## In-task reminder
- `prefs.simulationBlock` — `1`: in sessions 1 and 2, right before the main block, re-explain only that block's environment (short text + short animation, `simulation_blockReminder`). `0`: off. The training run has no main block, so no reminder. The full explainer (`simulation_auditoryTask`) is separate and runs from `master_script` after the training run.

## Task
- `prefs.task.baseline` — run baseline fixation before task.
- `prefs.task.baselineTime` — baseline duration, sec.
- `prefs.task.fixationSize` — fixation cross size.
- `prefs.task.fixationDur` — legacy pre-effort fixation duration (fallback for `preTrialFixationSec`).
- `prefs.task.preTrialFixationSec` — fixation before each trial's effort cue (pupil baseline).
- `prefs.task.postSoundFixationSec` — fixation after sound, before localization arc.
- `prefs.task.preCueBaselineBgColor` — background of the PRE-CUE fixation (effort pupil baseline). `[15 15 15]`.
- `prefs.task.baselineBgColor` — background of the POST-SOUND fixation (localization/prediction pupil baseline). `[10 10 10]`.
- `prefs.task.debug` — debug mode toggle.
- `prefs.task.fullScreen` — open full screen if true.
- `prefs.task.debugRect` — window size in non-fullscreen mode.
- `prefs.task.skipSyncTests` — skip PTB sync tests.
- `prefs.task.useIdentityClut` — **keep `true`.** `mergedTask_openWindow` loads the identity gamma table right after opening the window; every color below was photometer-matched in that state.
- `prefs.task.doPredict` — allow prediction questions.
- `prefs.task.hazardRate` — changepoint/oddball hazard (labelled/target rate).
- `prefs.task.sigma` — generative noise / drift SD, degrees (CP: obs noise; OB: walk SD). Also the explainer's bell spread.
- `prefs.task.frontSoundDeg` — internal valid sound angles, `90:1:270` (1° grid).
- `prefs.task.abortKeyName` — abort key (TAB).
- `prefs.task.advanceKeyName` — instruction-advance key (SPACE).
- `prefs.task.minEventAngleDist` — min |angle diff| at an event (deg).
- `prefs.task.eventCountTolerance` — ± band around hazardRate for sequence quality check.
- `prefs.task.minSoundsBetweenEvents` — floor: non-event sounds after each event.
- `prefs.task.maxSoundsBetweenEvents` — cap: force an event after this event-free run.
- `prefs.task.feedbackEventGuard` — feedback suppressed on the event trial and this many after.

## Animated theme (bee & picnic)
- `prefs.animated` — enable themed sprites/instructions.
- `prefs.anim.swatterSize` — on-screen swatter size, px (120).
- `prefs.anim.swatterRotOffset` — deg added to swatter outward rotation.
- `prefs.anim.swatterOffset` — px beyond the arc radius to lift the swatter (cosmetic; the recorded angle is unchanged).
- `prefs.anim.beeSize` — on-screen bee size, px (100).
- `prefs.anim.beeOffset` — px beyond arc radius to hover the bee at the true angle.
- `prefs.anim.basketScale` — picnic-basket size as fraction of the shared head size (1.00; the head size is 190–300 px depending on the screen, so the basket is larger than the 120 px swatter by design; ~0.65 makes them similar).
- `prefs.anim.alphaKeyThresh` — brightness (0–255) below which themed-sprite pixels become transparent (40). The black gaps inside the redrawn sprites and the `[12 12 12]` background of `low.png`/`high.png` fall under it.

## Training (training run only)
- `prefs.training.enable` — `= prefs.isTraining` (true only when `sessionNum == 0`).
- `prefs.training.subblockType` — sequence type used in training (`RANDOM`).
- `prefs.training.nSoundTrials` — trials per practice subblock (2 subblocks total).
- `prefs.training.effortMixPct` — fraction of dominant-effort trials per practice subblock.
- `prefs.training.doFeedback` — show feedback in training.
- `prefs.training.doPrediction` — ask predictions in training.
- `prefs.training.nFeedbackTrialsPerSubblock` — feedback trials per practice subblock.

Practice effort order follows the **session-1 main effort order**: for the training run `auditory_paths` returns the session-1 order in `prefs.main.effortSubblockOrder`.

## Main schedule
- `prefs.main.nSoundTrialsPerSubblock` — trials per effort subblock.
- `prefs.main.nFeedbackTrialsPerSubblock` — random feedback trials per main subblock.
- `prefs.main.effortMixPct` — fraction of dominant-effort trials.
- `prefs.main.maxConsecutiveSameEffort` — max consecutive same-effort trials.
- `prefs.main.includedMainBlockTypes` — `{CHANGEPOINT, ODDBALL}`.
- `prefs.main.mainBlockOrder` — both-session block order (from `auditory_paths`); also the order the explainer presents the environments.
- `prefs.main.includedEffortSubblockTypes` — `{LOW_EFFORT, HIGH_EFFORT}`.
- `prefs.main.effortSubblockOrder` — current run's effort order (from `auditory_paths`).

Each main session runs ONE main block (its model) with TWO effort subblocks. The training run runs no main block.

## Canonical labels (fixed for trigger codes)
- `prefs.canonicalEffortTypes` — `{LOW_EFFORT, HIGH_EFFORT}`.
- `prefs.canonicalSubblockTypes` — `{RANDOM, CHANGEPOINT, ODDBALL}`.
- `prefs.canonicalMainBlockTypes` — same as canonical subblock types.

## Hardware / testing
- `prefs.useHandgrip` — use real BIOPAC handgrip.
- `prefs.skipCalibrationWhenNoHandgrip` — skip calibration in simulated runs.
- `prefs.simulateEffortWhenNoHandgrip` — simulate threshold crossing.
- `prefs.simulatedEffortDelaySec` — fake squeeze delay.
- `prefs.useEyeLink` / `prefs.doEyelinkCal` / `prefs.sendEyelinkMsgs` — EyeLink toggles.
- `prefs.eyelinkDummyMode` / `prefs.eyelinkEnableCallbacks` / `prefs.eyelinkCalType` — EyeLink config.
- `prefs.edfBase` — compact tracker EDF basename (≤8 chars): `S001T` for the training run, `S001S1` / `S001S2` for the sessions.
- `prefs.edfFullName` — full EDF name: `sub001_eye_training.edf`, `sub001_eye_session1.edf`, `sub001_eye_session2.edf`.
- `prefs.eyelinkReceiveFile` — transfer EDF off tracker on cleanup.
- `prefs.useParallelPort` — use EEG trigger port.
- `prefs.triggerPulseMs` — trigger pulse duration.
- `prefs.LPTaddr` — parallel port address.

## BIOPAC / effort
- `prefs.biopacLib` — BIOPAC library name (`mpdev`).
- `prefs.biopacInputChannel` — analog input channel.
- `prefs.biopacNumAnalogChannels` — number of BIOPAC channels.
- `prefs.biopacRecommendedSetupMs` — `SetupBiopac` acquisition period (20 ms = 50 Hz).
- `prefs.biopacSampleMs` — legacy reference; effort loops free-run on `getMostRecentSample`.
- `prefs.biopacStartInsideTask` — start acquisition inside task.
- `prefs.biopacStopOnCleanup` — stop BIOPAC on cleanup.
- `prefs.freezeWarnRepeats` — repeated-identical-value warning threshold.
- `prefs.biopacFixedCadence` — legacy fixed-cadence flag.
- `prefs.abortPollIntervalSec` — abort poll interval.
- `prefs.effortDrawHz` — bar refresh rate.
- `prefs.effortLoopYieldSec` — loop yield duration.
- `prefs.effortMaxExpectedHz` — expected max raw sample rate (buffer sizing).
- `prefs.effortControlHz` — online control/bar update rate.
- `prefs.effortControlWindowSec` — moving-average window for control signal.
- `prefs.effortDipGraceMs` — brief sub-threshold dips don't reset the hold.
- `prefs.effortControlMethod` — `MEAN` or `LATEST`.
- `prefs.squeezeWindowMax` — max squeeze attempt duration.
- `prefs.holdMs` — threshold hold duration (**500 ms**).
- `prefs.releaseScreenSec` — duration of the "Let go — Good job!" screen.
- `prefs.thresholdNotReachedSec` — failure-message duration.
- `prefs.thresholdNotReachedText` — failure-message text.
- `prefs.minITIsec` — minimum sound-to-sound interval.
- `prefs.minThresholdVolts` — minimum valid threshold.
- `prefs.effortCueDisplaySec` — effort-cue pre-squeeze duration.
- `prefs.baselineCalibSec` — baseline/rest calibration duration.
- `prefs.mvcCalibSqueezeSec` — MVC squeeze duration.
- `prefs.mvcCalibrationRepeats` — number of MVC repeats.
- `prefs.lowThresholdPctOfMVC` — low threshold as MVC fraction (0.05).
- `prefs.highThresholdPctOfMVC` — high threshold as MVC fraction (0.40).
- `prefs.minimalDisplay` — simplified-display flag.
- `prefs.barMaxScale` — fallback bar maximum (keep in sync with `taskBarMaxFixed`; used directly by `mergedTask_runCalibration`).
- `prefs.barHeadroomFrac` — headroom above threshold (used when mode = `THRESHOLD_HEADROOM`).
- `prefs.taskBarMaxMode` — `CALIBRATION_MAX`, `FIXED`, or `THRESHOLD_HEADROOM`.
- `prefs.taskBarMaxFixed` — fixed task bar max.
- `prefs.taskBarMaxMultiplier` — MVC scaling multiplier.
- `prefs.taskBarMaxMinimum` — minimum allowed task bar max (can override `taskBarMaxFixed`).
- `prefs.calibrationBarMaxMode` — `RUNNING_PEAK` or `FIXED`.
- `prefs.calibrationBarMaxFixed` — fixed calibration bar max.
- `prefs.calibrationBarHeadroomFrac` — calibration bar headroom.
- `prefs.calibrationBarMinimum` — minimum calibration bar max.

The calibration runs in the training run only; sessions 1 and 2 load `data.calibration` from `<id>_grip_training.mat`.

## Audio
- `prefs.audio.sampleRate` — preferred playback rate (falls back to device default / `[]`).
- `prefs.audio.channels` — playback channels.
- `prefs.audio.repetitions` — PsychPortAudio repetitions.
- `prefs.audio.latencyClass` — PTB latency mode (0 = conservative).
- `prefs.audio.waitForStart` — block until audio starts.
- `prefs.audio.device` — preferred audio device.
- `prefs.audio.volumeScale` — output gain.
- `prefs.audio.allowNearestAngleFallback` — allow nearest-angle WAV fallback.
- `prefs.audio.allowChannelFallback` — allow channel-count fallback.
- `prefs.audio.debugListDevices` — print audio devices.

## Instructions / banners
- `prefs.instructions.textSize` / `prefs.instructions.textFont` — intro/status text.
- `prefs.instructions.box.textSize` — banner text size.
- `prefs.instructions.pageMinReadSec` — minimum instruction-page read time.
- `prefs.instructions.trainingBannerSec` / `effortBannerSec` / `subblockBannerSec` — banner durations.
- `prefs.instructions.subtleStatusColor` / `subtleStatusSize` / `subtleStatusX` / `subtleStatusBottomMargin` — bottom status text.

## Response-arc layout
- `prefs.responseArc.sideMargin` / `topMargin` / `bottomMargin` — screen margins.
- `prefs.responseArc.scale` — requested arc size multiplier.
- `prefs.responseArc.minRadius` — minimum arc radius.
- `prefs.responseArc.instructionY` — instruction text Y.
- `prefs.responseArc.labelTextSize` / `labelPadTop` / `labelPadSide` — arc labels (drawn under the swatter/bee since 2026-09).
- `prefs.responseArc.headScale` / `minHeadSize` / `maxHeadSize` — head/basket image sizing.

## Effort-cue display
- `prefs.effortCue.titleTextSize` / `releaseTextSize` / `instructionTextSize` / `statusTextSize` — text sizes.
- `prefs.effortCue.statusColor` — bottom-left trial status color.
- `prefs.effortCue.imageTextSize` / `imageScale` / `imageVertOffset` / `textTopMargin` — cue image layout.
- `prefs.effortCue.lowBgColor` / `lowLabelColor` — LOW cue colors: `[12 12 12]` / `[109 130 154]`.
- `prefs.effortCue.highBgColor` / `highLabelColor` — HIGH cue colors: `[12 12 12]` / `[109 130 154]` (must match LOW).

## Localization / feedback / prediction screens
- `prefs.localization.radius` / `arc_color` / `dotSize` / `textSize` / `textFont`.
- `prefs.responseMarkerColor` — response-dot color (prediction phase in animated theme; localization+prediction in classic). `[128 128 128]`.
- `prefs.fdbk.radius` / `arc_color` / `correctArc` / `incorrectArc` / `dotSize` / `cThresh` / `duration` / `errorMargin` / `arcThickness` / `corrThickness` / `textSize` / `textFont`.
- `prefs.prediction.radius` / `arc_color` / `arcThickness` / `textSize` / `textFont`.

## Explainer and reminder (`prefs.sim.*`)
Defaults and wording live in `simulation_functions/sim_defaults.m`; anything set here overrides them. Angles are DISPLAY degrees (−90 left, 0 front, +90 right).
- `prefs.sim.sigma` — bell-spread SD (`= prefs.task.sigma`).
- `prefs.sim.cpMu1` / `cpMu2` — Changepoint: hive before / after the jump (−40 / 35).
- `prefs.sim.cpBeeOff1` / `cpBeeOff2` — bee offsets around each hive position (6 each; the count shown = list length unless `nBeesCP` is set).
- `prefs.sim.obStart` / `obSteps` / `obOddball` / `obReversionSteps` — Oddball: hive start, drift steps, the stray bee, steps after it.
- `prefs.sim.fadeFrames` / `holdSec` / `stepPauseSec` / `phasePauseSec` — timing of the full explainer.
- `prefs.sim.beeMode` — `'crossfade'` (one bee visible at a time) or `'accumulate'`.
- Not set in prefs but available: `playSound` (true), `nBeesCP`, `nStepsOB`, `nReversionOB`, `curveFrames`, `arrowFrames`, geometry (`beeOffset`, `hiveOffset`, `arrowOffset`, `curveBase`, `curveAmp`, sizes), colors (`arcColor` = localization arc, `curveColor` = mustard `[143 129 29]`, `arrowColor` = gray `[128 128 128]`), text sizes, and every text string under `prefs.sim.txt.*` (`s1title/s1body`, `s2title/s2body`, `cpDesc/cpSub/cpBody`, `obDesc/obSub/obBody`, `s7title/s7body`, narration `cpN1..cpN5`, `obN1/obN3/obN4`).

Reminder (`prefs.sim.reminder.*`, applied on top for `simulation_blockReminder` only):
- `nBeesCP` (3), `nStepsOB` (3), `nReversionOB` (2) — how much of each animation is shown (uses the first N entries of the lists above).
- `fadeFrames` (20), `curveFrames` (1 = bell curve appears at once), `arrowFrames` (25), `holdSec` (0.6), `stepPauseSec` (0.5), `phasePauseSec` (2.0), `playSound` (true).
- `prefs.sim.reminder.txt.remTitle` (`'Reminder: %s'`), `.cpRemBody`, `.obRemBody` — reminder wording.

## Image paths
- `prefs.images.head` — head image (basket in animated theme) for arc screens.
- `prefs.images.rest` — rest image.
- `prefs.images.squeezeLow` / `squeezeHigh` — squeeze cue images (effort-cue fallbacks).
- `prefs.images.effortCueLow` / `effortCueHigh` — dedicated effort-cue images (`low.png`, `high.png`).
- `prefs.images.picnic` / `bee` / `swatter` / `hive` — animated-theme sprites; `hive` is used by the explainer and the reminder, and on the training intro's first page the bee is shown instead.

## Colors: measured values (426C, 2026-09-17, identity CLUT)

Monitor: black 1.28 cd/m²; gun maxima above black R 23.81, G 84.79, B 8.01; white 120.7 cd/m² (guns add up to within 2.3 %); per-gun curves ≈ gamma 2.0. **Target for every condition-relevant color: 29.94 cd/m²** (the localization arc), tolerance ±3 %. Readings are in `colorCheck_426C_<date>.csv`; the monitor characterization is `monitorRamps_426C_<date>.mat` (needed by `colorLumCheck.m`).

### Pref colors that carry condition information (all at target)
| Field | RGB | Measured (cd/m²) | Note |
|---|---|---|---|
| `localization.arc_color`, `fdbk.arc_color` | `[111 132 134]` | 29.94 | defines the target |
| `responseMarkerColor` | `[128 128 128]` | 30.12 | |
| `fdbk.correctArc` | `[48 145 96]` | 29.55 | |
| `fdbk.incorrectArc` | `[183 108 94]` | 29.25 | |
| `prediction.arc_color` | `[97 136 132]` | 30.40 | |
| `effortCue.low/highLabelColor` | `[109 130 154]` | within ±3 % | was `[82 99 118]` = 18.2 |
| `barFillColor` | `[50 137 180]` | within ±3 % | was `[55 145 190]` = 33.5 |
| `thrLineColor` | `[177 117 41]` | within ±3 % | was `[190 125 45]` = 34.3 |
| `barBackColor` | `[128 128 128]` | 30.12 | was `[136 136 136]`, never measured |

### Other pref colors (identical across conditions; not matched)
| Field | RGB | Luminance |
|---|---|---|
| `bgColor` | `[0 0 0]` | 1.28 (black level) |
| `task.baselineBgColor` | `[10 10 10]` | not measured; ≈ 1.5 from the ramps |
| `effortCue.low/highBgColor` | `[12 12 12]` | not measured; ≈ 1.6 |
| `task.preCueBaselineBgColor` | `[15 15 15]` | not measured; ≈ 1.7 |
| `barFrameColor` | `[100 100 100]` | not measured; ≈ 19 |
| `instructions.subtleStatusColor` | `[130 130 130]` | not measured; ≈ 31 |
| `effortCue.statusColor` | `[150 150 150]` | not measured; ≈ 41 |
| `txtColor` (text, fixation cross) | `[210 210 210]` | not measured; ≈ 80 |

### Hard-coded colors in task code
- Effort/calibration bar end labels: `[150 150 150]`.
- `mergedTask_drawMarker` default fallback: `[255 255 255]` (only when no color is passed).
- HRTF sweep: arc `[110 110 110]`, dim labels `[130 130 130]`, dot `window.white` (demo, not a measurement window).
- `mergedTask_drawFixation` uses `prefs.txtColor`; `window.white` = `[255 255 255]` = 120.7 cd/m².

### Palette (all measured at 29.94 cd/m² ± 3 % unless noted) — for pictures, schematics and any new element
gray `128 128 128` · teal-gray `111 132 134` · slate blue `109 130 154` · teal `97 136 132` · green `48 145 96` · salmon red `183 108 94` · blue `50 137 180` · ochre `177 117 41` · mustard `143 129 29` · orange `193 109 34` · red `234 80 70` · pink `193 101 135` · purple `184 97 193` · violet (first guess `136 107 248` failed; use the corrected value from the last `colorCheck` CSV) · sky blue `94 128 196` · aqua `33 141 150` · lime `101 140 31` · olive `124 133 80` · tan `155 122 94` · beige `139 126 105` · basket brown `180 113 82`.
Picture-only, dimmer on purpose: blanket red `205 62 50` (≈ 22 cd/m², estimated). Real white and cream cannot exist in the set; use beige/gray, and black for dark parts.

### Sprites
`bee.png`, `picnic.png`, `swatter.png`, `low.png`, `high.png` contain only palette colors plus the background (`[0 0 0]`, or `[12 12 12]` for the cue pictures). Coloured share of the image: bee ≈ 12 %, basket ≈ 26 %, swatter ≈ 8 %, low 4.1 %, high 4.6 %. `hive.png`, `head.png`, `squeezeHigh.png` are still the original approximations (hive body ≈ `232 185 90`, ≈ 74 cd/m² estimated). Run new pictures through `recolorToPalette.m`.

## Luminance / pupil control

The window runs with the **identity gamma table** (`prefs.task.useIdentityClut`), and the numbers above are photometer readings, not curve estimates. What is controlled:

- **Between conditions.** LOW and HIGH cues share the background `[12 12 12]` and the label color; `low.png`/`high.png` have the same line color and nearly the same coloured area (4.1 % vs 4.6 %). Correct and incorrect feedback arcs are isoluminant (valence by hue only). The FIXED-mode effort bar is constant-luminance (`barBackColor` = `barFillColor` = target), so fill level and threshold position read as hue/position, not brightness. The block model changes only the sound sequence.
- **Baselines.** The effort response is baseline-corrected to the pre-cue fixation (`[15 15 15]`); localization and prediction to the post-sound fixation (`[10 10 10]`). These two grays were chosen to match the mean luminance of the following screens.

Caveats:
- The two fixation grays were **set by estimate, not measured as whole screens**, and the arc/feedback screens changed when the sprites were redrawn. A whole-screen photometer check (fixation vs cue/squeeze screen; fixation vs arc screen) is still open (see `ISSUES_register.md`).
- 8-bit color is coarse near black, so the dark grays can only be set to the nearest code value.
- The color matching is specific to the 426C monitor, its current brightness settings, the room lighting and the identity CLUT. Re-run `colorLumCheck.m` in `'colors'` mode (20 screens, ~15 min) before data collection and after any change; if a color drifts outside ±3 %, paste the corrected table it prints into `colorLumCheck.m`, confirm, then copy the values into `auditoryTaskprefs.m` and `recolorToPalette.m`.
