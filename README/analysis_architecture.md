# Analysis Architecture — Handgrip + Auditory Task
# AI-readable reference for making changes to the analysis pipeline
# Last updated: May 2026

## 0. PROJECT ROOT
Base path set in `effort_auditory_paths.m`:
  ROOT = '/Users/caro/Brown Dropbox/Caroline Mclaughlin/Caro_tasks/handgrip_pupil_integrated/'
All functions receive a `paths` struct — NEVER hardcode paths.

---

## 1. FUNCTION SIGNATURES AND FILES

### effort_auditory_paths.m
  paths = effort_auditory_paths(subjectID)
  % subjectID: string e.g. 'AE0002'
  % Returns struct with ALL file paths for this subject:
  %   paths.gripMat{1}         session 1 task .mat
  %   paths.gripMat{2}         session 2 task .mat
  %   paths.mergedGripMat      merged sessions .mat
  %   paths.pupilCsvRaw{s}     raw EyeLink CSV (from convert_eyelink_asc.py)
  %   paths.pupilCsvClean{s}   cleaned pupil CSV
  %   paths.pupilMatClean{s}   cleaned pupil MAT
  %   paths.triggerAlignMat{s} trigger alignment table .mat
  %   paths.results.behavior      per-subject behavioral figure output folder
  %   paths.results.groupBehavior group behavioral figure output folder
  %   paths.results.pupil         per-subject pupil figure output folder
  %   paths.results.groupPupil    group pupil figure output folder
  %   paths.results.erp           per-subject EEG/ERP figure output folder
  %   paths.allSubjects        cell array of all subject IDs for group analysis

### eyecleaning_handgrip.m
  eyecleaning_handgrip(paths, s)
  % s: integer 1 or 2 (session number)
  % Reads:  paths.pupilCsvRaw{s}
  % Writes: paths.pupilCsvClean{s}, paths.pupilMatClean{s}
  % Output .mat contains: pupil_time (sec), pupil_left, pupil_right, pupil_mean
  % Blink padding: 150 samples each side (before zeroing → NaN → linear interp)
  % All times are EyeLink ms / 1000 (NOT yet aligned to GetSecs clock)

### check_trigger_alignment.m
  check_trigger_alignment(paths, s)
  % Reads:  paths.gripMat{s}, paths.pupilCsvRaw{s}
  % Writes: paths.triggerAlignMat{s}  (MATLAB table T)
  % Table T has columns: code, n, mean_offset_ms, std_offset_ms
  % offset = EyeLink_time_ms - task_GetSecs_ms (per trigger code)
  % BEST CODE for alignment: 61-66 (THRESHOLD_CROSS) — lowest jitter
  % FALLBACK:                51-56 (EFFORT_CUE)
  % AVOID for alignment:     71-76 (audio latency), 81-96 (response-locked)

### check_sampling_rates.m
  check_sampling_rates(paths, s)
  % Reads: paths.gripMat{s}, paths.pupilMatClean{s}
  % Prints to console only — no files saved
  % Reports: median BIOPAC interval (ms), inferred Hz, EyeLink sampling rate

### merge_sessions.m
  merge_sessions(paths)
  % Reads:  paths.gripMat{1}, paths.gripMat{2}
  % Writes: paths.mergedGripMat
  % Merge rules:
  %   - data.trials: vertcat, adds sessionNum column (1 or 2)
  %   - data.effortLog: fields t_task, v concatenated; phase field concatenated
  %   - data.continuousEffort: same as effortLog
  %   - data.triggerLog: concatenated
  %   - Scalar fields (taskStart, calibration, subjectID, etc.): keep session 1 value
  % WARNING: merge_sessions assumes field names match exactly between sessions

### analyze_pupil_handgrip.m
  analyze_pupil_handgrip(paths, session)
  % session: '1', '2', or 'both'
  %   'both' -> loads paths.mergedGripMat
  %   '1'    -> loads paths.gripMat{1}
  %   '2'    -> loads paths.gripMat{2}
  % Reads additionally: paths.pupilMatClean{s}, paths.triggerAlignMat{s}
  %   (for 'both': loads both sessions' pupil/alignment files)
  % Writes figures to: paths.results.pupil

### analyze_auditory_accuracy.m
  analyze_auditory_accuracy(paths)
  % Reads: paths.mergedGripMat
  % Writes: figures to paths.results.behavior

### analyze_auditory_prediction_accuracy.m
  analyze_auditory_prediction_accuracy(paths)
  % Reads: paths.mergedGripMat
  % Writes: figures to paths.results.behavior

### analyze_auditory_perceptual_bias.m
  analyze_auditory_perceptual_bias(paths)
  % Reads: paths.mergedGripMat

### analyze_auditory_bias_after_surprise.m
  analyze_auditory_bias_after_surprise(paths)
  % Reads: paths.mergedGripMat

### plot_task_sequence.m
  plot_task_sequence(paths)
  % Reads: paths.mergedGripMat

### mean_analyze_pupil_handgrip.m
  mean_analyze_pupil_handgrip(paths)
  % Loops over paths.allSubjects
  % Calls per-subject analyze_pupil_handgrip for each
  % Averages and saves group figures to paths.results.groupPupil

---

## 2. DATA STRUCTURES

### data.trials (table) — one row per trial
  Key columns:
    effortCondition     'LOW' or 'HIGH'
    taskType            'CHANGEPOINT' or 'ODDBALL' (session-level, same per session)
    subblockIndex       1, 2, or 3
    effortIndex         1=LOW, 2=HIGH
    comboIdx            (effortIdx-1)*3 + subblockIdx  [1..6] — maps to trigger codes
    cueOnset            GetSecs at effort cue display
    thresholdOnset      GetSecs at grip threshold crossing
    gateEnd             GetSecs when hold requirement ended
    soundOnset          GetSecs at actual sound playback (PsychPortAudio DAC time)
    localizationOnset   GetSecs at localization screen
    predictionOnset     GetSecs at prediction screen
    localizationClick   GetSecs at localization response
    predictionClick     GetSecs at prediction response
    soundAngle          degrees azimuth
    localizationResp    degrees azimuth response
    predictionResp      degrees azimuth prediction
    trialResult         'success' | 'failure' | 'abort'
    isChangepoint       logical
    isOddball           logical

### data.effortLog (struct of arrays) — gate-window samples only
  t_task    relative seconds from data.taskStart (IMPORTANT: add data.taskStart to align with GetSecs)
  v         voltage (raw BIOPAC, 0-5V range)
  phase     cell array of strings (all = 'gate' for effortLog)
  NOTE: recording stops at gateEnd — no post-release samples here

### data.continuousEffort (struct of arrays) — full session coverage
  t_task    relative seconds from data.taskStart (add data.taskStart for GetSecs alignment)
  v         voltage
  phase     cell array of strings: 'fixation','effort_cue','gate','release','failure_screen','post_sound','iti'
  NOTE: only present in data collected with new task code (after May 2026)
  BACKWARD COMPATIBILITY: check isfield(data,'continuousEffort') before using

### data.taskStart — scalar GetSecs time at task loop start
  CRITICAL: may be NaN in aborted/incomplete sessions
  Always check: if isnan(data.taskStart) -> disable effort analysis, warn

### data.calibration
  Structure with handgrip calibration values
  data.calibration.mvc    (max voluntary contraction voltage)
  Threshold voltage = data.calibration.mvc * (effortLevel/100)

### Pupil data (in cleaned .mat):
  pupil_time     EyeLink timestamp in seconds (ms/1000 from EyeLink clock — NOT GetSecs)
  pupil_left     left eye pupil size (arbitrary EyeLink units)
  pupil_right    right eye pupil size
  pupil_mean     mean of left and right (NaN where blink in either eye)

---

## 3. TIMEBASE CONVENTIONS

### Task timestamps (data.trials columns)
  All in absolute GetSecs seconds (MATLAB CPU clock)
  These are directly comparable to each other

### Effort log times
  data.effortLog.t_task = GetSecs_at_sample - data.taskStart  (relative!)
  To align with trial timestamps: effort_time_abs = t_task + data.taskStart

### Pupil timestamps
  Raw: EyeLink ms / 1000
  Aligned: add offset from T table (triggerAlignMat) to convert EyeLink seconds -> GetSecs equivalent
  offset_sec = T.mean_offset_ms / 1000  (using best matching trigger code row)
  pupil_time_aligned = pupil_time + offset_sec

### Clock alignment procedure in analyze_pupil_handgrip.m:
  1. Load T = trigger alignment table for each session
  2. Find row where T.code == PRIMARY_OFFSET_CODES (61:69) — THRESHOLD_CROSS codes
  3. If not found, fall back to FALLBACK_OFFSET_CODES (51:59) — EFFORT_CUE codes
  4. Compute mean offset_sec across matching rows
  5. Apply: pupil_time_aligned = pupil_time + offset_sec
  PRIMARY_OFFSET_CODES = 61:69
  FALLBACK_OFFSET_CODES = 51:59

---

## 4. TRIGGER CODE TABLE

  Format: code = (effortIdx-1)*3 + subblockIdx + base
  effortIdx: 1=LOW, 2=HIGH
  subblockIdx: 1, 2, or 3

  EFFORT_CUE        base=50  codes 51-56
  THRESHOLD_CROSS   base=60  codes 61-66
  SOUND_ONSET       base=70  codes 71-76
  LOCALIZATION_ONSET base=110 codes 111-116
  LOCALIZATION_CLICK base=80  codes 81-86
  PREDICTION_ONSET  base=120 codes 121-126
  PREDICTION_CLICK  base=90  codes 91-96

  TASK_START        code=10  (session start)
  BLOCK_START       code=20
  SUBBLOCK_START    code=30

  USE FOR PUPIL ALIGNMENT: THRESHOLD_CROSS (61-66) — lowest jitter, motor-locked
  DO NOT USE: SOUND_ONSET (25ms hardware latency), CLICK codes (response-time variable)

---

## 5. KEY CONSTANTS IN analyze_pupil_handgrip.m

  PRIMARY_OFFSET_CODES  = 61:69   % for clock alignment
  FALLBACK_OFFSET_CODES = 51:59
  EYE_TO_ANALYZE        = 'both'  % 'left','right','both' (mean if both)
  BASELINE_CORRECT      = false   % true = subtract mean of BASELINE_WINDOW_SEC
  BASELINE_WINDOW_SEC   = [-0.4, 0]  % relative to cue onset
  PRE_EVENT_TIME        = 0.10    % seconds before event to include in epoch
  WINDOW_MARGIN_SEC     = 0.10    % safety margin subtracted from inter-trial interval
  MIN_POST_SEC          = 0.50    % minimum post-event window to include a trial
  MAX_POST_THRESHOLD_SEC = 3.00   % cap on threshold-aligned epoch length
  MAX_POST_SQUEEZE_SEC   = 2.50   % cap on squeeze-aligned epoch length
  SQUEEZE_ONSET_THRESHOLD = 0.20  % fraction of thresholdRequired for onset detection

---

## 6. EFFORT ANALYSIS LOGIC IN analyze_pupil_handgrip.m

### Loading effort data (lines ~183-205):
  effort_time_rel = data.effortLog.t_task   % relative
  effort_time = effort_time_rel + data.taskStart  % -> absolute GetSecs
  If data.taskStart is NaN or missing: has_effort_data = false, effort_time = []
  Prefer data.continuousEffort if available (isfield check):
    use continuousEffort.t_task + data.taskStart and continuousEffort.v

### Squeeze onset estimate (lines ~316-341):
  Per trial: find first effort sample where v > 0.20 * thresholdRequired
  Between cueOnset and thresholdOnset
  Falls back to thresholdOnset if no sample found above threshold in that window
  Uncertainty: ~37ms (one BIOPAC sample at ~27Hz)

### Voltage-at-gateEnd (sanity check, not used in figures):
  Last effort sample before gateEnd, normalized by thresholdRequired
  Expected ~1.0 (subject is still squeezing at end of hold window)
  Values < 0.5 indicate early release

---

## 7. BACKWARD COMPATIBILITY NOTES

### Old data (before May 2026 continuous effort recording):
  - data.continuousEffort: does NOT exist. Use isfield check.
  - data.effortLog: has t_task, v, (phase may be absent or all 'gate')
  - Consequence: effort trace only available during gate window per trial

### data.taskStart:
  - May be NaN in aborted sessions or early test data
  - Always guard: if ~isfield(data,'taskStart') || isnan(data.taskStart) -> skip effort

### sessions field naming:
  - Some early test mats (march_test/, april_test/) may have different field names
  - Production data under subject_task_data/ uses current schema

---

## 8. FIGURE OUTPUTS (analyze_pupil_handgrip.m)

Saved to paths.results.pupil/<subjectID>_<name>.png:

  threshold_aligned_pupil.png
    - x-axis: time re threshold crossing
    - y-axis: pupil size (or % change if BASELINE_CORRECT)
    - Lines: HIGH (red) vs LOW (blue), shaded SEM

  squeeze_aligned_pupil.png
    - Top subplot: pupil aligned to estimated squeeze onset
    - Bottom subplot: mean effort trace (voltage/threshold) same alignment
    - Lines: HIGH vs LOW

  sound_aligned_pupil.png
    - x-axis: time re soundOnset
    - Lines: HIGH vs LOW
    - Note: soundOnset is already correct acoustic time (PsychPortAudio DAC)

  cue_aligned_pupil.png
    - x-axis: time re effort cue onset
    - Captures anticipatory pupil dilation before effort
    - Trials with accidental early grips excluded (effort > threshold before cueOnset)

---

## 9. FILE I/O SUMMARY

Function                        Reads                                  Writes
effort_auditory_paths           (none)                                 paths struct (in memory)
eyecleaning_handgrip            pupilCsvRaw{s}                         pupilCsvClean{s}, pupilMatClean{s}
check_trigger_alignment         gripMat{s}, pupilCsvRaw{s}             triggerAlignMat{s}
check_sampling_rates            gripMat{s}, pupilMatClean{s}           (console only)
merge_sessions                  gripMat{1}, gripMat{2}                 mergedGripMat
analyze_pupil_handgrip          gripMat or mergedGripMat,              figures in results.pupil
                                pupilMatClean{s}, triggerAlignMat{s}
analyze_auditory_accuracy       mergedGripMat                          figures in results.behavior
analyze_auditory_prediction_accuracy  mergedGripMat                    figures in results.behavior
analyze_auditory_perceptual_bias      mergedGripMat                    figures in results.behavior
analyze_auditory_bias_after_surprise  mergedGripMat                    figures in results.behavior
plot_task_sequence              mergedGripMat                          figures in results.behavior
mean_analyze_pupil_handgrip     all subjects' mergedGripMat            figures in results.groupPupil

---

## 10. DEPENDENCIES / TOOLBOXES

  shadedErrorBar.m  — local utility, must be on MATLAB path
  MATLAB Signal Processing Toolbox  — used for interp1 / filtering in pupil cleaning
  EyeLink DataViewer — needed upstream to export EDF -> ASC (not MATLAB)
  Python 3 + pandas  — needed for convert_eyelink_asc.py (run once per session)

---

## 11. ADDING A NEW ANALYSIS FUNCTION

1. Signature: myNewAnalysis(paths) — always takes paths, no raw strings
2. Load data:  load(paths.mergedGripMat, 'data') or load(paths.gripMat{s}, 'data')
3. Load pupil: load(paths.pupilMatClean{s}) for pupil_time / pupil_mean
4. Apply clock offset from paths.triggerAlignMat{s} if using pupil times
5. Save figures to: paths.results.behavior (or paths.results.pupil / paths.results.erp if the
   analysis is pupil- or EEG-specific)
6. Register in master_handgrip_analysis.m under the appropriate step
7. Add entry to README_analysis.md and this file
