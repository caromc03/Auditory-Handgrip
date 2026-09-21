# Task prefs reference

Reference for fields set in `auditoryTaskprefs.m` (merged auditory + effort task,
animated bee/picnic variant). Subject identity and all file-system paths live in
`paths.subject.*` returned by `auditory_paths`. Call paths first:

```matlab
paths = auditory_paths(whichComp, subjectID, sessionNum);
prefs = auditoryTaskprefs(paths);
```

`selectedHRTF` is auto-loaded from the HRTF calibration result; block order and effort
order are counterbalanced by subject number (8 orders) and session number.

## Subject identity (read from paths)
- `prefs.subjectID` — subject identifier.
- `prefs.sessionNum` — 1 or 2.
- `prefs.selectedHRTF` — calibrated HRTF folder name.
- `prefs.subjectHRTF` — alias of `selectedHRTF`.

## Task
- `prefs.task.baseline` — run baseline fixation before task.
- `prefs.task.baselineTime` — baseline duration, sec.
- `prefs.task.fixationSize` — fixation cross size.
- `prefs.task.fixationDur` — legacy pre-effort fixation duration (fallback for `preTrialFixationSec`).
- `prefs.task.preTrialFixationSec` — fixation before each trial's effort cue (pupil baseline).
- `prefs.task.postSoundFixationSec` — fixation after sound, before localization arc.
- `prefs.task.preCueBaselineBgColor` — background of the PRE-CUE fixation (effort pupil baseline); matched to the squeeze/cue luminance. `[15 15 15]`.
- `prefs.task.baselineBgColor` — background of the POST-SOUND fixation (localization/prediction pupil baseline); matched to the arc-response screens. `[8 8 8]`.
- `prefs.task.debug` — debug mode toggle.
- `prefs.task.fullScreen` — open full screen if true.
- `prefs.task.debugRect` — window size in non-fullscreen mode.
- `prefs.task.skipSyncTests` — skip PTB sync tests.
- `prefs.task.doPredict` — allow prediction questions.
- `prefs.task.hazardRate` — changepoint/oddball hazard (labelled/target rate).
- `prefs.task.sigma` — generative noise / drift SD, degrees (CP: obs noise; OB: walk SD).
- `prefs.task.frontSoundDeg` — internal valid sound angles, `90:1:270` (1° grid).
- `prefs.task.abortKeyName` — abort key.
- `prefs.task.advanceKeyName` — instruction-advance key.
- `prefs.task.minEventAngleDist` — min |angle diff| at an event (deg).
- `prefs.task.eventCountTolerance` — ± band around hazardRate for sequence quality check.
- `prefs.task.minSoundsBetweenEvents` — floor: non-event sounds after each event.
- `prefs.task.maxSoundsBetweenEvents` — cap: force an event after this event-free run.
- `prefs.task.feedbackEventGuard` — feedback suppressed on the event trial and this many after.

## Animated theme (bee & picnic)
- `prefs.animated` — enable themed sprites/instructions.
- `prefs.anim.swatterSize` — on-screen swatter size, px.
- `prefs.anim.swatterRotOffset` — deg added to swatter outward rotation.
- `prefs.anim.beeSize` — on-screen bee size, px.
- `prefs.anim.beeOffset` — px beyond arc radius to hover the bee at the true angle.
- `prefs.anim.basketScale` — picnic-basket size as fraction of shared head size.
- `prefs.anim.alphaKeyThresh` — brightness (0–255) below which themed-sprite pixels become transparent.

## Training (session 1 only)
- `prefs.training.enable` — true when `sessionNum == 1`.
- `prefs.training.subblockType` — sequence type used in training (`RANDOM`).
- `prefs.training.nSoundTrials` — trials per training subblock (2 subblocks total).
- `prefs.training.effortMixPct` — fraction of dominant-effort trials per training subblock.
- `prefs.training.doFeedback` — show feedback in training.
- `prefs.training.doPrediction` — ask predictions in training.
- `prefs.training.nFeedbackTrialsPerSubblock` — feedback trials per training subblock.

Training effort order follows the **session-1 main effort order** (`prefs.main.effortSubblockOrder`).

## Main schedule
- `prefs.main.nSoundTrialsPerSubblock` — trials per effort subblock.
- `prefs.main.nFeedbackTrialsPerSubblock` — random feedback trials per main subblock.
- `prefs.main.effortMixPct` — fraction of dominant-effort trials.
- `prefs.main.maxConsecutiveSameEffort` — max consecutive same-effort trials.
- `prefs.main.includedMainBlockTypes` — `{CHANGEPOINT, ODDBALL}`.
- `prefs.main.mainBlockOrder` — both-session block order (from `auditory_paths`).
- `prefs.main.includedEffortSubblockTypes` — `{LOW_EFFORT, HIGH_EFFORT}` (NO_EFFORT removed).
- `prefs.main.effortSubblockOrder` — current session's effort order (from `auditory_paths`).

Each session runs ONE main block (its model) with TWO effort subblocks.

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
- `prefs.edfBase` — compact tracker EDF basename (≤8 chars, e.g. `S001S1`).
- `prefs.edfFullName` — full descriptive EDF name (e.g. `sub001_eye_session1.edf`).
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
- `prefs.responseArc.labelTextSize` / `labelPadTop` / `labelPadSide` — arc labels.
- `prefs.responseArc.headScale` / `minHeadSize` / `maxHeadSize` — head/basket image sizing.

## Effort-cue display
- `prefs.effortCue.titleTextSize` / `releaseTextSize` / `instructionTextSize` / `statusTextSize` — text sizes.
- `prefs.effortCue.statusColor` — bottom-left trial status color.
- `prefs.effortCue.imageTextSize` / `imageScale` / `imageVertOffset` / `textTopMargin` — cue image layout.
- `prefs.effortCue.lowBgColor` / `lowLabelColor` — LOW cue colors. `lowBgColor = [12 12 12]` (raised from black to lift the cue to the squeeze/fixation luminance for pupil baselining).
- `prefs.effortCue.highBgColor` / `highLabelColor` — HIGH cue colors. `highBgColor = [12 12 12]` (must match LOW).

## Localization / feedback / prediction screens
- `prefs.localization.radius` / `arc_color` / `dotSize` / `textSize` / `textFont`.
- `prefs.responseMarkerColor` — response-dot color (prediction phase in animated theme; localization+prediction in classic). `[128 128 128]`, isoluminant with the base arc (~21.6% on the sRGB curve).
- `prefs.fdbk.radius` / `arc_color` / `correctArc` / `incorrectArc` / `dotSize` / `cThresh` / `duration` / `errorMargin` / `arcThickness` / `corrThickness` / `textSize` / `textFont`.
- `prefs.prediction.radius` / `arc_color` / `arcThickness` / `textSize` / `textFont`.

## Visual colors (current values)
- `prefs.bgColor` = `[0 0 0]`
- `prefs.txtColor` = `[210 210 210]`
- `prefs.barBackColor` = `[136 136 136]`
- `prefs.barFrameColor` = `[100 100 100]`
- `prefs.barFillColor` = `[55 145 190]`
- `prefs.thrLineColor` = `[190 125 45]`

## Image paths
- `prefs.images.head` — head image (basket in animated theme) for arc screens.
- `prefs.images.rest` — rest image.
- `prefs.images.squeezeLow` / `squeezeHigh` — squeeze cue images (used as effort-cue fallbacks).
- `prefs.images.effortCueLow` / `effortCueHigh` — dedicated effort-cue images.
- `prefs.images.picnic` / `bee` / `swatter` / `hive` — animated-theme sprites.

## RGB color summary (for isoluminance checks)

Luminances are **physical luminance on the native/sRGB gamma curve** (% of full white) — what this non-linearized monitor actually emits. (Linear-in-code values would be ~2x these; they do not apply here.)

### Pref-defined colors
- Screen background `prefs.bgColor` = `[0 0 0]` — 0%
- Main text `prefs.txtColor` = `[210 210 210]` — ~64%
- Effort bar fill `prefs.barFillColor` = `[55 145 190]` — ~24.8%
- Effort bar background `prefs.barBackColor` = `[136 136 136]` — ~24.8% (**matched to fill** → constant-luminance bar)
- Effort bar outline `prefs.barFrameColor` = `[100 100 100]` — ~12.7%
- Threshold line `prefs.thrLineColor` = `[190 125 45]` — ~25.8%
- Bottom status (arc screens) `prefs.instructions.subtleStatusColor` = `[130 130 130]` — ~22.3%
- Bottom status (effort screen) `prefs.effortCue.statusColor` = `[150 150 150]` — ~30.5%
- Effort-cue label (LOW/HIGH) `prefs.effortCue.lowLabelColor`/`highLabelColor` = `[82 99 118]` — ~12%
- Localization arc `prefs.localization.arc_color` = `[111 132 134]` — ~21.6% (base)
- Feedback base arc `prefs.fdbk.arc_color` = `[111 132 134]` — ~21.6%
- Feedback correct arc `prefs.fdbk.correctArc` = `[48 145 96]` — ~21.7% (**matched to base arc**)
- Feedback incorrect arc `prefs.fdbk.incorrectArc` = `[183 108 94]` — ~21.6% (**matched to base arc**)
- Prediction arc `prefs.prediction.arc_color` = `[97 136 132]` — ~21.8%
- Response marker dot `prefs.responseMarkerColor` = `[128 128 128]` — ~21.6% (**matched to base arc**)
- Effort-cue background `prefs.effortCue.low/highBgColor` = `[12 12 12]` — ~0.49% (gray field; lifts the cue to the squeeze level)
- Pre-cue fixation bg `prefs.task.preCueBaselineBgColor` = `[15 15 15]` — ~0.49% (effort baseline)
- Post-sound fixation bg `prefs.task.baselineBgColor` = `[8 8 8]` — ~0.25% (localization/prediction baseline)

### Hard-coded colors in task code
- Effort/calibration bar end labels: `[150 150 150]`
- `mergedTask_drawMarker` default fallback: `[255 255 255]` (only when no color is passed)
- Response dot now uses `prefs.responseMarkerColor` (not `window.white`) in `mergedTask_collectArcResponse` and `mergedTask_showFeedback`
- HRTF sweep dot: `window.white` (pre-task demo, not a measurement window)

### Notes
- `window.white` / `window.black` come from Psychtoolbox display indices; typically `[255 255 255]` / `[0 0 0]` in 8-bit RGB.
- Themed PNGs (bee, swatter, basket, hive) are color-keyed to transparent at load using `prefs.anim.alphaKeyThresh`.
- Image files may contain colors not listed here.

## Luminance / pupil control

This task runs on a **non-linearized display** (native ~2.2/sRGB gamma): `mergedTask_openWindow`
opens the window with default gamma and loads no correction LUT, and `loadLinearGammaTable` is
only a cleanup-time reset (it loads an identity ramp then closes). So physical luminance follows
the **sRGB curve**, and all luminances quoted here are physical % of full white on that curve.

### Per-window screen luminance (approx, at 1920×1080)
- Pre-cue fixation (effort baseline): bg `[15 15 15]` → ~0.49%
- Effort cue (LOW/HIGH): gray bg `[12 12 12]` + line art → ~0.49%
- Effort squeeze: constant-luminance bar + text on black → ~0.49%
- Sound playback: black → ~0%
- Post-sound fixation (localization/prediction baseline): bg `[8 8 8]` → ~0.25%
- Localization / prediction: arc + basket + marker → ~0.25%
- Feedback: arc + correctness arc + basket + bee → slightly above the arc screens

### Baseline → window matching
- **Effort** response is baseline-corrected to the **pre-cue fixation**, matched to the effort
  phase. The cue and squeeze were equalized (gray cue background) so this single baseline covers
  both the anticipatory cue window and the squeeze.
- **Localization and prediction** are baseline-corrected to the **post-sound fixation**, matched
  to the arc-response screens.
- The two fixations sit at different grays because the effort phase (~0.49%) and the arc phase
  (~0.25%) are genuinely different brightness; each baseline matches its own phase, so baseline
  correction is not contaminated by a light reflex at stimulus onset.

### Condition controls (so luminance never covaries with condition)
- LOW vs HIGH effort cues are luminance-matched to each other.
- The FIXED-mode effort bar is constant-luminance (`barBackColor` matched to `barFillColor`), so
  fill level and the LOW/HIGH threshold-line position read as hue/position, not brightness.
- Feedback correct vs incorrect arcs are isoluminant (valence carried by hue only).
- All other visuals are identical across conditions (conditions differ in the sound sequence).

### Caveats
- These are **sRGB-curve estimates**; "native ≈ sRGB/2.2" is itself an assumption, and the
  squeeze/cue figures rely on an estimate of text luminance.
- 8-bit color is coarse near black (steps ~0.4%), so the dark grays can only be set to the nearest
  code value.
- **Verify everything with a photometer** on the actual rig: the three effort-phase windows should
  read equal (~0.49%) and the post-sound fixation should equal the arc screen (~0.25%); nudge the
  gray code values by ±a few as needed.
