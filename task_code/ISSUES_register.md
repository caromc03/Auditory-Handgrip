# Merged auditory + effort task — issue register (2026-09-21)

Status legend: **[OPEN]** to do · **[DONE]** fixed and present in the current code · **[VERIFY]** implemented, not yet run on the rig · **[DECISION]** needs Luis's call · **[NOT REVIEWED]** file not seen in the September 2026 pass, status unknown

> September 2026 pass covered: `run_auditoryTask`, `auditoryTaskprefs`, `auditory_paths`, `master_script`, `mergedTask_buildSchedule`, `mergedTask_showIntro`, `mergedTask_openWindow`, `mergedTask_initDevices`, `mergedTask_playAngleSound`, `mergedTask_collectArcResponse`, `mergedTask_showFeedback`, `simulation_auditoryTask` + `simulation_functions/`. Changes made: training/session split, in-task reminder, photometer-matched colors + identity CLUT, sprite redraws, label draw order (manual change, kept as on disk: bee drawn last in showFeedback; swatter before labels in collectArcResponse).

---

## P0 — correctness / will affect data or analysis

### 0. Merged file mixed the two sessions' subblocks  **[DONE 2026-09-21]**
The task numbers `globalSubblockIndex` per run (1, 2 in each session), and the old `merge_sessions` kept those numbers, so every analysis that grouped by subblock (both bias scripts) pooled session-1 and session-2 trials into the same "block" and paired predictions across sessions. `merge_sessions` v2 offsets session 2 (indices 1..4 across the merged file) and keeps the per-run value in `runSubblockIndex`; `effort_pair_trials` also requires consecutive `plannedSoundTrialIndex`, so an excluded trial no longer produces a false pair. Re-merge any existing subject before re-running the bias analyses.

### 1. Trigger codes renumbered when NO_EFFORT was removed  **[OPEN, analysis-side]**
Code table in `README_merged_task.md` §6. Main-task thresholds are **62, 63, 65, 66** (LOW+CP, LOW+OB, HIGH+CP, HIGH+OB); training threshold LOW+RANDOM = 61. Any analysis script with the old codes (64/65/66/68/69) must be updated. The task side is done.

### 2. Arc response clamp snaps lower-left to the right end  **[DONE]**
Directional clamp is in the current `mergedTask_collectArcResponse.m`.

### 3. EyeLink EDF saved to `pwd/edf_out`  **[DONE]**
EDF goes to `paths.eyelinkDataDir`, renamed to `prefs.edfFullName` (`<id>_eye_training.edf`, `<id>_eye_session<N>.edf`).

### 15. Training / session split not yet run on the rig  **[VERIFY]**  (new 2026-09)
`sessionNum = 0` (training + explainer), then 1, then 2. Run end to end in Octave with stubbed Psychtoolbox/hardware on 2026-09-21 (runner, prefs, paths, schedule, intro, window, arc response, feedback, reminder, explainer): calibration in training only, loaded into sessions 1 and 2, intro training-only, explainer after training, clear stop without the training file, TAB abort inside the reminder saves partial data. Still needs one pass on the real rig. On the rig confirm: calibration runs in training only; sessions 1 and 2 print "calibration loaded from the training run"; a session without the training file stops with the clear message; the explainer opens after training.

### 16. In-task reminder not yet run on the rig  **[VERIFY]**  (new 2026-09)
`simulation_blockReminder` draws into the task window and uses the task's audio (`devices.pah`, `soundBank`). Tested with stubs inside the full runner: ~17 s per environment, sounds fire at the bee angles, textures closed, `SIM_REMINDER_START/END` rows bracket it before `MAIN_BLOCK_START`, TAB abort propagates and the START marker survives in the partial save, `prefs.simulationBlock = 0` removes it entirely. Confirm on the rig that it appears after the sweep and before `MAIN_BLOCK_START`, that the block banner follows cleanly, and that a failure inside it only warns.

### 17. Identity gamma table on the lab machine  **[VERIFY]**  (new 2026-09)
`mergedTask_openWindow` now calls `LoadIdentityClut`. On the Windows lab computer confirm there is no "LoadIdentityClut failed" warning; if it fails, PTB's `SaveIdentityClut` may be needed for that GPU. Nothing in the task may load a gamma table afterwards (the old `colorSandbox` scripts did; keep them off the task path).

### 18. Analysis code updated for the new files and markers  **[DONE 2026-09-21, except the pupil scripts]**
Updated: `effort_auditory_paths` (training paths, per-session EEG files), `merge_sessions` v2 (unique subblock index across sessions, effortLog/continuousEffort/schedule merged, per-session provenance, refuses a training file), new `effort_pair_trials` (consecutive-sound pairing within session and subblock) used by both bias scripts, `plot_task_sequence` (presentation order without sorting merged sessions by GetSecs; dominant-effort shading), `effort_erp` (per-session EEG files, main-only codes 72/73/75/76, `figures.erp` bug), `master_handgrip_analysis`. New `effort_ttl_triggers` splits `triggerLog` into TTL rows and NaN-code marker rows. All run on the task's own output in the stubbed harness.
**Still open:** `eyecleaning_handgrip`, `check_trigger_alignment`, `check_sampling_rates`, `analyze_pupil_handgrip`, `mean_analyze_pupil_handgrip` were not reviewed; `check_trigger_alignment` must use `effort_ttl_triggers` before matching codes, and the pupil scripts should use `paths.training.*` if practice data are analysed.

### 19. Whole-screen luminance of the fixation backgrounds never measured  **[OPEN]**  (new 2026-09)
`baselineBgColor [10 10 10]` and `preCueBaselineBgColor [15 15 15]` were set to estimated means of the arc screens and the cue/squeeze screens. Only 400-px patches were measured with the photometer, and the arc/feedback screens changed with the redrawn sprites. Measure the full screens (fixation vs cue/squeeze; fixation vs localization/prediction) with the photometer at viewing distance, or accept the estimate and note it in the methods.

### 20. Photometer re-check before data collection  **[OPEN, procedural]**  (new 2026-09)
Colors were matched on the 426C monitor on 2026-09-17 (white 120.7 cd/m², black 1.28, target 29.94). Any change of monitor, brightness/contrast setting, computer or room light invalidates it. Before the first participant, run `colorLumCheck.m` in `'colors'` mode (20 screens); all rows must be "OK". Keep `monitorRamps_426C_*.mat` next to the script.

---

## P1 — counterbalancing redesign  **[DONE]**
8-order table lives in `auditory_paths.m` (`orderIdx = mod(subNum-1, 8) + 1`); session-2 block is the unused model; training/practice effort order = session-1 main effort order (via `sessionForOrder = 1` for the training run). See `README_merged_task.md` §3.

---

## P2 — design decisions still open (2026-09)

### 21. Picture size vs light output  **[DECISION]**
All sprite colors are at the same luminance, so a picture's light = coloured area × 29.94 cd/m². Coloured share of the image: bee ≈ 12 %, basket ≈ 26 %, swatter ≈ 8 %, low 4.1 %, high 4.6 %. Pictures shown in comparable windows (bee at feedback vs swatter/basket on every arc screen; low vs high cue) could be scaled so their on-screen coloured area matches. Recommendation: match low/high exactly (scale high by ~0.94 or accept the 0.5 % difference), leave bee/basket/swatter as they are since all three appear in every condition.

### 22. Basket size (`prefs.anim.basketScale`)  **[DECISION]**
Basket is head-sized (190–300 px × 1.00) next to a 120 px swatter, by design. Luis found it large; `0.65` brings it close to the swatter. Cosmetic; changes the arc-screen mean luminance slightly (see item 19).

### 23. `barFrameColor [100 100 100]` vs new `barBackColor [128 128 128]`  **[DECISION, cosmetic]**
Frame is now only ~35 % dimmer than the bar it surrounds. Options: keep; darker frame (e.g. `[70 70 70]`); or drop the frame. Not condition-relevant.

### 24. Remaining pictures not palette-only  **[OPEN, low]**
`hive.png` (body ≈ `232 185 90`, ≈ 74 cd/m² estimated, ~2.5× the target) is drawn in the explainer and in the in-task reminder (outside the block markers). `head.png` and `squeezeHigh.png` are classic-theme / fallback only. Convert `hive.png` with `recolorToPalette.m` (mustard or ochre body) for consistency.

### 25. Record the final violet value  **[OPEN, doc]**
The first-guess violet `[136 107 248]` measured too bright and was corrected by Luis; the corrected RGB is in the last `colorCheck_426C_*.csv` and should be copied into `README_prefs.md` and `recolorToPalette.m` (`P.violet`).

---

## P3 — stale comments / dead code from removed features

### 4. `auditoryTaskprefs.m` call-signature comment + error message  **[DONE]**
Header and error now say `auditory_paths(whichComp, subjectID, sessionNum)`.

### 5. `effortMixPct` joined into prior comment line  **[DONE]**

### 6. `mergedTask_generateSequence` — `local_step_type` 15°/30° bins  **[DONE]**
ODDBALL walk trials are labelled `"Step"`.

### 7. `mergedTask_runEffortGate` — vestigial `switch ... otherwise`  **[NOT REVIEWED]**
Pure cleanup, no behavior change.

### 8. NO_EFFORT remnants in cue path  **[NOT REVIEWED]**
`mergedTask_showEffortCue` `otherwise → 'SQUEEZE'` branch; `effortCueNo` image fields. Harmless.

### 9. `mergedTask_playSoundSweep` — stale grid comment  **[NOT REVIEWED]**
Sweep colors are hard-coded (`[110 110 110]` arc, `[130 130 130]` labels, white dot); demo only, not a measurement window.

### 10. `mergedTask_playAngleSound` — `st.OutDeviceChannels` recheck  **[DONE]**
Dead block removed; the comment in the file records why.

### 11. `mergedTask_loadSoundBank` — `requestedFrontAngles` hardcoded `90:270`  **[NOT REVIEWED]**
Tie to `prefs.task.frontSoundDeg` when convenient.

### 12. `mergedTask_showIntro` wording  **[DONE]**
Rewritten 2026-09: training-only intro, no mention of environments or the hive (bee picture on page 1); classic page 4 now says "two practice blocks".

### 13. `master_script.m` printout  **[DONE]**
Prints the training order or the session's own block.

### 14. `whichComp == 2` leaves Windows paths empty  **[DONE]**
Explicit early error in `auditory_paths`.

---

## Design confirmations (recorded)
- **1° WAV resolution**: one file per degree, 90..270 (181 files/HRTF in `pulses_5x50ms/`). Nearest-angle fallback stays as a safety net only.
- **Training feedback**: every training trial gets feedback (`nFeedbackTrialsPerSubblock = 6` of 6).
- **Handgrip calibration**: done once, in the training run; sessions 1 and 2 load it from `<id>_grip_training.mat` and never recalibrate (verified in `run_auditoryTask`). Training may be on a different day from session 1.
- **Run order**: training run → explainer (both environments, in the subject's block order) → session 1 (reminder of its block) → session 2 (reminder of the other block). `prefs.simulationBlock = 1` turns the reminders on.
- **Luminance target**: 29.94 cd/m² for every condition-relevant color; tolerance ±3 % (meter noise ≈ 1 %). Equal luminance here means equal photometer reading (photometric), not per-subject flicker-photometric isoluminance.
- **Pictures**: only palette RGB values plus black gaps; black is used for outlines and dark parts because dark colors cannot exist in an equal-luminance set. New AI-generated pictures are always passed through `recolorToPalette.m`.
- **`prefs.task.sigma = 15`**: debug value, not final.
- **Explainer/reminder colors**: bell curve mustard `[143 129 29]`, arrows gray `[128 128 128]` (palette), because the reminder runs inside the recorded session.

---

## Documentation
- **`README_prefs.md`** (2026-09-21): added `simulationBlock`, `isTraining`, `useIdentityClut`, `prefs.sim.*` / `prefs.sim.reminder.*`, training-run file names; replaced the sRGB-curve luminance estimates with the photometer table (426C, 2026-09-17); corrected `baselineBgColor` to `[10 10 10]`; added the palette and sprite sections.
- **`README_merged_task.md`** (2026-09-21): rewritten for the three-run structure, reminder, markers, display calibration, new files; smoke test loops over runs 0, 1, 2.
- **Calibration records** (keep with the task): `monitorRamps_426C_2026-09-17_*.mat/.csv/.png`, `colorCheck_426C_2026-09-17_*.csv/.png`, `colorLumCheck.m`, `recolorToPalette.m`, and the before/after sprite previews.

---

## Analysis-side items (merged 2026-09-21)
_Merged from the analysis-root `ISSUES_register.md`, now archived as `ISSUES_register_analysis_OLD.md`. These supersede the status of items 1 and 18 above — analysis side is done too._

### 1 (analysis-side follow-up). Trigger renumbering — analysis scripts confirmed
All analysis scripts now carry the current trigger table: `effort_erp` uses codes 72/73/75/76, and the clock-offset code ranges 61-66 / 51-56 are used consistently in `effort_pupil_timeline` and `check_trigger_alignment`.

### 18 (analysis-side follow-up). Pupil / EEG side reviewed and updated (second pass, same day)
New `effort_run_files(paths, s)` (s = 0 training, 1, 2) so `eyecleaning_handgrip`, `check_trigger_alignment`, `check_sampling_rates` accept the training run; `check_trigger_alignment` drops the NaN-code marker rows, tolerates a text trigger column, warns on count mismatches (`*`) and saves the clock offset with `T`; new `effort_pupil_timeline` loads grip + pupil + alignment for '1' / '2' / 'both' and puts everything on one axis (seconds from each session's own `taskStart`, session 2 shifted by 1e6 s), which fixes `'both'` mode: the old script concatenated both sessions' pupil samples on raw GetSecs, which overlap when the PC was rebooted between days, and used session 1's `taskStart` for session 2's effort log. Both file versions' effort units are handled there (v2 `continuousEffort` is already in eff units; the old scripts subtracted `zeroOffset` a second time). `analyze_pupil_handgrip` and `mean_analyze_pupil_handgrip` use the timeline; release / grip-duration searches stop at the next cue; accidental-grip exclusion looks at the whole-run trace (effort_cue phase included); group script no longer has NO_EFFORT and uses the same baseline as the single-subject script; figure names carry `_session1` / `_session2` / `_both`. `EEG_preprocessing` is per run (`sessionNum` at the top, `<id>_<run>_EEGeye*.mat` intermediates in `paths.eegPreprocDir`, final file `<id>_EEG_finalpreproc_<run>`), uses `effort_ttl_triggers` before EEGLAB shadows tables, and asks `subject_EEG_cleaning(subjectID, runTag)` for per-run lists. Whole chain run on synthetic EyeLink data derived from the stubbed task output (offset recovered to 0.5 ms, no cross-session sample hits, 'both' and group modes).
**Still to do on real data:** name the BrainVision files `<id>_training / _session1 / _session2 .vhdr` (or edit `paths.eegRaw`); give `subject_EEG_cleaning` a run-tag argument; on the rig `prefs.useEyeLink`, `prefs.sendEyelinkMsgs` and `prefs.useParallelPort` must be true (prefs currently ship in test mode); check what `convert_eyelink_asc.py` does with the text messages `SIM_REMINDER_*` (the MATLAB side accepts numeric or text trigger columns).

### Analysis folder layout
All scripts on the MATLAB path. Helpers the others call: `effort_auditory_paths`, `effort_run_files`, `effort_ttl_triggers`, `effort_pair_trials`, `effort_pupil_timeline`. Order per subject is in `master_handgrip_analysis.m`. 2026-09-21 reorg: scripts split into `shared/`, `behavioral/`, `pupil_handgrip/`, `eeg/` subfolders under the analysis root; `EEG_preprocessing.m` and `subject_EEG_cleaning.m` moved into `eeg/` from the shared `EEG functions/` folder (which still holds eeglab, eegfilt_JFC, reconstruct_split_triggers).
