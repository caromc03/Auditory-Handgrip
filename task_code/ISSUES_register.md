# Merged auditory + effort task — issue register

Status legend: **[OPEN]** to do · **[DONE]** fixed by Luis · **[NEEDS FILE]** blocked on `run_auditoryTask.m` · **[DESIGN]** decided, ready to code · **[VERIFY]** confirm against `run_auditoryTask.m`

> Still missing for full review: **`run_auditoryTask.m`** (the only critical file). The big "AI README" is largely about this file; its trigger/flow/field sections can't be finalized until it arrives.

---

## P0 — correctness / will affect data or analysis

### 1. Trigger codes renumbered when NO_EFFORT was removed  **[OPEN, analysis-critical]**
`mergedTask_eventCode`: `comboIdx = (effortIdx-1)*numel(canonicalSubblockTypes) + subIdx`.
`canonicalEffortTypes` is now `{LOW_EFFORT, HIGH_EFFORT}` (LOW=1, HIGH=2) and
`canonicalSubblockTypes` is `{RANDOM, CHANGEPOINT, ODDBALL}` (1/2/3).

New combo indices (1..6):

| effort × model | combo |
|---|---|
| LOW + RANDOM | 1 |
| LOW + CHANGEPOINT | 2 |
| LOW + ODDBALL | 3 |
| HIGH + RANDOM | 4 |
| HIGH + CHANGEPOINT | 5 |
| HIGH + ODDBALL | 6 |

New full code table (base + combo):

| Event | base | LOW+RND | LOW+CP | LOW+OB | HIGH+RND | HIGH+CP | HIGH+OB |
|---|---|---|---|---|---|---|---|
| SUBBLOCK_START | 30 | 31 | 32 | 33 | 34 | 35 | 36 |
| SUBBLOCK_END | 40 | 41 | 42 | 43 | 44 | 45 | 46 |
| EFFORT_CUE | 50 | 51 | 52 | 53 | 54 | 55 | 56 |
| THRESHOLD_CROSS | 60 | 61 | **62** | **63** | 64 | **65** | **66** |
| SOUND_ONSET | 70 | 71 | 72 | 73 | 74 | 75 | 76 |
| LOCALIZATION_CLICK | 80 | 81 | 82 | 83 | 84 | 85 | 86 |
| PREDICTION_CLICK | 90 | 91 | 92 | 93 | 94 | 95 | 96 |
| LOCALIZATION_ONSET | 110 | 111 | 112 | 113 | 114 | 115 | 116 |
| PREDICTION_ONSET | 120 | 121 | 122 | 123 | 124 | 125 | 126 |

Block start/end are unchanged (they use `subIdx`, not combo): CP start=12 end=22, OB start=13 end=23. Training 100/101 unchanged.
**Action:** update any analysis script with hard-coded codes. Old threshold set "64,65,66,68,69" → new main-task thresholds are **62, 63, 65, 66** (LOW+CP, LOW+OB, HIGH+CP, HIGH+OB); training threshold LOW+RANDOM = 61.

### 2. Arc response clamp snaps lower-left to the right end  **[OPEN]**
`mergedTask_collectArcResponse`: `angle = min(max(angle,0),180)` sends every negative `atan2d` value to 0 (right end). A lower-left cursor (`atan2d ≈ −135°`) jumps across to the right. Replace with nearest-end snap:
```matlab
angle = atan2d(centerY - mouseY, mouseX - centerX);
if     angle < -90, angle = 180;   % lower-left  -> LEFT end
elseif angle <   0, angle =   0;   % lower-right -> RIGHT end
end
```
Masked on Windows by `SetMouse` warping; visible on the Mac no-warp path. `resp.angleDeg = 270 - angle` unchanged.

### 3. EyeLink EDF saved to `pwd/edf_out`  **[DESIGN — decided]**
`mergedTask_cleanup` writes to the current working directory. Move it into the subject results folder.
**Plan:** pass `paths` into cleanup; write to `fullfile(paths.subject.results.dir,'eyelink')`, keeping the rename to `prefs.edfFullName`. Result: `.../Task_Data/sub001/eyelink/sub001_eye_session1.edf`. (Cleanup signature gains `paths`; `run_auditoryTask` already holds it.)

---

## P1 — counterbalancing redesign  **[DESIGN — decided: 8-order]**

8 orders, repeat every 8 subjects; session-1 and session-2 effort orders independent; session-2 block forced to the unused model; **training effort order = session-1 main effort order**.

`orderIdx = mod(subNum-1, 8) + 1`

| order | S1 block | S1 effort | S2 effort |
|---|---|---|---|
| 1 | CHANGEPOINT | LOW→HIGH | LOW→HIGH |
| 2 | CHANGEPOINT | LOW→HIGH | HIGH→LOW |
| 3 | CHANGEPOINT | HIGH→LOW | LOW→HIGH |
| 4 | CHANGEPOINT | HIGH→LOW | HIGH→LOW |
| 5 | ODDBALL | LOW→HIGH | LOW→HIGH |
| 6 | ODDBALL | LOW→HIGH | HIGH→LOW |
| 7 | ODDBALL | HIGH→LOW | LOW→HIGH |
| 8 | ODDBALL | HIGH→LOW | HIGH→LOW |

**`auditory_paths.m` changes:**
- Replace the 4-row `local_mainOrders`/`local_effortOrders` tables with one 8-row table of `{S1block, S1effort(2), S2effort(2)}`.
- `s2Block = otherBlock(s1Block)`; `mainBlockOrder = {s1Block, s2Block}` (full, both sessions).
- `effortSubblockOrder = (sessionNum==1) ? s1Effort : s2Effort` (current session only).
- Header comment table updated to the 8 rows above.

**`mergedTask_buildSchedule.m` change:**
- Training order: replace the subject-parity rule (`mod(subNum,2)`) with `prefs.main.effortSubblockOrder` (which equals the session-1 effort order, since training only runs in session 1).

No change needed to the per-session block selection — `buildSchedule` already indexes `mainBlocks` by `sessionNum`.

---

## P2 — stale comments / dead code from removed features

### 4. `auditoryTaskprefs.m` call-signature comment + error message wrong  **[OPEN]**
Header and the `error(...)` text say `auditory_paths(whichComp, selectedHRTF, subjectID)`. Real signature is `auditory_paths(whichComp, subjectID, sessionNum)` and HRTF is auto-loaded. Fix both strings so the error doesn't misdirect.

### 5. `effortMixPct` joined into prior comment line  **[DONE]** (Luis)

### 6. `mergedTask_generateSequence` — `local_step_type` uses 15°/30° bins  **[DESIGN — decided: remove]**
Inherited from the old 15° grid; meaningless at 1° resolution. Decision: drop the granular "One step/Two step/..." labels. Simplest: label ODDBALL non-event trials `"Step"` (or just keep `trialType` = "Oddball"/"Initial"/"Step") and delete `local_step_type`. Confirm no analysis reads these strings before removing.

### 7. `mergedTask_runEffortGate` — vestigial `switch upper(spec.effortType) ... otherwise`  **[OPEN]**
Empty switch with only `otherwise` left over from NO_EFFORT. Flatten to plain code (simulate-branch then real-gate). Pure cleanup, no behavior change.

### 8. NO_EFFORT remnants in cue path  **[OPEN]**
`mergedTask_showEffortCue` `otherwise → 'SQUEEZE'` branch is now dead; `prefs.images.effortCueNo` / `paths.task.images.effortCueNo` are unused. Leave the fallback (harmless) but the `effortCueNo` image fields can be removed when convenient.

### 9. `mergedTask_playSoundSweep` — stale grid comment  **[OPEN]**
Comment claims `90:15:270` "matches the WAV bank grid so no nearest-angle fallback is triggered." With a 1° bank that reasoning is moot (15° angles still exist, still no fallback). Functionally fine. Update the comment; optionally sweep finer (e.g. `90:5:270`) if you want a smoother demo.

### 10. `mergedTask_playAngleSound` — `st.OutDeviceChannels` is not a real GetStatus field  **[OPEN, low]**
The channel-recheck reads a non-existent field, always throws, is caught, and falls back to the wav's own channel count (already matched at load). Dead code. Prefer `devices.audioDeviceInfo.NrOutputChannels` if you want a real recheck, or delete the block.

### 11. `mergedTask_loadSoundBank` — `requestedFrontAngles` hardcoded `90:270`  **[OPEN, low]**
Not read from `prefs.task.frontSoundDeg`. Same range today, so harmless; tie them together to avoid future drift.

### 12. `mergedTask_showIntro` classic page 4 wording  **[OPEN, low]**
Says "two auditory blocks (Changepoint and Oddball), each with multiple subblocks" — true across both sessions, but each *session* runs one block with two effort subblocks. Reword to match per-session structure. (Animated pages are fine.)

### 13. `master_script.m` printout  **[OPEN, cosmetic]**
"Block: %s" prints the full two-element order; the session's actual block is `mainBlockOrder{sessionNum}`. Minor.

### 14. `whichComp == 2` leaves Windows paths empty  **[DESIGN — decided: add error]**
Add an explicit early check in `auditory_paths`: if `whichComp==2` and `calibrationDataDir`/`sonicomFrontRoot` are empty, error with "fill in the lab Windows paths" rather than failing later on a malformed path.

---

## Design confirmations (recorded)
- **1° WAV resolution**: one file per degree, 90..270 (181 files/HRTF in `pulses_5x50ms/`). Loader maps each integer; nearest-angle fallback stays as a safety net only.
- **Training feedback**: every training trial gets feedback (placeholder counts; will raise for the real version).
- **Session-2 calibration**: reused from session 1 (`calibrationFile` → `*_grip_session1.mat`). **[VERIFY]** that `run_auditoryTask` loads it in session 2 instead of recalibrating.
- **`prefs.task.sigma = 15`**: debug value, not final.

---

## Documentation
- **`README_prefs.md`**: rewritten to match current `auditoryTaskprefs.m` (see updated file). Removed: `subjPaths.*`, `noEffortPreSoundSec`, `training.effortType`, `postSoundHoldMs`, `minTaskBarMax`; corrected all RGB values; added animated/`anim.*`, sequence run-length + feedback-guard fields, EDF/eyelink fields, effort-cue colors, theme image paths.
- **Big "AI README"**: needs a pass once `run_auditoryTask.m` is available. Known required corrections already identified: remove NO_EFFORT throughout; `holdMs = 500` (not 200); 1° grid (not 15°); sound folder `pulses_5x50ms` (not `pinkNoise_750ms`); 8-order counterbalancing (not 4/12); new trigger combo table (item 1); animated theme; `continuousEffort` v2 already documented in its addendum.
