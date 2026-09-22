function analyze_pupil_handgrip(paths, session)
% ANALYZE_PUPIL_HANDGRIP
% Pupil + effort analysis for the session-split auditory + effort task.
%
% Usage:
%   analyze_pupil_handgrip(paths, 'both')  % both sessions: uses paths.mergedGripMat (run merge_sessions first)
%   analyze_pupil_handgrip(paths, '1')     % session 1 only: uses paths.gripMat{1}
%   analyze_pupil_handgrip(paths, '2')     % session 2 only: uses paths.gripMat{2}
%
% For every session used it needs the cleaned pupil CSV (eyecleaning_handgrip) and the trigger
% alignment mat (check_trigger_alignment). Loading, EyeLink-to-task clock alignment and the common
% time axis are done by effort_pupil_timeline: all times below are seconds from that session's task
% start, with session 2 shifted by L.SESSION_SHIFT_SEC so the two sessions never overlap. That is
% what makes 'both' correct: each trial only ever finds pupil / effort samples of its own session.
%
% Figures go to paths.figures.pupil with the suffix _session1 / _session2 / _both.

if nargin < 2 || isempty(session), session = 'both'; end
session = lower(char(string(session)));

L = effort_pupil_timeline(paths, session);
if strcmp(session, 'both'), modeTag = 'both'; else, modeTag = sprintf('session%s', session); end
fig = @(name) fullfile(paths.figures.pupil, sprintf('%s_%s.png', name, modeTag));

figureDir = paths.figures.pupil;
if ~exist(figureDir, 'dir'), mkdir(figureDir); end

%% Settings
% ---- Pupil baseline correction ----
% Baseline window = pre-trial fixation period before the effort cue screen.
% Reference point: t_cue = cueOnset = time of the EFFORT_CUE trigger (codes 51-56,
%   base 50 + combo). This is the screen flip that ends the fixation cross.
% prefs.task.preTrialFixationSec = 0.5 s (current task setting).
% Window [-0.3, 0] uses 300 ms of the 500 ms fixation, leaving a margin for blinks at fixation
%   onset. This period is condition-blind: the subject does not yet know the effort type.
% Same window applied to all conditions. mean_analyze_pupil_handgrip uses the same values.
BASELINE_CORRECT    = true;
BASELINE_WINDOW_SEC = [-0.3, 0];     % seconds relative to cueOnset

PRE_EVENT_TIME = 0.10;      % seconds before alignment event for plotting

% buffers so an epoch never overlaps the next trial
WINDOW_MARGIN_SEC      = 0.10;  % keep this buffer before the next cue
MIN_POST_SEC           = 0.50;  % never go below this automatically
MAX_POST_THRESHOLD_SEC = 3.00;  % never plot more than 3 s post threshold
MAX_POST_SQUEEZE_SEC   = 2.50;  % same for squeeze onset

%% Data from the timeline
data           = L.data;
trialsAll      = L.trials;            % all rows (incl. failed attempts), time columns re-based, originalRow added
pupil_time     = L.pupilTime;
pupil_diameter = L.pupilDiam;
has_effort_data = L.hasEffort;
effort_time     = L.effortTime;       % effortLog (gate windows), eff units
effort_voltage  = L.effortV;
lowThr     = L.lowThr;
highThr    = L.highThr;

fprintf('\nPupil samples loaded: %d', numel(pupil_time));
for k = 1:numel(L.sessions)
    fprintf('  (session %d: %d)', L.sessions(k).sessionNum, L.sessions(k).nPupil);
end
fprintf('\n\n');

%% Build trial table and next-cue times
phaseMaskAll = true(height(trialsAll), 1);
if ismember('phase', trialsAll.Properties.VariableNames)
    phaseMaskAll = strcmpi(cellstr(string(trialsAll.phase)), 'MAIN');
end

% Next cue after each trial (failed attempts included: their cue is the next screen the subject saw).
% Sessions sit far apart on the axis, so the last trial of session 1 gets a huge lag that never binds.
cueMask  = phaseMaskAll & isfinite(double(trialsAll.cueOnset));
cueTable = trialsAll(cueMask, :);
cueTable = sortrows(cueTable, 'cueOnset');
nextCue  = [double(cueTable.cueOnset(2:end)); NaN];
nextCueByRow = nan(height(trialsAll), 1);
nextCueByRow(cueTable.originalRow) = nextCue;
trialsAll.nextCueOnset = nextCueByRow;

% Keep successful sound trials for analysis
successMask = true(height(trialsAll), 1);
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
if isempty(trials)
    error('No successful MAIN sound trials in %s.', L.gripMat);
end

%% Labels
effortTypeStr = upper(string(trials.effortType));   % per-trial effort (mixed within a subblock)
effNames  = {'HIGH_EFFORT', 'LOW_EFFORT'};
effLabels = {'HIGH', 'LOW'};

%% Timing sanity checks -- threshold -> sound onset, threshold -> Good job screen
% Expected values (from auditoryTaskprefs.m):
%   threshold -> sound  : ~0 ms   (sound fires at threshold cross, waitForStart=0)
%   threshold -> gateEnd: ~500 ms (holdMs=500 -- hold period before release screen)

fprintf('\n=== TIMING SANITY CHECK (%s) ===\n', modeTag);

% 1. Threshold -> sound onset
effortDelay = double(trials.soundOnset) - double(trials.thresholdOnset);
effortDelay = effortDelay(isfinite(effortDelay));
if isempty(effortDelay)
    avg_threshold_to_sound_sec = 0.0;
    fprintf('Threshold -> sound onset : NO DATA\n');
else
    avg_threshold_to_sound_sec = mean(effortDelay);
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
    for e = 1:2
        mask = effortTypeStr == effNames{e} & isfinite(gripRT_all) & gripRT_all > 0;
        rt = gripRT_all(mask);
        if isempty(rt)
            fprintf('Cue -> threshold (%4s)     : NO DATA\n', effLabels{e});
        else
            fprintf('Cue -> threshold (%4s)     : mean = %.1f ms | std = %.1f ms | min = %.1f ms | max = %.1f ms | n = %d\n', ...
                effLabels{e}, mean(rt)*1000, std(rt)*1000, min(rt)*1000, max(rt)*1000, numel(rt));
        end
    end
else
    fprintf('Cue -> threshold crossing   : cueOnset column not found in trials\n');
end

% 4. Good job screen -> grip release
%    gate.releaseTrace is recorded by mergedTask_waitAndSampleEffort during
%    prefs.releaseScreenSec (0.75 s) after gateEnd, and stored in
%    data.continuousEffort with phase='release'. L.ceTime is already on the common axis
%    (t_task + the session's spacing), matching trials.gateEnd, and L.ceV is in eff units
%    (threshold scale) for both file versions, so nothing is subtracted here.
%    Debounce: subjects hold right AT threshold, so raw noise dips below thr on
%    the first sample. Require a SUSTAINED drop (voltage below thr for
%    RELEASE_DEBOUNCE_SEC) to count as a genuine release.
%    The search stops at the next cue (or RELEASE_SEARCH_MAX_SEC after gateEnd): the release
%    trace only spans prefs.releaseScreenSec, and a later drop belongs to another trial.
RELEASE_DEBOUNCE_SEC   = 0.10;   % sustained sub-threshold duration = real release
RELEASE_SEARCH_MAX_SEC = 2.00;   % never look further than this after gateEnd

has_continuous = L.hasContinuous && ~isempty(L.cePhase);
has_thr_col    = ismember('thresholdRequired', trials.Properties.VariableNames);
nextCueOrMax   = @(i) min([double(trials.nextCueOnset(i)), double(trials.gateEnd(i)) + RELEASE_SEARCH_MAX_SEC]);

if ismember('gateEnd', trials.Properties.VariableNames) && has_continuous
    rel_mask  = L.cePhase == "release";
    rel_t_abs = L.ceTime(rel_mask);
    rel_v     = L.ceV(rel_mask);   % eff units (threshold scale)

    releaseDelay  = nan(height(trials), 1);
    voltAtGateEnd = nan(height(trials), 1);

    for i = 1:height(trials)
        t_gate_end = double(trials.gateEnd(i));
        if ~isfinite(t_gate_end), continue; end

        thr_v = local_thr(trials, i, has_thr_col, effortTypeStr(i), highThr, lowThr);
        if ~isfinite(thr_v) || thr_v <= 0, continue; end

        % Voltage at gateEnd (last gate-phase sample at or before gateEnd).
        idx_gate = find(effort_time <= t_gate_end, 1, 'last');
        if ~isempty(idx_gate)
            voltAtGateEnd(i) = effort_voltage(idx_gate) / thr_v;
        end

        % Release = first SUSTAINED drop below threshold after gateEnd, before the next cue.
        sel = rel_t_abs > t_gate_end & rel_t_abs <= nextCueOrMax(i);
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

    for e = 1:2
        mask  = effortTypeStr == effNames{e};
        label = effLabels{e};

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
            thr_v = local_thr(trials, i, has_thr_col, effortTypeStr(i), highThr, lowThr);
            if isfinite(thr_v) && thr_v > 0
                voltAtGateEnd(i) = effort_voltage(idx) / thr_v;
            end
        end
        for e = 1:2
            mask = effortTypeStr == effNames{e} & isfinite(voltAtGateEnd);
            vg   = voltAtGateEnd(mask);
            if ~isempty(vg)
                fprintf('Voltage at gateEnd   (%4s)  : mean = %.2f x thr | std = %.2f | min = %.2f | max = %.2f | n = %d\n', ...
                    effLabels{e}, mean(vg), std(vg), min(vg), max(vg), numel(vg));
            end
        end
    end
end

% 5. Total grip duration: initial grip onset -> grip released to near-zero.
%    Spans the squeeze ramp, the hold, AND the release screen, so it needs BOTH
%    the gate-window samples (effortLog, eff units) for the onset and the
%    release-phase samples (continuousEffort) for the drop back to ~0.
%      - Onset    : first gate sample in (cueOnset..gateEnd) above GRIP_ONSET_FRAC*thr.
%      - Released : first release sample after gateEnd below GRIP_RELEASE_FRAC*thr that
%                   STAYS there for RELEASE_DEBOUNCE_SEC (grip back near baseline).
%      gripDuration = t_released - t_onset.
%    LIMITATION: the release trace only spans prefs.releaseScreenSec (0.75 s) after
%      gateEnd. A slow release is never captured and that trial reports NaN (shown
%      as captured/total in n). If many trials are missing, lengthen the release window.
%    Same search bound as check 4 (next cue / RELEASE_SEARCH_MAX_SEC).
GRIP_ONSET_FRAC   = 0.20;   % fraction of threshold = grip has started
GRIP_RELEASE_FRAC = 0.20;   % fraction of threshold = grip back near baseline (~0)

if ismember('gateEnd', trials.Properties.VariableNames) && has_continuous && has_effort_data
    rel5_mask  = L.cePhase == "release";
    rel5_t_abs = L.ceTime(rel5_mask);
    rel5_v     = L.ceV(rel5_mask);   % eff units (threshold scale)

    gripDuration = nan(height(trials), 1);
    for i = 1:height(trials)
        t_cue      = double(trials.cueOnset(i));
        t_gate_end = double(trials.gateEnd(i));
        if ~isfinite(t_cue) || ~isfinite(t_gate_end), continue; end

        thr_v = local_thr(trials, i, has_thr_col, effortTypeStr(i), highThr, lowThr);
        if ~isfinite(thr_v) || thr_v <= 0, continue; end

        % Onset: first gate-window sample above onset fraction (effortLog, eff units)
        g_sel = effort_time >= t_cue & effort_time <= t_gate_end;
        g_t   = effort_time(g_sel);
        g_v   = effort_voltage(g_sel);
        onsetIdx = find(g_v > GRIP_ONSET_FRAC * thr_v, 1, 'first');
        if isempty(onsetIdx), continue; end
        t_onset = g_t(onsetIdx);

        % Released: first SUSTAINED drop below release fraction after gateEnd, before the next cue
        r_sel = rel5_t_abs > t_gate_end & rel5_t_abs <= nextCueOrMax(i);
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

    for e = 1:2
        mask  = effortTypeStr == effNames{e};
        label = effLabels{e};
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
if has_effort_data && numel(effort_time) > 1
    dts = diff(effort_time);
    dts = dts(dts > 0 & dts < 0.1);
    if ~isempty(dts)
        effort_sample_interval_sec = median(dts);
        fprintf('Effort sampling interval: %.1f ms (%.1f Hz) -- squeeze onset uncertainty: up to %.0f ms\n\n', ...
            effort_sample_interval_sec*1000, 1/effort_sample_interval_sec, effort_sample_interval_sec*1000);
    end
end

trials.squeezeOnsetEstimate = nan(height(trials), 1);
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
threshold_axis_ms  = -PRE_EVENT_TIME * 1000 : 1 : POST_THRESHOLD_TIME * 1000;
threshold_axis_sec = threshold_axis_ms / 1000;

squeeze_axis_ms  = -PRE_EVENT_TIME * 1000 : 1 : POST_SQUEEZE_TIME * 1000;
squeeze_axis_sec = squeeze_axis_ms / 1000;

%% Split trials
high_trials = trials(effortTypeStr == "HIGH_EFFORT", :);
low_trials  = trials(effortTypeStr == "LOW_EFFORT", :);

%% Align pupil and effort data (threshold- and squeeze-aligned)
[high_pupil_threshold_aligned, high_pupil_squeeze_aligned, high_effort_aligned] = local_align_gate(high_trials, ...
    pupil_time, pupil_diameter, effort_time, effort_voltage, has_effort_data, threshold_axis_sec, squeeze_axis_sec, ...
    PRE_EVENT_TIME, POST_THRESHOLD_TIME, POST_SQUEEZE_TIME, BASELINE_CORRECT, BASELINE_WINDOW_SEC);
[low_pupil_threshold_aligned, low_pupil_squeeze_aligned, low_effort_aligned] = local_align_gate(low_trials, ...
    pupil_time, pupil_diameter, effort_time, effort_voltage, has_effort_data, threshold_axis_sec, squeeze_axis_sec, ...
    PRE_EVENT_TIME, POST_THRESHOLD_TIME, POST_SQUEEZE_TIME, BASELINE_CORRECT, BASELINE_WINDOW_SEC);

fprintf('Included trials:\n');
fprintf('  HIGH threshold-aligned: %d/%d\n', size(high_pupil_threshold_aligned, 1), height(high_trials));
fprintf('  LOW threshold-aligned:  %d/%d\n', size(low_pupil_threshold_aligned, 1), height(low_trials));
fprintf('  HIGH squeeze-aligned:   %d/%d\n', size(high_pupil_squeeze_aligned, 1), height(high_trials));
fprintf('  LOW squeeze-aligned:    %d/%d\n\n', size(low_pupil_squeeze_aligned, 1), height(low_trials));

%% Means and SEMs
[high_pupil_thr_mean, high_pupil_thr_sem] = local_mean_sem(high_pupil_threshold_aligned, numel(threshold_axis_ms));
[low_pupil_thr_mean,  low_pupil_thr_sem]  = local_mean_sem(low_pupil_threshold_aligned,  numel(threshold_axis_ms));
[high_pupil_sq_mean,  high_pupil_sq_sem]  = local_mean_sem(high_pupil_squeeze_aligned,   numel(squeeze_axis_ms));
[low_pupil_sq_mean,   low_pupil_sq_sem]   = local_mean_sem(low_pupil_squeeze_aligned,    numel(squeeze_axis_ms));

have_effort_curves = has_effort_data && ~isempty(high_effort_aligned) && ~isempty(low_effort_aligned);
if have_effort_curves
    % Fill NaN (outside each trial's recorded grip window) with 0. effort_voltage
    % is zero-offset subtracted, so 0 = no force: before squeeze onset and after
    % gateEnd the subject is at rest, so 0 is the correct rest value. This lets
    % the averaged trace show the full ramp -> hold -> drop-back-to-zero shape.
    high_effort_filled = high_effort_aligned; high_effort_filled(isnan(high_effort_filled)) = 0;
    low_effort_filled  = low_effort_aligned;  low_effort_filled(isnan(low_effort_filled))   = 0;
    high_effort_mean = mean(high_effort_filled, 1) * 1000;
    high_effort_sem  = std(high_effort_filled, 0, 1) / sqrt(size(high_effort_filled, 1)) * 1000;
    low_effort_mean  = mean(low_effort_filled, 1) * 1000;
    low_effort_sem   = std(low_effort_filled, 0, 1) / sqrt(size(low_effort_filled, 1)) * 1000;
end

%% Figure 1: threshold-aligned pupil
color_high = [0.3, 0.5, 0.3];
color_low  = [0.2, 0.3, 0.5];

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
title(sprintf('Pupil Response Relative to Threshold (%s)', modeTag), 'FontSize', 26);
legend([H_high.mainLine, H_low.mainLine], {'HIGH', 'LOW'}, 'Location', 'best', 'FontSize', 18);
xlim([min(threshold_axis_ms), max(threshold_axis_ms)]);
set(gca, 'FontSize', 20, 'LineWidth', 1.5);
grid on;
hold off;
saveas(gcf, fig('threshold_aligned_pupil'));

%% Figure 2: squeeze-aligned pupil + effort
figure('Position', [100 100 1200 800]);

subplot(2, 1, 1);
hold on;
H_sq_high = shadedErrorBar(squeeze_axis_ms, high_pupil_sq_mean, high_pupil_sq_sem, ...
    {'-', 'Color', color_high, 'LineWidth', 2}, 0);
H_sq_low = shadedErrorBar(squeeze_axis_ms, low_pupil_sq_mean, low_pupil_sq_sem, ...
    {'-', 'Color', color_low, 'LineWidth', 2}, 0);
xl_sq = xline(0, '--k', 'LineWidth', 1.5); xl_sq.HandleVisibility = 'off';
ylabel('Pupil Diameter', 'FontSize', 22);
title(sprintf('Pupil Response During Effort (%s)', modeTag), 'FontSize', 26);
legend([H_sq_high.mainLine, H_sq_low.mainLine], {'HIGH', 'LOW'}, 'Location', 'best', 'FontSize', 18);
xlim([min(squeeze_axis_ms), max(squeeze_axis_ms)]);
grid on;
set(gca, 'FontSize', 20, 'LineWidth', 1.5);
hold off;

subplot(2, 1, 2);
hold on;
if have_effort_curves
    shadedErrorBar(squeeze_axis_ms, high_effort_mean, high_effort_sem, {'-', 'Color', color_high, 'LineWidth', 2}, 0);
    shadedErrorBar(squeeze_axis_ms, low_effort_mean,  low_effort_sem,  {'-', 'Color', color_low,  'LineWidth', 2}, 0);
else
    text(0, mean([highThr, lowThr], 'omitnan') * 500, 'Effort data not available', ...
        'FontSize', 16, 'HorizontalAlignment', 'center');
end
if ~isnan(highThr)
    yline(highThr * 1000, '--', 'HIGH Threshold', 'Color', color_high, 'LineWidth', 1.5, 'FontSize', 14);
end
if ~isnan(lowThr)
    yline(lowThr * 1000, '--', 'LOW Threshold', 'Color', color_low, 'LineWidth', 1.5, 'FontSize', 14);
end
xline(0, '--k', 'Squeeze Onset', 'LineWidth', 1.5, 'FontSize', 16);
xlabel('Time from Squeeze Onset (ms)', 'FontSize', 22);
ylabel('Grip Force (mV)', 'FontSize', 22);
title('Handgrip Effort Level', 'FontSize', 26);
xlim([min(squeeze_axis_ms), max(squeeze_axis_ms)]);
if have_effort_curves
    max_force = max([high_effort_mean, low_effort_mean]);   % max ignores NaN
    ylim([min(-2, min([min(high_effort_mean), min(low_effort_mean)])), max_force * 1.1]);
end
grid on;
set(gca, 'FontSize', 20, 'LineWidth', 1.5);
hold off;
saveas(gcf, fig('squeeze_aligned_pupil'));

%% Figure 3: Cue-aligned pupil (anticipatory window, 0 to end of cue screen)
% Exclude trials where the subject accidentally gripped during the cue period
% (grip should be ~0 before the effort gate opens).
% Default matches the current task setting: effortCueDisplaySec = 1.0 s.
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

% Grip during the cue window is looked for in the whole-run trace (L.gripTime / L.gripV: effortLog +
% continuousEffort, incl. the 'effort_cue' phase, eff units), not only in the gate windows.
has_grip_trace = ~isempty(L.gripTime);
[high_pupil_cue_aligned, nEx1] = local_align_cue(high_trials, pupil_time, pupil_diameter, cue_axis_sec, CUE_DISPLAY_SEC, PRE_EVENT_TIME, ...
    GRIP_ACCIDENTAL_THR, has_grip_trace, L.gripTime, L.gripV, BASELINE_CORRECT, BASELINE_WINDOW_SEC);
[low_pupil_cue_aligned, nEx2] = local_align_cue(low_trials, pupil_time, pupil_diameter, cue_axis_sec, CUE_DISPLAY_SEC, PRE_EVENT_TIME, ...
    GRIP_ACCIDENTAL_THR, has_grip_trace, L.gripTime, L.gripV, BASELINE_CORRECT, BASELINE_WINDOW_SEC);
fprintf('Cue-aligned: %d trials excluded for accidental grip (threshold = %.4f V)\n', nEx1 + nEx2, GRIP_ACCIDENTAL_THR);
fprintf('  HIGH: %d  LOW: %d\n\n', size(high_pupil_cue_aligned, 1), size(low_pupil_cue_aligned, 1));

local_two_line_figure(cue_axis_ms, high_pupil_cue_aligned, low_pupil_cue_aligned, color_high, color_low, 'Cue', ...
    'Time from Effort Cue (ms)', sprintf('Pupil During Anticipatory Window (%s)', modeTag), fig('cue_aligned_pupil'));

%% Figure 4: Sound-aligned pupil (EyeLink-corrected timestamps)
% pupil_time is on the task axis (EyeLink time + per-session offset), so aligning to
% trials.soundOnset gives EyeLink-precision alignment without per-trial clock jitter.
PRE_SOUND_SEC  = 0.5;
POST_SOUND_SEC = 2.0;
sound_axis_ms  = -PRE_SOUND_SEC*1000 : 1 : POST_SOUND_SEC*1000;
sound_axis_sec = sound_axis_ms / 1000;

high_pupil_sound_aligned = local_align_simple(high_trials, 'soundOnset', pupil_time, pupil_diameter, sound_axis_sec, PRE_SOUND_SEC, POST_SOUND_SEC, BASELINE_CORRECT, BASELINE_WINDOW_SEC);
low_pupil_sound_aligned  = local_align_simple(low_trials,  'soundOnset', pupil_time, pupil_diameter, sound_axis_sec, PRE_SOUND_SEC, POST_SOUND_SEC, BASELINE_CORRECT, BASELINE_WINDOW_SEC);
fprintf('Sound-aligned trials: HIGH=%d  LOW=%d\n\n', size(high_pupil_sound_aligned, 1), size(low_pupil_sound_aligned, 1));

local_two_line_figure(sound_axis_ms, high_pupil_sound_aligned, low_pupil_sound_aligned, color_high, color_low, 'Sound', ...
    'Time from Sound Onset (ms)', sprintf('Pupil Response to Sound (%s)', modeTag), fig('sound_aligned_pupil'));

%% Figure 5: Localization response-aligned pupil
PRE_RESP_SEC  = 1.0;
POST_RESP_SEC = 1.0;
resp_axis_ms  = -PRE_RESP_SEC*1000 : 1 : POST_RESP_SEC*1000;
resp_axis_sec = resp_axis_ms / 1000;

high_pupil_resp_aligned = local_align_simple(high_trials, 'localizationClickTime', pupil_time, pupil_diameter, resp_axis_sec, PRE_RESP_SEC, POST_RESP_SEC, BASELINE_CORRECT, BASELINE_WINDOW_SEC);
low_pupil_resp_aligned  = local_align_simple(low_trials,  'localizationClickTime', pupil_time, pupil_diameter, resp_axis_sec, PRE_RESP_SEC, POST_RESP_SEC, BASELINE_CORRECT, BASELINE_WINDOW_SEC);
fprintf('Localization-click-aligned trials: HIGH=%d  LOW=%d\n\n', size(high_pupil_resp_aligned, 1), size(low_pupil_resp_aligned, 1));

local_two_line_figure(resp_axis_ms, high_pupil_resp_aligned, low_pupil_resp_aligned, color_high, color_low, 'Report', ...
    'Time from Localization Click (ms)', sprintf('Pupil Around Localization Report (%s)', modeTag), fig('localization_click_aligned_pupil'));

%% Figure 6: Prediction click-aligned pupil (only trials where a prediction was made)
high_pred = local_prediction_rows(high_trials);
low_pred  = local_prediction_rows(low_trials);
high_pupil_pred_aligned = local_align_simple(high_pred, 'predictionClickTime', pupil_time, pupil_diameter, resp_axis_sec, PRE_RESP_SEC, POST_RESP_SEC, BASELINE_CORRECT, BASELINE_WINDOW_SEC);
low_pupil_pred_aligned  = local_align_simple(low_pred,  'predictionClickTime', pupil_time, pupil_diameter, resp_axis_sec, PRE_RESP_SEC, POST_RESP_SEC, BASELINE_CORRECT, BASELINE_WINDOW_SEC);
fprintf('Prediction-click-aligned trials: HIGH=%d  LOW=%d\n\n', size(high_pupil_pred_aligned, 1), size(low_pupil_pred_aligned, 1));

local_two_line_figure(resp_axis_ms, high_pupil_pred_aligned, low_pupil_pred_aligned, color_high, color_low, 'Prediction', ...
    'Time from Prediction Click (ms)', sprintf('Pupil Around Prediction Report (%s)', modeTag), fig('prediction_click_aligned_pupil'));

%% Figure 7: continuous pupil with effort intervals shaded, one figure per session
% Raw (un-baselined) pupil across the whole session, x = seconds from that session's task start.
% Each successful trial's squeeze window (squeezeOnsetEstimate -> gateEnd) is shaded by effort
% condition, with a dashed line at the threshold crossing. Wide figure, also saved as .fig so it
% can be zoomed to read the per-trial labels (S<subblock> T<trial>).
hasSub  = ismember('effortSubblockIndex',   trials.Properties.VariableNames);
hasTrlN = ismember('plannedSoundTrialIndex', trials.Properties.VariableNames);
for k = 1:numel(L.sessions)
    sn   = L.sessions(k).sessionNum;
    base = L.sessions(k).shift + L.sessions(k).taskStart;   % = (k-1) * SESSION_SHIFT_SEC
    pm   = L.pupilSession == sn;
    tm   = double(trials.sessionNum) == sn;
    if ~any(pm) || ~any(tm)
        fprintf('Figure 7 skipped for session %d: no pupil samples or no trials.\n', sn);
        continue;
    end
    pt = pupil_time(pm) - base;        % seconds from this session's task start
    pd = pupil_diameter(pm);           % raw, un-baselined
    ts = trials(tm, :);
    es = effortTypeStr(tm);

    finitePd = pd(isfinite(pd));
    if isempty(finitePd)
        yLo = 0; yHi = 1;
    else
        yLo = min(finitePd); yHi = max(finitePd);
        pad = 0.08 * (yHi - yLo + eps);
        yLo = yLo - pad; yHi = yHi + pad;
    end
    labelY = yHi - 0.03 * (yHi - yLo);

    figure('Position', [50 100 3000 600]);
    hold on;
    for i = 1:height(ts)
        tS = double(ts.squeezeOnsetEstimate(i)) - base;
        tE = double(ts.gateEnd(i)) - base;
        if ~isfinite(tS) || ~isfinite(tE) || tE <= tS, continue; end
        if es(i) == "HIGH_EFFORT"
            fc = color_high;
        elseif es(i) == "LOW_EFFORT"
            fc = color_low;
        else
            continue;
        end
        patch([tS tE tE tS], [yLo yLo yHi yHi], fc, 'FaceAlpha', 0.20, 'EdgeColor', 'none', 'HandleVisibility', 'off');
        tThr = double(ts.thresholdOnset(i)) - base;
        if isfinite(tThr)
            plot([tThr tThr], [yLo yHi], '--', 'Color', [0.35 0.35 0.35], 'LineWidth', 0.75, 'HandleVisibility', 'off');
        end
        if hasSub,  sbN = double(ts.effortSubblockIndex(i)); else, sbN = NaN; end
        if hasTrlN, trN = double(ts.plannedSoundTrialIndex(i)); else, trN = i; end
        text((tS + tE)/2, labelY, sprintf('S%d T%d', sbN, trN), 'Rotation', 90, 'HorizontalAlignment', 'left', ...
            'VerticalAlignment', 'middle', 'FontSize', 7, 'Color', [0.25 0.25 0.25], 'Clipping', 'on', 'HandleVisibility', 'off');
    end

    % Subblock boundary (divider before the first subblock-2 cue)
    if hasSub && ismember('cueOnset', ts.Properties.VariableNames)
        sb2mask = double(ts.effortSubblockIndex) == 2;
        if any(sb2mask)
            tDiv = min(double(ts.cueOnset(sb2mask))) - base;
            if isfinite(tDiv)
                xl_sb = xline(tDiv, '-', 'Subblock 2', 'Color', [0.4 0.4 0.4], 'LineWidth', 1.5, 'FontSize', 12, 'LabelVerticalAlignment', 'top');
                xl_sb.HandleVisibility = 'off';
            end
        end
    end

    plot(pt, pd, '-', 'Color', [0.10 0.10 0.10], 'LineWidth', 0.75, 'HandleVisibility', 'off');
    hHigh = patch('XData', NaN, 'YData', NaN, 'FaceColor', color_high, 'FaceAlpha', 0.20, 'EdgeColor', 'none');
    hLow  = patch('XData', NaN, 'YData', NaN, 'FaceColor', color_low,  'FaceAlpha', 0.20, 'EdgeColor', 'none');
    legend([hHigh, hLow], {'HIGH', 'LOW'}, 'Location', 'northeast', 'FontSize', 14);

    ylim([yLo yHi]);
    xlim([min(pt) max(pt)]);
    xlabel('Time from Task Start (s)', 'FontSize', 16);
    ylabel('Pupil Area (raw)', 'FontSize', 16);
    title(sprintf('Continuous Pupil with Effort Intervals: Session %d', sn), 'FontSize', 18);
    set(gca, 'FontSize', 12, 'LineWidth', 1.0); grid on; hold off;

    outFile7 = fullfile(figureDir, sprintf('continuous_pupil_effort_session%d.png', sn));
    saveas(gcf, outFile7);
    savefig(gcf, fullfile(figureDir, sprintf('continuous_pupil_effort_session%d.fig', sn)));
    fprintf('Saved continuous pupil + effort figure: %s\n', outFile7);
end

fprintf('Saved pupil figures (%s) to: %s\n', modeTag, figureDir);
end


%% ========================================================================
function thr_v = local_thr(trials, i, has_thr_col, effortStr, highThr, lowThr)
if has_thr_col
    thr_v = double(trials.thresholdRequired(i));
elseif effortStr == "HIGH_EFFORT"
    thr_v = highThr;
else
    thr_v = lowThr;
end
end

function bl_mean = local_baseline(t_cue, p_time, p_diam, do_bl, bl_win)
% Mean pupil in the fixation window before the effort cue (NaN if unavailable).
bl_mean = NaN;
if ~do_bl || ~isfinite(t_cue), return; end
bl_idx = p_time >= t_cue + bl_win(1) & p_time <= t_cue + bl_win(2);
if any(bl_idx), bl_mean = mean(p_diam(bl_idx), 'omitnan'); end
end

function [thrMat, sqMat, effMat] = local_align_gate(t_sub, p_time, p_diam, e_time, e_volt, has_eff, thr_ax, sq_ax, pre, post_thr, post_sq, do_bl, bl_win)
% Threshold- and squeeze-aligned pupil epochs (+ effort epochs) for one effort condition.
thrMat = []; sqMat = []; effMat = [];
for i = 1:height(t_sub)
    t_threshold = double(t_sub.thresholdOnset(i));
    t_sound     = double(t_sub.soundOnset(i));
    t_squeeze   = double(t_sub.squeezeOnsetEstimate(i));
    t_cue       = double(t_sub.cueOnset(i));
    bl_mean     = local_baseline(t_cue, p_time, p_diam, do_bl, bl_win);

    if isfinite(t_threshold) && isfinite(t_sound)
        idx = find(p_time >= (t_threshold - pre - 1) & p_time <= (t_threshold + post_thr + 1));
        if ~isempty(idx)
            row = interp1(p_time(idx) - t_threshold, p_diam(idx), thr_ax, 'linear', NaN);
            if do_bl && isfinite(bl_mean), row = row - bl_mean; end
            thrMat = [thrMat; row]; %#ok<AGROW>
        end
    end

    if isfinite(t_squeeze)
        idx = find(p_time >= (t_squeeze - pre - 1) & p_time <= (t_squeeze + post_sq + 1));
        if ~isempty(idx)
            row = interp1(p_time(idx) - t_squeeze, p_diam(idx), sq_ax, 'linear', NaN);
            if do_bl && isfinite(bl_mean), row = row - bl_mean; end
            sqMat = [sqMat; row]; %#ok<AGROW>
        end
        if has_eff
            idx_eff = find(e_time >= (t_squeeze - pre - 1) & e_time <= (t_squeeze + post_sq + 1));
            if ~isempty(idx_eff)
                effMat = [effMat; interp1(e_time(idx_eff) - t_squeeze, e_volt(idx_eff), sq_ax, 'linear', NaN)]; %#ok<AGROW>
            end
        end
    end
end
end

function [mat, nExcluded] = local_align_cue(t_sub, p_time, p_diam, ax, cue_dur, pre, grip_thr, has_eff, e_time, e_volt, do_bl, bl_win)
% Cue-aligned epochs; a trial is skipped if the subject gripped during the cue window.
mat = []; nExcluded = 0;
for i = 1:height(t_sub)
    t_cue = double(t_sub.cueOnset(i));
    if ~isfinite(t_cue), continue; end
    if has_eff
        gi = e_time >= t_cue & e_time <= (t_cue + cue_dur);
        if any(gi) && max(e_volt(gi)) > grip_thr
            nExcluded = nExcluded + 1;
            continue;
        end
    end
    bl_mean = local_baseline(t_cue, p_time, p_diam, do_bl, bl_win);
    idx = find(p_time >= (t_cue - pre - 1) & p_time <= (t_cue + cue_dur + 1));
    if isempty(idx), continue; end
    row = interp1(p_time(idx) - t_cue, p_diam(idx), ax, 'linear', NaN);
    if do_bl && isfinite(bl_mean), row = row - bl_mean; end
    mat = [mat; row]; %#ok<AGROW>
end
end

function mat = local_align_simple(t_sub, col, p_time, p_diam, ax, pre, post, do_bl, bl_win)
% Pupil epochs aligned to t_sub.(col), baseline from the trial's own cue window.
mat = [];
if ~ismember(col, t_sub.Properties.VariableNames), return; end
for i = 1:height(t_sub)
    t0 = double(t_sub.(col)(i));
    if ~isfinite(t0), continue; end
    bl_mean = local_baseline(double(t_sub.cueOnset(i)), p_time, p_diam, do_bl, bl_win);
    idx = find(p_time >= (t0 - pre - 1) & p_time <= (t0 + post + 1));
    if isempty(idx), continue; end
    row = interp1(p_time(idx) - t0, p_diam(idx), ax, 'linear', NaN);
    if do_bl && isfinite(bl_mean), row = row - bl_mean; end
    mat = [mat; row]; %#ok<AGROW>
end
end

function t_sub = local_prediction_rows(t_sub)
if ismember('predictionMade', t_sub.Properties.VariableNames)
    t_sub = t_sub(logical(t_sub.predictionMade), :);
end
end

function [m, s] = local_mean_sem(mat, nAx)
if isempty(mat)
    m = nan(1, nAx); s = nan(1, nAx);
else
    m = mean(mat, 1, 'omitnan');
    s = std(mat, 0, 1, 'omitnan') / sqrt(max(1, size(mat, 1)));
end
end

function local_two_line_figure(ax_ms, highMat, lowMat, color_high, color_low, eventLabel, xLab, ttl, outFile)
[hm, hs] = local_mean_sem(highMat, numel(ax_ms));
[lm, ls] = local_mean_sem(lowMat,  numel(ax_ms));
figure('Position', [100 100 900 500]);
hold on;
H_high = shadedErrorBar(ax_ms, hm, hs, {'-', 'Color', color_high, 'LineWidth', 2}, 0);
H_low  = shadedErrorBar(ax_ms, lm, ls, {'-', 'Color', color_low,  'LineWidth', 2}, 0);
xl = xline(0, '--k', eventLabel, 'LineWidth', 1.5, 'LabelVerticalAlignment', 'bottom', 'FontSize', 14);
xl.HandleVisibility = 'off';
xlabel(xLab, 'FontSize', 22);
ylabel('Pupil Area', 'FontSize', 22);
title(ttl, 'FontSize', 26);
legend([H_high.mainLine, H_low.mainLine], {sprintf('HIGH (n=%d)', size(highMat, 1)), sprintf('LOW (n=%d)', size(lowMat, 1))}, 'Location', 'best', 'FontSize', 18);
xlim([min(ax_ms), max(ax_ms)]);
set(gca, 'FontSize', 20, 'LineWidth', 1.5); grid on; hold off;
saveas(gcf, outFile);
end
