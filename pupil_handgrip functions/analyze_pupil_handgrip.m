function analyze_pupil_handgrip(paths, session)
% ANALYZE_PUPIL_HANDGRIP
% Pupil + effort analysis for the session-split auditory + effort task.
%
% Usage:
%   analyze_pupil_handgrip(paths, 'both')  % both sessions -- uses merged grip mat
%   analyze_pupil_handgrip(paths, '1')     % session 1 only -- uses per-session grip mat
%   analyze_pupil_handgrip(paths, '2')     % session 2 only -- uses per-session grip mat
%
% For 'both': requires paths.mergedGripMat, both pupilCsvClean, both triggerAlignMat
% For '1'/'2': uses paths.gripMat{s} directly (no merged mat needed)

if nargin < 2, session = 'both'; end
session = char(session);

%% Resolve grip mat, pupil CSVs, and trigger alignment files from paths
switch session
    case 'both'
        handgripMatPath = paths.mergedGripMat;
        if ~isfile(handgripMatPath)
            error('Merged grip mat not found: %s\nRun merge_sessions(paths) first.', handgripMatPath);
        end
        pupilCsvClean = paths.pupilCsvClean;   % cell {1x2}
        T_input       = paths.triggerAlignMat; % cell {1x2}
        for si = 1:2
            if ~isfile(pupilCsvClean{si})
                error('Session %d cleaned pupil CSV not found: %s', si, pupilCsvClean{si});
            end
            if ~isfile(T_input{si})
                error('Session %d trigger alignment mat not found: %s\nRun check_trigger_alignment(paths,%d) first.', si, T_input{si}, si);
            end
        end
    case {'1','2'}
        s = str2double(session);
        handgripMatPath = paths.gripMat{s};
        if ~isfile(handgripMatPath)
            error('Session %d grip mat not found: %s', s, handgripMatPath);
        end
        pupilCsvClean = paths.pupilCsvClean(s);   % 1-element cell
        T_input       = paths.triggerAlignMat(s); % 1-element cell
        if ~isfile(pupilCsvClean{1})
            error('Session %d cleaned pupil CSV not found: %s', s, pupilCsvClean{1});
        end
        if ~isfile(T_input{1})
            error('Session %d trigger alignment mat not found: %s\nRun check_trigger_alignment(paths,%d) first.', s, T_input{1}, s);
        end
    otherwise
        error('session must be ''1'', ''2'', or ''both''. Got: %s', session);
end

figureDir = paths.figures.pupil;
if ~exist(figureDir, 'dir'), mkdir(figureDir); end

% Normalise trigger alignment inputs to cell of tables (load from file if needed)
T = cell(size(T_input));
for si = 1:numel(T_input)
    S_t = load(T_input{si}, 'T');
    T{si} = S_t.T;
end
nSessions = numel(pupilCsvClean);

%% Settings
PRIMARY_OFFSET_CODES  = 61:69;  % threshold triggers (BASE 60 + comboIdx 1-9)
FALLBACK_OFFSET_CODES = 51:59;  % effort cue triggers (BASE 50 + comboIdx 1-9)

EYE_TO_ANALYZE = 'both';   % 'left', 'right', or 'both'

% ---- Pupil baseline correction ----
% Baseline window = pre-trial fixation period before the effort cue screen.
% Reference point: t_cue = cueOnset = time of EFFORT_CUE trigger (codes 51-59,
%   base 50 + comboIdx). This is the screen flip that ends the fixation cross.
% prefs.task.preTrialFixationSec = 0.5 s (current task setting).
% Window [-0.4, 0] uses 400 ms of the 500 ms fixation, leaving a 100 ms
%   safety margin for blinks at fixation onset. This period is condition-blind:
%   the subject does not yet know the effort type -- ideal as a pupil baseline.
% Same window applied to all conditions.
BASELINE_CORRECT        = true;            % apply to both figures
BASELINE_WINDOW_SEC     = [-0.3, 0];     % seconds relative to cueOnset (400 ms of 500 ms fixation)

PRE_EVENT_TIME = 0.10;      % seconds before alignment event for plotting! 

% these are buffers we add so never overlap with next trial 
WINDOW_MARGIN_SEC = 0.10;  % keep this buffer before the next cue (so 100 ms before starting next trial)
MIN_POST_SEC = 0.50;       % never go below this automatically
MAX_POST_THRESHOLD_SEC = 3.00; % never plot 3 seconds post threshold 
MAX_POST_SQUEEZE_SEC   = 2.50; % same but for squeezing 

%% Load grip data
S = load(handgripMatPath);
if ~(isfield(S, 'data') && isstruct(S.data) && isfield(S.data, 'trials'))
    error('Expected merged task output (data.trials). Pass paths.mergedGripMat.');
end
data = S.data;
trialsAll = data.trials;

%% Load pupil data for each session, apply per-session clock offset, concatenate
% Each session's EyeLink timestamps are shifted to the task clock using the
% offset computed by check_trigger_alignment for that session.
pupil_time     = [];
pupil_diameter = [];
pupil_session  = [];   % which session each sample belongs to (for diagnostics)

for si = 1:nSessions
    pupilData_si = readtable(pupilCsvClean{si});
    T_si = T{si};

    % Compute clock offset for this session
    useRows_si = T_si(ismember(T_si.code, PRIMARY_OFFSET_CODES) & T_si.nPairs > 0, :);
    usedFamily_si = 'threshold triggers';
    if isempty(useRows_si)
        useRows_si = T_si(ismember(T_si.code, FALLBACK_OFFSET_CODES) & T_si.nPairs > 0, :);
        usedFamily_si = 'effort cue triggers';
    end
    if isempty(useRows_si)
        error('Session %d: T does not contain usable triggers for clock offset.', si);
    end
    offset_si = -sum(useRows_si.meanDiff_ms .* useRows_si.nPairs) / sum(useRows_si.nPairs) / 1000;
    fprintf('\n=== SESSION %d CLOCK OFFSET (%s) ===\n', si, usedFamily_si);
    fprintf('Codes: %s  |  Offset: %+0.6f sec\n', mat2str(useRows_si.code'), offset_si);

    % Extract pupil channel
    switch EYE_TO_ANALYZE
        case 'left',  diam_si = pupilData_si.left_pupil;
        case 'right', diam_si = pupilData_si.right_pupil;
        case 'both'
            if ismember('mean_pupil', pupilData_si.Properties.VariableNames)
                diam_si = pupilData_si.mean_pupil;
            else
                diam_si = (pupilData_si.left_pupil + pupilData_si.right_pupil) / 2;
            end
        otherwise
            error('Unknown EYE_TO_ANALYZE setting.');
    end

    time_si = double(pupilData_si.time) / 1000 + offset_si;  % task-clock seconds
    pupil_time     = [pupil_time;     time_si(:)];     %#ok<AGROW>
    pupil_diameter = [pupil_diameter; double(diam_si(:))]; %#ok<AGROW>
    pupil_session  = [pupil_session;  si * ones(numel(time_si), 1)]; %#ok<AGROW>
end
fprintf('\nTotal pupil samples after merge: %d  (session 1: %d, session 2: %d)\n\n', ...
    numel(pupil_time), sum(pupil_session==1), sum(pupil_session==2));

%% Build trial table and next-cue times
trialsAll.originalRow = (1:height(trialsAll))';
phaseMaskAll = true(height(trialsAll),1);
if ismember('phase', trialsAll.Properties.VariableNames)
    phaseMaskAll = strcmpi(string(trialsAll.phase), 'MAIN');
end

cueMask = phaseMaskAll & isfinite(double(trialsAll.cueOnset));
cueTable = trialsAll(cueMask, :);
cueTable = sortrows(cueTable, 'cueOnset');
nextCue = [double(cueTable.cueOnset(2:end)); NaN];
nextCueByRow = nan(height(trialsAll),1);
nextCueByRow(cueTable.originalRow) = nextCue;
trialsAll.nextCueOnset = nextCueByRow;

% Keep successful sound trials for analysis
successMask = true(height(trialsAll),1);
if ismember('success', trialsAll.Properties.VariableNames)
    successMask = logical(trialsAll.success);
end
if ismember('soundPlayed', trialsAll.Properties.VariableNames)
    successMask = successMask & logical(trialsAll.soundPlayed);
end
if ismember('nSoundsPlayed', trialsAll.Properties.VariableNames)
    successMask = successMask & (double(trialsAll.nSoundsPlayed) <= 1);
end
validMask = phaseMaskAll & successMask;
trials = trialsAll(validMask, :);

%% Labels and calibration thresholds
effortTypeStr = upper(string(trials.effortType));

lowThr = NaN;
highThr = NaN;
if isfield(data, 'calibration') && isstruct(data.calibration)
    if isfield(data.calibration, 'lowThr'), lowThr = data.calibration.lowThr; end
    if isfield(data.calibration, 'highThr'), highThr = data.calibration.highThr; end
end

%% Effort log
has_effort_data = isfield(data, 'effortLog') && ~isempty(data.effortLog) && ...
    isfield(data.effortLog, 't_task') && isfield(data.effortLog, 'v');
if has_effort_data
    effort_time_rel = double(data.effortLog.t_task(:));   % seconds from task start (relative)
    effort_voltage  = double(data.effortLog.v(:));
    % data.taskStart is GetSecs() at task start -- must be added to convert effort_time
    % from relative (seconds from task start) to absolute (GetSecs), matching all
    % trial timestamp columns (cueOnset, thresholdOnset, gateEnd, soundOnset).
    if isfield(data, 'taskStart') && isscalar(data.taskStart) && isfinite(data.taskStart)
        effort_time = effort_time_rel + double(data.taskStart);
    else
        % taskStart is NaN or missing: cannot align effort log with trial timestamps.
        % Disable effort-log-dependent analyses to avoid silent wrong results.
        warning('analyze_pupil_handgrip: data.taskStart is missing or NaN. Effort log cannot be aligned to trial timestamps - effort-trace plots and grip-release timing will be skipped.');
        has_effort_data = false;
        effort_time    = [];
        effort_voltage = [];
    end
else
    effort_time = [];
    effort_voltage = [];
end

%% Timing sanity checks -- threshold -> sound onset, threshold -> Good job screen
% Expected values (from auditoryTaskprefs.m):
%   threshold -> sound  : ~0 ms   (sound fires at threshold cross, waitForStart=0)
%   threshold -> gateEnd: ~500 ms (holdMs=500 -- hold period before release screen)

fprintf('\n=== TIMING SANITY CHECK ===\n');

% 1. Threshold -> sound onset
effortDelay = double(trials.soundOnset) - double(trials.thresholdOnset);
effortDelay = effortDelay(isfinite(effortDelay));
if isempty(effortDelay)
    avg_threshold_to_sound_sec = 0.0;
    fprintf('Threshold -> sound onset : NO DATA\n');
else
    avg_threshold_to_sound_sec = mean(effortDelay, 'omitnan');
    fprintf('Threshold -> sound onset : mean = %+.1f ms | std = %.1f ms | min = %.1f ms | max = %.1f ms | n = %d  (expected ~0 ms)\n', ...
        mean(effortDelay)*1000, std(effortDelay)*1000, min(effortDelay)*1000, max(effortDelay)*1000, numel(effortDelay));
end

% 2. Threshold -> Good job screen (gateEnd = hold complete = release screen flip)
if ismember('gateEnd', trials.Properties.VariableNames)
    holdDelay = double(trials.gateEnd) - double(trials.thresholdOnset);
    holdDelay = holdDelay(isfinite(holdDelay) & holdDelay > 0);
    if isempty(holdDelay)
        fprintf('Threshold -> Good job screen : NO DATA\n');
    else
        fprintf('Threshold -> Good job screen : mean = %.1f ms | std = %.1f ms | min = %.1f ms | max = %.1f ms | n = %d  (expected ~500 ms = holdMs)\n', ...
            mean(holdDelay)*1000, std(holdDelay)*1000, min(holdDelay)*1000, max(holdDelay)*1000, numel(holdDelay));
    end
else
    fprintf('Threshold -> Good job screen : gateEnd column not found in trials\n');
end

% 3. Cue onset -> threshold crossing (grip reaction time), split by effort level
if ismember('cueOnset', trials.Properties.VariableNames)
    gripRT_all = double(trials.thresholdOnset) - double(trials.cueOnset);
    for eff = {"HIGH_EFFORT", "LOW_EFFORT"}
        mask = effortTypeStr == upper(eff{1}) & isfinite(gripRT_all) & gripRT_all > 0;
        rt = gripRT_all(mask);
        label = strrep(eff{1}, '_EFFORT', '');
        if isempty(rt)
            fprintf('Cue -> threshold (%4s)     : NO DATA\n', label);
        else
            fprintf('Cue -> threshold (%4s)     : mean = %.1f ms | std = %.1f ms | min = %.1f ms | max = %.1f ms | n = %d\n', ...
                label, mean(rt)*1000, std(rt)*1000, min(rt)*1000, max(rt)*1000, numel(rt));
        end
    end
else
    fprintf('Cue -> threshold crossing   : cueOnset column not found in trials\n');
end

% 4. Good job screen -> grip release
%    gate.releaseTrace is recorded by mergedTask_waitAndSampleEffort during
%    prefs.releaseScreenSec (0.75 s) after gateEnd, and stored in
%    data.continuousEffort with phase='release'.
%
%    CLOCK/UNITS: releaseTrace.t_abs is absolute GetSecs; local_append_continuous
%    stores t_task = t_abs - taskStart, so we add taskStart back to recover
%    absolute GetSecs, matching trials.gateEnd (= gate.gateEnd = GetSecs) and the
%    soundOnset / thresholdOnset used in checks 1-3. Difference -> *1000 = ms.
%    Release samples are zero-offset subtracted here so they match thr scale.
%    (NEXT TASK RUN: see ANALYSIS_CHANGES_FOR_NEXT_RUN.md before re-running.)
%    Debounce: subjects hold right AT threshold, so raw noise dips below thr on
%    the first sample. Require a SUSTAINED drop (voltage below thr for
%    RELEASE_DEBOUNCE_SEC) to count as a genuine release.
RELEASE_DEBOUNCE_SEC = 0.10;   % sustained sub-threshold duration = real release

zeroOffset = 0;
if isfield(data, 'calibration') && isstruct(data.calibration) && ...
        isfield(data.calibration, 'zeroOffset') && isfinite(data.calibration.zeroOffset)
    zeroOffset = double(data.calibration.zeroOffset);
end

has_continuous = isfield(data, 'continuousEffort') && ...
    isfield(data.continuousEffort, 't_task') && ~isempty(data.continuousEffort.t_task) && ...
    isfield(data.continuousEffort, 'v') && isfield(data.continuousEffort, 'phase');
has_thr_col = ismember('thresholdRequired', trials.Properties.VariableNames);

if ismember('gateEnd', trials.Properties.VariableNames) && has_continuous && ...
        isfield(data, 'taskStart') && isscalar(data.taskStart) && isfinite(data.taskStart)

    ce_t_abs = double(data.continuousEffort.t_task(:)) + double(data.taskStart);
    ce_v     = double(data.continuousEffort.v(:));
    ce_phase = string(data.continuousEffort.phase(:));

    rel_mask  = ce_phase == "release";
    rel_t_abs = ce_t_abs(rel_mask);
    rel_v     = max(0, ce_v(rel_mask) - zeroOffset);   % eff units (match thr scale)

    releaseDelay  = nan(height(trials), 1);
    voltAtGateEnd = nan(height(trials), 1);

    for i = 1:height(trials)
        t_gate_end = double(trials.gateEnd(i));
        if ~isfinite(t_gate_end), continue; end

        if has_thr_col
            thr_v = double(trials.thresholdRequired(i));
        elseif effortTypeStr(i) == "HIGH_EFFORT"
            thr_v = highThr;
        else
            thr_v = lowThr;
        end
        if ~isfinite(thr_v) || thr_v <= 0, continue; end

        % Voltage at gateEnd (last gate-phase sample at or before gateEnd).
        % effort_voltage/effort_time come from effortLog (already eff units).
        idx_gate = find(effort_time <= t_gate_end, 1, 'last');
        if ~isempty(idx_gate)
            voltAtGateEnd(i) = effort_voltage(idx_gate) / thr_v;
        end

        % (b) Release = first SUSTAINED drop below threshold after gateEnd.
        sel = rel_t_abs > t_gate_end;
        tt  = rel_t_abs(sel);
        vv  = rel_v(sel);
        belowIdx = find(vv < thr_v);
        for bi = belowIdx(:)'
            t_cross = tt(bi);
            win = tt >= t_cross & tt <= (t_cross + RELEASE_DEBOUNCE_SEC);
            % Need real coverage of the debounce window AND all-below.
            if (max(tt(win)) - t_cross) >= 0.5 * RELEASE_DEBOUNCE_SEC && all(vv(win) < thr_v)
                releaseDelay(i) = t_cross - t_gate_end;
                break;
            end
        end
    end

    for eff = {"HIGH_EFFORT", "LOW_EFFORT"}
        mask  = effortTypeStr == upper(eff{1});
        label = strrep(eff{1}, '_EFFORT', '');

        rd = releaseDelay(mask & isfinite(releaseDelay));
        if isempty(rd)
            fprintf('Good job -> release  (%4s)  : NO DATA (check prefs.releaseScreenSec > 0)\n', label);
        else
            fprintf('Good job -> release  (%4s)  : mean = %.1f ms | std = %.1f ms | min = %.1f ms | max = %.1f ms | n = %d\n', ...
                label, mean(rd)*1000, std(rd)*1000, min(rd)*1000, max(rd)*1000, numel(rd));
        end

        vg = voltAtGateEnd(mask & isfinite(voltAtGateEnd));
        if isempty(vg)
            fprintf('Voltage at gateEnd   (%4s)  : NO DATA\n', label);
        else
            fprintf('Voltage at gateEnd   (%4s)  : mean = %.2f x thr | std = %.2f | min = %.2f | max = %.2f | n = %d\n', ...
                label, mean(vg), std(vg), min(vg), max(vg), numel(vg));
        end
    end
else
    fprintf('Good job -> release         : continuousEffort (phase=release) or gateEnd not available\n');
    % Fallback: voltage at gateEnd from effort log
    if ismember('gateEnd', trials.Properties.VariableNames) && has_effort_data
        voltAtGateEnd = nan(height(trials), 1);
        for i = 1:height(trials)
            t_gate_end = double(trials.gateEnd(i));
            if ~isfinite(t_gate_end), continue; end
            idx = find(effort_time <= t_gate_end, 1, 'last');
            if isempty(idx), continue; end
            if has_thr_col
                thr_v = double(trials.thresholdRequired(i));
            elseif effortTypeStr(i) == "HIGH_EFFORT"
                thr_v = highThr;
            else
                thr_v = lowThr;
            end
            if isfinite(thr_v) && thr_v > 0
                voltAtGateEnd(i) = effort_voltage(idx) / thr_v;
            end
        end
        for eff = {"HIGH_EFFORT", "LOW_EFFORT"}
            mask  = effortTypeStr == upper(eff{1}) & isfinite(voltAtGateEnd);
            vg    = voltAtGateEnd(mask);
            label = strrep(eff{1}, '_EFFORT', '');
            if ~isempty(vg)
                fprintf('Voltage at gateEnd   (%4s)  : mean = %.2f x thr | std = %.2f | min = %.2f | max = %.2f | n = %d\n', ...
                    label, mean(vg), std(vg), min(vg), max(vg), numel(vg));
            end
        end
    end
end

% 5. Total grip duration: initial grip onset -> grip released to near-zero.
%    Spans the squeeze ramp, the hold, AND the release screen, so it needs BOTH
%    the gate-window samples (effortLog -- eff units in v1 AND v2) for the onset,
%    and the release-phase samples (continuousEffort) for the drop back to ~0.
%      - Onset    : first gate sample in (cueOnset..gateEnd) above
%                   GRIP_ONSET_FRAC*thr (grip has started; ~1 sample of jitter).
%      - Released : first release sample after gateEnd that falls below
%                   GRIP_RELEASE_FRAC*thr and STAYS there for RELEASE_DEBOUNCE_SEC
%                   -- i.e. the grip has returned close to baseline (eff ~ 0).
%      gripDuration = t_released - t_onset.
%    LIMITATION: the release trace only spans prefs.releaseScreenSec (0.75 s)
%      after gateEnd. If a subject lets go slowly, the drop below
%      GRIP_RELEASE_FRAC*thr is never captured and that trial reports NaN (shown
%      as captured/total in n). If many trials are missing, lengthen the release
%      window (see ANALYSIS_CHANGES_FOR_NEXT_RUN.md).
%    The release branch subtracts zeroOffset to match thr scale (as in check 4).
GRIP_ONSET_FRAC   = 0.20;   % fraction of threshold = grip has started
GRIP_RELEASE_FRAC = 0.20;   % fraction of threshold = grip back near baseline (~0)

if ismember('gateEnd', trials.Properties.VariableNames) && has_continuous && has_effort_data && ...
        isfield(data, 'taskStart') && isscalar(data.taskStart) && isfinite(data.taskStart)

    ce_t_abs5  = double(data.continuousEffort.t_task(:)) + double(data.taskStart);
    ce_v5      = double(data.continuousEffort.v(:));
    ce_phase5  = string(data.continuousEffort.phase(:));

    rel5_mask  = ce_phase5 == "release";
    rel5_t_abs = ce_t_abs5(rel5_mask);
    rel5_v     = max(0, ce_v5(rel5_mask) - zeroOffset);   % eff units (match thr scale)

    gripDuration = nan(height(trials), 1);
    for i = 1:height(trials)
        t_cue      = double(trials.cueOnset(i));
        t_gate_end = double(trials.gateEnd(i));
        if ~isfinite(t_cue) || ~isfinite(t_gate_end), continue; end

        if has_thr_col
            thr_v = double(trials.thresholdRequired(i));
        elseif effortTypeStr(i) == "HIGH_EFFORT"
            thr_v = highThr;
        else
            thr_v = lowThr;
        end
        if ~isfinite(thr_v) || thr_v <= 0, continue; end

        % Onset: first gate-window sample above onset fraction (effortLog, eff units)
        g_sel = effort_time >= t_cue & effort_time <= t_gate_end;
        g_t   = effort_time(g_sel);
        g_v   = effort_voltage(g_sel);
        onsetIdx = find(g_v > GRIP_ONSET_FRAC * thr_v, 1, 'first');
        if isempty(onsetIdx), continue; end
        t_onset = g_t(onsetIdx);

        % Released: first SUSTAINED drop below release fraction after gateEnd
        r_sel = rel5_t_abs > t_gate_end;
        rt    = rel5_t_abs(r_sel);
        rv    = rel5_v(r_sel);
        belowIdx = find(rv < GRIP_RELEASE_FRAC * thr_v);
        for bi = belowIdx(:)'
            t_cross = rt(bi);
            win = rt >= t_cross & rt <= (t_cross + RELEASE_DEBOUNCE_SEC);
            if (max(rt(win)) - t_cross) >= 0.5 * RELEASE_DEBOUNCE_SEC && all(rv(win) < GRIP_RELEASE_FRAC * thr_v)
                gripDuration(i) = t_cross - t_onset;
                break;
            end
        end
    end

    for eff = {"HIGH_EFFORT", "LOW_EFFORT"}
        mask  = effortTypeStr == upper(eff{1});
        label = strrep(eff{1}, '_EFFORT', '');
        gd    = gripDuration(mask & isfinite(gripDuration));
        nTot  = sum(mask & isfinite(double(trials.gateEnd)));
        if isempty(gd)
            fprintf('Total grip time      (%4s)  : NO DATA (release to ~0 not captured within releaseScreenSec)\n', label);
        else
            fprintf('Total grip time      (%4s)  : mean = %.0f ms | std = %.0f ms | min = %.0f ms | max = %.0f ms | n = %d/%d trials captured\n', ...
                label, mean(gd)*1000, std(gd)*1000, min(gd)*1000, max(gd)*1000, numel(gd), nTot);
        end
    end
else
    fprintf('Total grip time             : continuousEffort/effortLog or gateEnd not available\n');
end

fprintf('===========================\n\n');

%% Estimate squeeze onset for effort trials (used for Figure 2 and safe window)
% NOTE: effort log is sampled at ~27 Hz (one sample every ~37 ms).
% squeezeOnsetEstimate is the first sample above 20% threshold between cueOnset
% and thresholdOnset. It can be up to ~37 ms earlier than thresholdOnset.
% When no earlier sample is found it falls back to thresholdOnset.
% Treat squeezeOnsetEstimate as having ~37 ms temporal uncertainty.
effort_sample_interval_sec = NaN;
if has_effort_data && numel(effort_time) > 1
    effort_sample_interval_sec = median(diff(effort_time), 'omitnan');
    fprintf('Effort sampling interval: %.1f ms (%.1f Hz) -- squeeze onset uncertainty: up to %.0f ms\n\n', ...
        effort_sample_interval_sec*1000, 1/effort_sample_interval_sec, effort_sample_interval_sec*1000);
end

trials.squeezeOnsetEstimate = nan(height(trials),1);
for i = 1:height(trials)
    t_threshold = double(trials.thresholdOnset(i));
    t_cue = double(trials.cueOnset(i));
    if ~isfinite(t_threshold) || ~isfinite(t_cue)
        continue;
    end

    % default fallback
    t_squeeze_onset = t_threshold;

    if has_effort_data
        idx_trial_effort = find(effort_time >= t_cue & effort_time <= t_threshold);
        if ~isempty(idx_trial_effort)
            trial_effort = effort_voltage(idx_trial_effort);
            trial_effort_time = effort_time(idx_trial_effort);

            if effortTypeStr(i) == "HIGH_EFFORT"
                baseline_threshold = highThr * 0.2;
            else
                baseline_threshold = lowThr * 0.2;
            end

            squeeze_start_idx = find(trial_effort > baseline_threshold, 1, 'first');
            if ~isempty(squeeze_start_idx)
                t_squeeze_onset = trial_effort_time(squeeze_start_idx);
            end
        end
    end

    trials.squeezeOnsetEstimate(i) = t_squeeze_onset;
end

%% Safe post-event windows to reduce overlap with next cue
% Figure 1: threshold-aligned (for NO_EFFORT use pseudo-threshold)
thresholdRef = double(trials.thresholdOnset);
thresholdLagToNextCue = double(trials.nextCueOnset) - thresholdRef;
thresholdLagToNextCue = thresholdLagToNextCue(isfinite(thresholdLagToNextCue) & thresholdLagToNextCue > 0);

squeezeLagToNextCue = double(trials.nextCueOnset) - double(trials.squeezeOnsetEstimate);
squeezeLagToNextCue = squeezeLagToNextCue(isfinite(squeezeLagToNextCue) & squeezeLagToNextCue > 0);

if isempty(thresholdLagToNextCue)
    POST_THRESHOLD_TIME = 2.50;
    strictThresholdSafe = NaN;
    p5ThresholdSafe = NaN;
else
    strictThresholdSafe = min(thresholdLagToNextCue) - WINDOW_MARGIN_SEC;
    p5ThresholdSafe = prctile(thresholdLagToNextCue, 5) - WINDOW_MARGIN_SEC;
    POST_THRESHOLD_TIME = min(MAX_POST_THRESHOLD_SEC, max(MIN_POST_SEC, p5ThresholdSafe));
end

if isempty(squeezeLagToNextCue)
    POST_SQUEEZE_TIME = 2.00;
    strictSqueezeSafe = NaN;
    p5SqueezeSafe = NaN;
else
    strictSqueezeSafe = min(squeezeLagToNextCue) - WINDOW_MARGIN_SEC;
    p5SqueezeSafe = prctile(squeezeLagToNextCue, 5) - WINDOW_MARGIN_SEC;
    POST_SQUEEZE_TIME = min(MAX_POST_SQUEEZE_SEC, max(MIN_POST_SEC, p5SqueezeSafe));
end

fprintf('\n=== SAFE WINDOW SUMMARY ===\n');
fprintf('Threshold-aligned: strict min safe = %.3f s | 5th%% safe = %.3f s | using %.3f s\n', ...
    strictThresholdSafe, p5ThresholdSafe, POST_THRESHOLD_TIME);
fprintf('Squeeze-aligned:   strict min safe = %.3f s | 5th%% safe = %.3f s | using %.3f s\n\n', ...
    strictSqueezeSafe, p5SqueezeSafe, POST_SQUEEZE_TIME);

%% Time axes
threshold_axis_ms = -PRE_EVENT_TIME * 1000 : 1 : POST_THRESHOLD_TIME * 1000;
threshold_axis_sec = threshold_axis_ms / 1000;

squeeze_axis_ms = -PRE_EVENT_TIME * 1000 : 1 : POST_SQUEEZE_TIME * 1000;
squeeze_axis_sec = squeeze_axis_ms / 1000;

%% Split trials
high_trials = trials(effortTypeStr == "HIGH_EFFORT", :);
low_trials  = trials(effortTypeStr == "LOW_EFFORT", :);

%% Align pupil and effort data
high_pupil_threshold_aligned = [];
low_pupil_threshold_aligned = [];

high_pupil_squeeze_aligned = [];
low_pupil_squeeze_aligned = [];
high_effort_aligned = [];
low_effort_aligned = [];

% HIGH effort
for i = 1:height(high_trials)
    t_threshold = double(high_trials.thresholdOnset(i));
    t_sound = double(high_trials.soundOnset(i));
    t_squeeze = double(high_trials.squeezeOnsetEstimate(i));
    t_cue = double(high_trials.cueOnset(i));

    % Baseline: mean pupil across full fixation cross (2 s before EFFORT_CUE flip).
    % Window is BASELINE_WINDOW_SEC relative to cueOnset (EFFORT_CUE trigger 51-59).
    bl_mean = NaN;
    if BASELINE_CORRECT && isfinite(t_cue)
        bl_idx = find(pupil_time >= t_cue + BASELINE_WINDOW_SEC(1) & pupil_time <= t_cue + BASELINE_WINDOW_SEC(2));
        if ~isempty(bl_idx)
            bl_mean = mean(pupil_diameter(bl_idx), 'omitnan');
        end
    end

    if isfinite(t_threshold) && isfinite(t_sound)
        idx_thr = find(pupil_time >= (t_threshold - PRE_EVENT_TIME - 1) & pupil_time <= (t_threshold + POST_THRESHOLD_TIME + 1));
        if ~isempty(idx_thr)
            pupil_trial = pupil_diameter(idx_thr);
            time_trial = pupil_time(idx_thr) - t_threshold;
            pupil_interp = interp1(time_trial, pupil_trial, threshold_axis_sec, 'linear', NaN);
            if BASELINE_CORRECT && isfinite(bl_mean)
                pupil_interp = pupil_interp - bl_mean;
            end
            high_pupil_threshold_aligned = [high_pupil_threshold_aligned; pupil_interp]; %#ok<AGROW>
        end
    end

    if isfinite(t_squeeze)
        idx_sq = find(pupil_time >= (t_squeeze - PRE_EVENT_TIME - 1) & pupil_time <= (t_squeeze + POST_SQUEEZE_TIME + 1));
        if ~isempty(idx_sq)
            pupil_trial = pupil_diameter(idx_sq);
            time_trial = pupil_time(idx_sq) - t_squeeze;
            pupil_interp = interp1(time_trial, pupil_trial, squeeze_axis_sec, 'linear', NaN);
            if BASELINE_CORRECT && isfinite(bl_mean)
                pupil_interp = pupil_interp - bl_mean;
            end
            high_pupil_squeeze_aligned = [high_pupil_squeeze_aligned; pupil_interp]; %#ok<AGROW>
        end

        if has_effort_data
            idx_eff = find(effort_time >= (t_squeeze - PRE_EVENT_TIME - 1) & effort_time <= (t_squeeze + POST_SQUEEZE_TIME + 1));
            if ~isempty(idx_eff)
                effort_trial = effort_voltage(idx_eff);
                time_effort = effort_time(idx_eff) - t_squeeze;
                effort_interp = interp1(time_effort, effort_trial, squeeze_axis_sec, 'linear', NaN);
                high_effort_aligned = [high_effort_aligned; effort_interp]; %#ok<AGROW>
            end
        end
    end
end

% LOW effort
for i = 1:height(low_trials)
    t_threshold = double(low_trials.thresholdOnset(i));
    t_sound = double(low_trials.soundOnset(i));
    t_squeeze = double(low_trials.squeezeOnsetEstimate(i));
    t_cue = double(low_trials.cueOnset(i));

    bl_mean = NaN;
    if BASELINE_CORRECT && isfinite(t_cue)
        bl_idx = find(pupil_time >= t_cue + BASELINE_WINDOW_SEC(1) & pupil_time <= t_cue + BASELINE_WINDOW_SEC(2));
        if ~isempty(bl_idx)
            bl_mean = mean(pupil_diameter(bl_idx), 'omitnan');
        end
    end

    if isfinite(t_threshold) && isfinite(t_sound)
        idx_thr = find(pupil_time >= (t_threshold - PRE_EVENT_TIME - 1) & pupil_time <= (t_threshold + POST_THRESHOLD_TIME + 1));
        if ~isempty(idx_thr)
            pupil_trial = pupil_diameter(idx_thr);
            time_trial = pupil_time(idx_thr) - t_threshold;
            pupil_interp = interp1(time_trial, pupil_trial, threshold_axis_sec, 'linear', NaN);
            if BASELINE_CORRECT && isfinite(bl_mean)
                pupil_interp = pupil_interp - bl_mean;
            end
            low_pupil_threshold_aligned = [low_pupil_threshold_aligned; pupil_interp]; %#ok<AGROW>
        end
    end

    if isfinite(t_squeeze)
        idx_sq = find(pupil_time >= (t_squeeze - PRE_EVENT_TIME - 1) & pupil_time <= (t_squeeze + POST_SQUEEZE_TIME + 1));
        if ~isempty(idx_sq)
            pupil_trial = pupil_diameter(idx_sq);
            time_trial = pupil_time(idx_sq) - t_squeeze;
            pupil_interp = interp1(time_trial, pupil_trial, squeeze_axis_sec, 'linear', NaN);
            if BASELINE_CORRECT && isfinite(bl_mean)
                pupil_interp = pupil_interp - bl_mean;
            end
            low_pupil_squeeze_aligned = [low_pupil_squeeze_aligned; pupil_interp]; %#ok<AGROW>
        end

        if has_effort_data
            idx_eff = find(effort_time >= (t_squeeze - PRE_EVENT_TIME - 1) & effort_time <= (t_squeeze + POST_SQUEEZE_TIME + 1));
            if ~isempty(idx_eff)
                effort_trial = effort_voltage(idx_eff);
                time_effort = effort_time(idx_eff) - t_squeeze;
                effort_interp = interp1(time_effort, effort_trial, squeeze_axis_sec, 'linear', NaN);
                low_effort_aligned = [low_effort_aligned; effort_interp]; %#ok<AGROW>
            end
        end
    end
end

fprintf('Included trials:\n');
fprintf('  HIGH threshold-aligned: %d/%d\n', size(high_pupil_threshold_aligned,1), height(high_trials));
fprintf('  LOW threshold-aligned:  %d/%d\n', size(low_pupil_threshold_aligned,1), height(low_trials));
fprintf('  HIGH squeeze-aligned:   %d/%d\n', size(high_pupil_squeeze_aligned,1), height(high_trials));
fprintf('  LOW squeeze-aligned:    %d/%d\n\n', size(low_pupil_squeeze_aligned,1), height(low_trials));

%% Means and SEMs
high_pupil_thr_mean = mean(high_pupil_threshold_aligned, 1, 'omitnan');
high_pupil_thr_sem  = std(high_pupil_threshold_aligned, 0, 1, 'omitnan') / sqrt(max(1,size(high_pupil_threshold_aligned,1)));
low_pupil_thr_mean  = mean(low_pupil_threshold_aligned, 1, 'omitnan');
low_pupil_thr_sem   = std(low_pupil_threshold_aligned, 0, 1, 'omitnan') / sqrt(max(1,size(low_pupil_threshold_aligned,1)));
high_pupil_sq_mean = mean(high_pupil_squeeze_aligned, 1, 'omitnan');
high_pupil_sq_sem  = std(high_pupil_squeeze_aligned, 0, 1, 'omitnan') / sqrt(max(1,size(high_pupil_squeeze_aligned,1)));
low_pupil_sq_mean  = mean(low_pupil_squeeze_aligned, 1, 'omitnan');
low_pupil_sq_sem   = std(low_pupil_squeeze_aligned, 0, 1, 'omitnan') / sqrt(max(1,size(low_pupil_squeeze_aligned,1)));

if has_effort_data && ~isempty(high_effort_aligned)
    % Fill NaN (outside each trial's recorded grip window) with 0. effort_voltage
    % is zero-offset subtracted, so 0 = no force: before squeeze onset and after
    % gateEnd the subject is at rest, so 0 is the correct rest value. This lets
    % the averaged trace show the full ramp -> hold -> drop-back-to-zero shape.
    high_effort_filled = high_effort_aligned;
    high_effort_filled(isnan(high_effort_filled)) = 0;
    low_effort_filled = low_effort_aligned;
    low_effort_filled(isnan(low_effort_filled)) = 0;

    high_effort_mean = mean(high_effort_filled, 1) * 1000;
    high_effort_sem  = std(high_effort_filled, 0, 1) / sqrt(size(high_effort_filled,1)) * 1000;
    low_effort_mean  = mean(low_effort_filled, 1) * 1000;
    low_effort_sem   = std(low_effort_filled, 0, 1) / sqrt(size(low_effort_filled,1)) * 1000;
end

%% Figure 1: threshold-aligned pupil
outFile = fullfile(figureDir, 'threshold_aligned_pupil.png');
color_high = [0.3, 0.5, 0.3];
color_low = [0.2, 0.3, 0.5];
color_no = [0.7, 0.2, 0.2];

figure('Position', [100 100 1200 500]);
hold on;
H_high = shadedErrorBar(threshold_axis_ms, high_pupil_thr_mean, high_pupil_thr_sem, ...
    {'-', 'Color', color_high, 'LineWidth', 2}, 0);
H_low = shadedErrorBar(threshold_axis_ms, low_pupil_thr_mean, low_pupil_thr_sem, ...
    {'-', 'Color', color_low, 'LineWidth', 2}, 0);

xl1 = xline(0, '--k', 'Threshold', 'LineWidth', 1.5, 'LabelVerticalAlignment', 'bottom', 'FontSize', 14); xl1.HandleVisibility = 'off';
avg_sound_time_ms = avg_threshold_to_sound_sec * 1000;
xl2 = xline(avg_sound_time_ms, '--', 'Sound', 'LineWidth', 1.5, 'Color', [0.4 0.4 0.4], 'LabelVerticalAlignment', 'bottom', 'FontSize', 14); xl2.HandleVisibility = 'off';

xlabel('Time from Threshold (ms)', 'FontSize', 22);
ylabel('Pupil Area', 'FontSize', 22);
title('Pupil Response Relative to Threshold', 'FontSize', 26);
legend([H_high.mainLine, H_low.mainLine], {'HIGH','LOW'}, 'Location', 'best', 'FontSize', 18);
xlim([min(threshold_axis_ms), max(threshold_axis_ms)]);
set(gca, 'FontSize', 20, 'LineWidth', 1.5);
grid on;
hold off;

saveas(gcf, outFile);

%% Figure 2: squeeze-aligned pupil + effort (NO_EFFORT excluded)

outFile = fullfile(figureDir, 'squeeze_aligned_pupil.png');
figure('Position', [100 100 1200 800]);

subplot(2,1,1);
hold on;
H_sq_high = shadedErrorBar(squeeze_axis_ms, high_pupil_sq_mean, high_pupil_sq_sem, ...
    {'-', 'Color', color_high, 'LineWidth', 2}, 0);
H_sq_low = shadedErrorBar(squeeze_axis_ms, low_pupil_sq_mean, low_pupil_sq_sem, ...
    {'-', 'Color', color_low, 'LineWidth', 2}, 0);
xl_sq = xline(0, '--k', 'LineWidth', 1.5); xl_sq.HandleVisibility = 'off';
ylabel('Pupil Diameter', 'FontSize', 22);
title(sprintf('Pupil Response During Effort'), 'FontSize', 26);
legend([H_sq_high.mainLine, H_sq_low.mainLine], {'HIGH','LOW'}, 'Location','best','FontSize',18);
xlim([min(squeeze_axis_ms), max(squeeze_axis_ms)]);
grid on;
set(gca, 'FontSize', 20, 'LineWidth', 1.5);
hold off;

subplot(2,1,2);
hold on;
if has_effort_data && exist('high_effort_mean', 'var')
    shadedErrorBar(squeeze_axis_ms, high_effort_mean, high_effort_sem, ...
        {'-', 'Color', color_high, 'LineWidth', 2}, 0);
    shadedErrorBar(squeeze_axis_ms, low_effort_mean, low_effort_sem, ...
        {'-', 'Color', color_low, 'LineWidth', 2}, 0);
    if ~isnan(highThr)
        yline(highThr * 1000, '--', 'HIGH Threshold', 'Color', color_high, 'LineWidth', 1.5, 'FontSize', 14);
    end
    if ~isnan(lowThr)
        yline(lowThr * 1000, '--', 'LOW Threshold', 'Color', color_low, 'LineWidth', 1.5, 'FontSize', 14);
    end
else
    if ~isnan(highThr)
        yline(highThr * 1000, '--', 'HIGH Threshold', 'Color', color_high, 'LineWidth', 1.5, 'FontSize', 14);
    end
    if ~isnan(lowThr)
        yline(lowThr * 1000, '--', 'LOW Threshold', 'Color', color_low, 'LineWidth', 1.5, 'FontSize', 14);
    end
    text(0, mean([highThr, lowThr], 'omitnan') * 500, 'Effort data not available', ...
        'FontSize', 16, 'HorizontalAlignment', 'center');
end
xline(0, '--k', 'Squeeze Onset', 'LineWidth', 1.5, 'FontSize', 16);
xlabel('Time from Squeeze Onset (ms)', 'FontSize', 22);
ylabel('Grip Force (mV)', 'FontSize', 22);
title('Handgrip Effort Level', 'FontSize', 26);
xlim([min(squeeze_axis_ms), max(squeeze_axis_ms)]);
if has_effort_data && exist('high_effort_mean', 'var')
    max_force = max([max(high_effort_mean), max(low_effort_mean)], [], 'omitnan');
    ylim([min(-2, min([min(high_effort_mean), min(low_effort_mean)])), max_force * 1.1]);
end
grid on;
set(gca, 'FontSize', 20, 'LineWidth', 1.5);
hold off;

saveas(gcf, outFile);


%% Figure 3: Cue-aligned pupil (anticipatory window, 0 to end of cue screen)
% Exclude trials where subject accidentally gripped during the cue period
% (grip should be ~0 before the effort gate opens).
% Default matches current task setting: effortCueDisplaySec = 1.0 s.
CUE_DISPLAY_SEC = 1.0;
if isfield(data, 'prefs') && isfield(data.prefs, 'effortCueDisplaySec')
    CUE_DISPLAY_SEC = data.prefs.effortCueDisplaySec;
end
cue_axis_ms  = -PRE_EVENT_TIME*1000 : 1 : CUE_DISPLAY_SEC*1000;
cue_axis_sec = cue_axis_ms / 1000;

% Accidental grip threshold: 15% of lowThr, or small absolute fallback
if ~isnan(lowThr)
    GRIP_ACCIDENTAL_THR = lowThr * 0.15;
else
    GRIP_ACCIDENTAL_THR = 0.001;
end

high_pupil_cue_aligned = [];
low_pupil_cue_aligned  = [];
n_grip_excluded = 0;

for c = 1:2
    switch c; case 1; t_sub = high_trials; case 2; t_sub = low_trials; end
    mat = [];
    for i = 1:height(t_sub)
        t_cue = double(t_sub.cueOnset(i));
        if ~isfinite(t_cue), continue; end

        % Exclude if accidental grip during cue window
        if has_effort_data
            gi = effort_time >= t_cue & effort_time <= (t_cue + CUE_DISPLAY_SEC);
            if any(gi) && max(effort_voltage(gi)) > GRIP_ACCIDENTAL_THR
                n_grip_excluded = n_grip_excluded + 1;
                continue;
            end
        end

        bl_mean = NaN;
        if BASELINE_CORRECT
            bl_idx = pupil_time >= t_cue + BASELINE_WINDOW_SEC(1) & pupil_time <= t_cue + BASELINE_WINDOW_SEC(2);
            if any(bl_idx), bl_mean = mean(pupil_diameter(bl_idx), 'omitnan'); end
        end

        idx = find(pupil_time >= (t_cue - PRE_EVENT_TIME - 1) & pupil_time <= (t_cue + CUE_DISPLAY_SEC + 1));
        if isempty(idx), continue; end
        row = interp1(pupil_time(idx) - t_cue, pupil_diameter(idx), cue_axis_sec, 'linear', NaN);
        if BASELINE_CORRECT && isfinite(bl_mean), row = row - bl_mean; end
        mat = [mat; row]; %#ok<AGROW>
    end
    switch c; case 1; high_pupil_cue_aligned = mat; case 2; low_pupil_cue_aligned = mat; end
end

fprintf('Cue-aligned: %d trials excluded for accidental grip (threshold = %.4f V)\n', n_grip_excluded, GRIP_ACCIDENTAL_THR);
fprintf('  HIGH: %d  LOW: %d\n\n', size(high_pupil_cue_aligned,1), size(low_pupil_cue_aligned,1));

outFile = fullfile(figureDir, 'cue_aligned_pupil.png');
figure('Position', [100 100 900 500]);
hold on;
Hc_high = shadedErrorBar(cue_axis_ms, mean(high_pupil_cue_aligned,1,'omitnan'), ...
    std(high_pupil_cue_aligned,0,1,'omitnan')/sqrt(max(1,size(high_pupil_cue_aligned,1))), ...
    {'-','Color',color_high,'LineWidth',2}, 0);
Hc_low = shadedErrorBar(cue_axis_ms, mean(low_pupil_cue_aligned,1,'omitnan'), ...
    std(low_pupil_cue_aligned,0,1,'omitnan')/sqrt(max(1,size(low_pupil_cue_aligned,1))), ...
    {'-','Color',color_low,'LineWidth',2}, 0);
xl_cue = xline(0, '--k', 'Cue', 'LineWidth', 1.5, 'LabelVerticalAlignment', 'bottom', 'FontSize', 14);
xl_cue.HandleVisibility = 'off';
xlabel('Time from Effort Cue (ms)', 'FontSize', 22);
ylabel('Pupil Area', 'FontSize', 22);
title('Pupil During Anticipatory Window', 'FontSize', 26);
legend([Hc_high.mainLine, Hc_low.mainLine], {'HIGH','LOW'}, 'Location','best','FontSize',18);
xlim([min(cue_axis_ms), max(cue_axis_ms)]);
set(gca, 'FontSize', 20, 'LineWidth', 1.5); grid on; hold off;
saveas(gcf, outFile);


%% Figure 4: Sound-aligned pupil (EyeLink-corrected timestamps)
% pupil_time is already on the task clock (EyeLink time + CLOCK_OFFSET_SEC),
% so aligning to trials.soundOnset (task clock) gives EyeLink-precision alignment
% and avoids per-trial jitter between the two clocks.
PRE_SOUND_SEC  = 0.5;
POST_SOUND_SEC = 2.0;
sound_axis_ms  = -PRE_SOUND_SEC*1000 : 1 : POST_SOUND_SEC*1000;
sound_axis_sec = sound_axis_ms / 1000;

high_pupil_sound_aligned = [];
low_pupil_sound_aligned  = [];

for c = 1:2
    switch c; case 1; t_sub = high_trials; case 2; t_sub = low_trials; end
    mat = [];
    for i = 1:height(t_sub)
        t_sound = double(t_sub.soundOnset(i));
        t_cue   = double(t_sub.cueOnset(i));
        if ~isfinite(t_sound), continue; end

        bl_mean = NaN;
        if BASELINE_CORRECT && isfinite(t_cue)
            bl_idx = pupil_time >= t_cue + BASELINE_WINDOW_SEC(1) & pupil_time <= t_cue + BASELINE_WINDOW_SEC(2);
            if any(bl_idx), bl_mean = mean(pupil_diameter(bl_idx), 'omitnan'); end
        end

        idx = find(pupil_time >= (t_sound - PRE_SOUND_SEC - 1) & pupil_time <= (t_sound + POST_SOUND_SEC + 1));
        if isempty(idx), continue; end
        row = interp1(pupil_time(idx) - t_sound, pupil_diameter(idx), sound_axis_sec, 'linear', NaN);
        if BASELINE_CORRECT && isfinite(bl_mean), row = row - bl_mean; end
        mat = [mat; row]; %#ok<AGROW>
    end
    switch c; case 1; high_pupil_sound_aligned = mat; case 2; low_pupil_sound_aligned = mat; end
end

fprintf('Sound-aligned trials: HIGH=%d  LOW=%d\n\n', ...
    size(high_pupil_sound_aligned,1), size(low_pupil_sound_aligned,1));

outFile = fullfile(figureDir, 'sound_aligned_pupil.png');
figure('Position', [100 100 900 500]);
hold on;
Hs_high = shadedErrorBar(sound_axis_ms, mean(high_pupil_sound_aligned,1,'omitnan'), ...
    std(high_pupil_sound_aligned,0,1,'omitnan')/sqrt(max(1,size(high_pupil_sound_aligned,1))), ...
    {'-','Color',color_high,'LineWidth',2}, 0);
Hs_low = shadedErrorBar(sound_axis_ms, mean(low_pupil_sound_aligned,1,'omitnan'), ...
    std(low_pupil_sound_aligned,0,1,'omitnan')/sqrt(max(1,size(low_pupil_sound_aligned,1))), ...
    {'-','Color',color_low,'LineWidth',2}, 0);
xl_snd = xline(0, '--k', 'Sound', 'LineWidth', 1.5, 'LabelVerticalAlignment', 'bottom', 'FontSize', 14);
xl_snd.HandleVisibility = 'off';
xlabel('Time from Sound Onset (ms)', 'FontSize', 22);
ylabel('Pupil Area', 'FontSize', 22);
title('Pupil Response to Sound', 'FontSize', 26);
legend([Hs_high.mainLine, Hs_low.mainLine], {'HIGH','LOW'}, 'Location','best','FontSize',18);
xlim([min(sound_axis_ms), max(sound_axis_ms)]);
set(gca, 'FontSize', 20, 'LineWidth', 1.5); grid on; hold off;
saveas(gcf, outFile);


%% Figure 5: Localization response-aligned pupil
PRE_RESP_SEC  = 1.0;
POST_RESP_SEC = 1.0;
resp_axis_ms  = -PRE_RESP_SEC*1000 : 1 : POST_RESP_SEC*1000;
resp_axis_sec = resp_axis_ms / 1000;

high_pupil_resp_aligned = [];
low_pupil_resp_aligned  = [];

for c = 1:2
    switch c; case 1; t_sub = high_trials; case 2; t_sub = low_trials; end
    mat = [];
    for i = 1:height(t_sub)
        t_click = double(t_sub.localizationClickTime(i));
        t_cue   = double(t_sub.cueOnset(i));
        if ~isfinite(t_click), continue; end

        bl_mean = NaN;
        if BASELINE_CORRECT && isfinite(t_cue)
            bl_idx = pupil_time >= t_cue + BASELINE_WINDOW_SEC(1) & pupil_time <= t_cue + BASELINE_WINDOW_SEC(2);
            if any(bl_idx), bl_mean = mean(pupil_diameter(bl_idx), 'omitnan'); end
        end

        idx = find(pupil_time >= (t_click - PRE_RESP_SEC - 1) & pupil_time <= (t_click + POST_RESP_SEC + 1));
        if isempty(idx), continue; end
        row = interp1(pupil_time(idx) - t_click, pupil_diameter(idx), resp_axis_sec, 'linear', NaN);
        if BASELINE_CORRECT && isfinite(bl_mean), row = row - bl_mean; end
        mat = [mat; row]; %#ok<AGROW>
    end
    switch c; case 1; high_pupil_resp_aligned = mat; case 2; low_pupil_resp_aligned = mat; end
end

fprintf('Localization-click-aligned trials: HIGH=%d  LOW=%d\n\n', ...
    size(high_pupil_resp_aligned,1), size(low_pupil_resp_aligned,1));

outFile = fullfile(figureDir, 'localization_click_aligned_pupil.png');
figure('Position', [100 100 900 500]);
hold on;
Hr_high = shadedErrorBar(resp_axis_ms, mean(high_pupil_resp_aligned,1,'omitnan'), ...
    std(high_pupil_resp_aligned,0,1,'omitnan')/sqrt(max(1,size(high_pupil_resp_aligned,1))), ...
    {'-','Color',color_high,'LineWidth',2}, 0);
Hr_low = shadedErrorBar(resp_axis_ms, mean(low_pupil_resp_aligned,1,'omitnan'), ...
    std(low_pupil_resp_aligned,0,1,'omitnan')/sqrt(max(1,size(low_pupil_resp_aligned,1))), ...
    {'-','Color',color_low,'LineWidth',2}, 0);
xl_r = xline(0, '--k', 'Report', 'LineWidth', 1.5, 'LabelVerticalAlignment', 'bottom', 'FontSize', 14);
xl_r.HandleVisibility = 'off';
xlabel('Time from Localization Click (ms)', 'FontSize', 22);
ylabel('Pupil Area', 'FontSize', 22);
title('Pupil Around Localization Report', 'FontSize', 26);
legend([Hr_high.mainLine, Hr_low.mainLine], {'HIGH','LOW'}, 'Location','best','FontSize',18);
xlim([min(resp_axis_ms), max(resp_axis_ms)]);
set(gca, 'FontSize', 20, 'LineWidth', 1.5); grid on; hold off;
saveas(gcf, outFile);


%% Figure 6: Prediction click-aligned pupil
high_pupil_pred_aligned = [];
low_pupil_pred_aligned  = [];

for c = 1:2
    switch c; case 1; t_sub = high_trials; case 2; t_sub = low_trials; end
    mat = [];
    for i = 1:height(t_sub)
        % Only include trials where a prediction was actually made
        if ismember('predictionMade', t_sub.Properties.VariableNames) && ~logical(t_sub.predictionMade(i))
            continue;
        end
        t_pred = double(t_sub.predictionClickTime(i));
        t_cue  = double(t_sub.cueOnset(i));
        if ~isfinite(t_pred), continue; end

        bl_mean = NaN;
        if BASELINE_CORRECT && isfinite(t_cue)
            bl_idx = pupil_time >= t_cue + BASELINE_WINDOW_SEC(1) & pupil_time <= t_cue + BASELINE_WINDOW_SEC(2);
            if any(bl_idx), bl_mean = mean(pupil_diameter(bl_idx), 'omitnan'); end
        end

        idx = find(pupil_time >= (t_pred - PRE_RESP_SEC - 1) & pupil_time <= (t_pred + POST_RESP_SEC + 1));
        if isempty(idx), continue; end
        row = interp1(pupil_time(idx) - t_pred, pupil_diameter(idx), resp_axis_sec, 'linear', NaN);
        if BASELINE_CORRECT && isfinite(bl_mean), row = row - bl_mean; end
        mat = [mat; row]; %#ok<AGROW>
    end
    switch c; case 1; high_pupil_pred_aligned = mat; case 2; low_pupil_pred_aligned = mat; end
end

fprintf('Prediction-click-aligned trials: HIGH=%d  LOW=%d\n\n', ...
    size(high_pupil_pred_aligned,1), size(low_pupil_pred_aligned,1));

outFile = fullfile(figureDir, 'prediction_click_aligned_pupil.png');
figure('Position', [100 100 900 500]);
hold on;
Hp_high = shadedErrorBar(resp_axis_ms, mean(high_pupil_pred_aligned,1,'omitnan'), ...
    std(high_pupil_pred_aligned,0,1,'omitnan')/sqrt(max(1,size(high_pupil_pred_aligned,1))), ...
    {'-','Color',color_high,'LineWidth',2}, 0);
Hp_low = shadedErrorBar(resp_axis_ms, mean(low_pupil_pred_aligned,1,'omitnan'), ...
    std(low_pupil_pred_aligned,0,1,'omitnan')/sqrt(max(1,size(low_pupil_pred_aligned,1))), ...
    {'-','Color',color_low,'LineWidth',2}, 0);
xl_p = xline(0, '--k', 'Prediction', 'LineWidth', 1.5, 'LabelVerticalAlignment', 'bottom', 'FontSize', 14);
xl_p.HandleVisibility = 'off';
xlabel('Time from Prediction Click (ms)', 'FontSize', 22);
ylabel('Pupil Area', 'FontSize', 22);
title('Pupil Around Prediction Report', 'FontSize', 26);
legend([Hp_high.mainLine, Hp_low.mainLine], {'HIGH','LOW'}, 'Location','best','FontSize',18);
xlim([min(resp_axis_ms), max(resp_axis_ms)]);
set(gca, 'FontSize', 20, 'LineWidth', 1.5); grid on; hold off;
saveas(gcf, outFile);

%% Figure 7: continuous pupil with effort intervals shaded (single-session only)
% Raw (un-baselined) pupil across the whole session on a total-task-time x-axis.
% Each successful trial's squeeze window (squeezeOnsetEstimate -> gateEnd) is
% shaded by effort condition (same HIGH/LOW colors as the other figures), with a
% dashed line marking the threshold crossing. The figure is wide and saved as
% .fig too, so it can be zoomed to read the per-trial labels.
%
% Single-session only: in 'both' mode the two sessions are separate GetSecs
% epochs and cannot share one continuous time axis (and the effort log is
% session-1-only). Run with session '1' or '2' to generate it.
if strcmpi(session, 'both')
    fprintf(['Figure 7 (continuous pupil + effort) is single-session only; ' ...
        'skipped for session=both.\n  Run analyze_pupil_handgrip(paths, ''1'') ' ...
        'or ''2'' to generate it.\n']);
elseif isempty(pupil_time)
    fprintf('Figure 7 skipped: no pupil samples loaded.\n');
else
    % Re-base time so x = 0 is task start. pupil_time and all trial timestamps
    % are absolute GetSecs; data.taskStart (also GetSecs) is the common zero.
    if isfield(data, 'taskStart') && isscalar(data.taskStart) && isfinite(data.taskStart)
        t0 = double(data.taskStart);
    else
        t0 = min(pupil_time);
    end
    pt = pupil_time - t0;        % seconds from task start
    pd = pupil_diameter;        % raw, un-baselined

    % Pupil y-range (finite samples only) for placing patches and labels.
    finitePd = pd(isfinite(pd));
    if isempty(finitePd)
        yLo = 0; yHi = 1;
    else
        yLo = min(finitePd); yHi = max(finitePd);
        pad = 0.08 * (yHi - yLo + eps);
        yLo = yLo - pad; yHi = yHi + pad;
    end
    labelY = yHi - 0.03 * (yHi - yLo);   % near top of axis for trial labels

    figure('Position', [50 100 3000 600]);
    hold on;

    hasSub  = ismember('effortSubblockIndex', trials.Properties.VariableNames);
    hasTrlN = ismember('plannedSoundTrialIndex', trials.Properties.VariableNames);

    % --- Background effort patches + threshold lines + per-trial labels ---
    for i = 1:height(trials)
        tS = double(trials.squeezeOnsetEstimate(i)) - t0;
        tE = double(trials.gateEnd(i)) - t0;
        if ~isfinite(tS) || ~isfinite(tE) || tE <= tS, continue; end

        if effortTypeStr(i) == "HIGH_EFFORT"
            fc = color_high;
        elseif effortTypeStr(i) == "LOW_EFFORT"
            fc = color_low;
        else
            continue;
        end

        patch([tS tE tE tS], [yLo yLo yHi yHi], fc, ...
            'FaceAlpha', 0.20, 'EdgeColor', 'none', 'HandleVisibility', 'off');

        % Dashed line at threshold crossing for this trial
        tThr = double(trials.thresholdOnset(i)) - t0;
        if isfinite(tThr)
            plot([tThr tThr], [yLo yHi], '--', 'Color', [0.35 0.35 0.35], ...
                'LineWidth', 0.75, 'HandleVisibility', 'off');
        end

        % Per-trial label: subblock + within-subblock trial number
        if hasSub,  sbN = double(trials.effortSubblockIndex(i)); else, sbN = NaN; end
        if hasTrlN, trN = double(trials.plannedSoundTrialIndex(i)); else, trN = i; end
        text((tS + tE)/2, labelY, sprintf('S%d T%d', sbN, trN), ...
            'Rotation', 90, 'HorizontalAlignment', 'left', ...
            'VerticalAlignment', 'middle', 'FontSize', 7, ...
            'Color', [0.25 0.25 0.25], 'Clipping', 'on', 'HandleVisibility', 'off');
    end

    % --- Subblock boundary marker (divider before first subblock-2 cue) ---
    if hasSub && ismember('cueOnset', trials.Properties.VariableNames)
        sb2mask = double(trials.effortSubblockIndex) == 2;
        if any(sb2mask)
            tDiv = min(double(trials.cueOnset(sb2mask))) - t0;
            if isfinite(tDiv)
                xl_sb = xline(tDiv, '-', 'Subblock 2', 'Color', [0.4 0.4 0.4], ...
                    'LineWidth', 1.5, 'FontSize', 12, ...
                    'LabelVerticalAlignment', 'top');
                xl_sb.HandleVisibility = 'off';
            end
        end
    end

    % --- Continuous pupil trace on top (NaN gaps = blinks) ---
    hPupil = plot(pt, pd, '-', 'Color', [0.10 0.10 0.10], 'LineWidth', 0.75);
    hPupil.HandleVisibility = 'off';

    % --- Legend via dummy patches matching the shading ---
    hHigh = patch('XData', NaN, 'YData', NaN, 'FaceColor', color_high, ...
        'FaceAlpha', 0.20, 'EdgeColor', 'none');
    hLow  = patch('XData', NaN, 'YData', NaN, 'FaceColor', color_low, ...
        'FaceAlpha', 0.20, 'EdgeColor', 'none');
    legend([hHigh, hLow], {'HIGH','LOW'}, 'Location', 'northeast', 'FontSize', 14);

    ylim([yLo yHi]);
    xlim([min(pt) max(pt)]);
    xlabel('Time from Task Start (s)', 'FontSize', 16);
    ylabel('Pupil Area (raw)', 'FontSize', 16);
    title(sprintf('Continuous Pupil with Effort Intervals — Session %s', session), ...
        'FontSize', 18);
    set(gca, 'FontSize', 12, 'LineWidth', 1.0); grid on; hold off;

    outFile7 = fullfile(figureDir, sprintf('continuous_pupil_effort_session%s.png', session));
    saveas(gcf, outFile7);
    savefig(gcf, fullfile(figureDir, sprintf('continuous_pupil_effort_session%s.fig', session)));
    fprintf('Saved continuous pupil + effort figure: %s\n', outFile7);
end

end
