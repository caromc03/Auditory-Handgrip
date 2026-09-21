% Pupil and Handgrip Analysis - Simple Linear Script
% Aligns pupil data to effort onset and sound onset
% Plots HIGH, LOW, and NO_SQUEEZE conditions with SEM

clear; clc;

%% Load files and set parameters 
% File paths
pupilCsvPath = 'march_test/pupil_cleaned.csv';  
handgripMatPath = 'march_test/grip_pupil_march.mat';

EYE_TO_ANALYZE = 'both';  % eye to analyze 'left', 'right', or 'both' (average)
BASELINE_CORRECT_EFFORT = false;  %baseline correct effort? median ?? 

%task parameters 
MIN_ITI_SEC = 4.0;        
HOLD_MS = 200;           
POST_SOUND_HOLD_MS = 50;  % Hold after sound 

% Time windows 
PRE_EFFORT_TIME = 1.0;  % seconds before effort threshold crossing for plotting 
POST_SOUND_TIME = 4;  % plot 2 seconds after squeezing 

% Sampling rate 
SAMPLING_RATE = 1000; %verify 


%% Load data files 
pupilData = readtable(pupilCsvPath);
load(handgripMatPath);

% pupil data to use
switch EYE_TO_ANALYZE
    case 'left'
        pupil_diameter = pupilData.left_pupil;
    case 'right'
        pupil_diameter = pupilData.right_pupil;
    case 'both'
        if ismember('mean_pupil', pupilData.Properties.VariableNames)
            pupil_diameter = pupilData.mean_pupil;
        else
            pupil_diameter = (pupilData.left_pupil + pupilData.right_pupil) / 2;
        end
end

pupil_time = pupilData.time / 1000;  % Convert ms to seconds

%% Effort 

% HIGH & LOW effort trials 
is_high = strcmp(trialSumm_rel.type, 'HIGH_EFFORT');
is_low = strcmp(trialSumm_rel.type, 'LOW_EFFORT');
is_no_squeeze = strcmp(trialSumm_rel.type, 'NO_SQUEEZE');

high_trials = trialSumm_rel(is_high, :);
low_trials = trialSumm_rel(is_low, :);
no_squeeze_trials = trialSumm_rel(is_no_squeeze, :);

fprintf('  HIGH_EFFORT: %d trials\n', height(high_trials));
fprintf('  LOW_EFFORT: %d trials\n', height(low_trials));
fprintf('  NO_SQUEEZE: %d trials\n', height(no_squeeze_trials));

% Calibration thresholds
lowThr = calibr.lowThr;
highThr = calibr.highThr;

%% Align effort and pupil data 
% x axis for both (will do subplots)
time_axis_ms = -PRE_EFFORT_TIME * 1000 : 1 : POST_SOUND_TIME * 1000;
time_axis_sec = time_axis_ms / 1000;

% initialize 0 ms= start of gripping 
high_pupil_aligned = [];
low_pupil_aligned = [];
no_squeeze_pupil_aligned = [];
high_effort_aligned = [];
low_effort_aligned = [];

has_effort_data = exist('effortLog', 'var') && ~isempty(effortLog);

% initialize for 0 ms= threshold crossing
high_pupil_threshold_aligned = [];
low_pupil_threshold_aligned = [];
no_squeeze_pupil_threshold_aligned = [];

effort_time = effortLog.t_task;  % Time relative to task start
effort_voltage = effortLog.v;     % Grip force voltage

% Calculate average sound onset time (for aligning NO_SQUEEZE in Figure 1)
if height(high_trials) > 0
    avg_sound_time_sec = mean(high_trials.soundOnset_rel - high_trials.thresholdOnset_rel);
    fprintf('  Average sound onset: %.0f ms after threshold (for NO_SQUEEZE alignment)\n', avg_sound_time_sec * 1000);
else
    avg_sound_time_sec = 0.2;  % Default 200ms
end

% HIGH effort trials
for i = 1:height(high_trials)
    t_threshold = high_trials.thresholdOnset_rel(i);
    t_sound = high_trials.soundOnset_rel(i);
    trial_start = high_trials.cueOnset_rel(i);
    
    % Find squeeze times (first time after trial start and before reaching threshold) 
    idx_trial_effort = find(effort_time >= trial_start & effort_time <= t_threshold);
    trial_effort = effort_voltage(idx_trial_effort);
    trial_effort_time = effort_time(idx_trial_effort);

    % Optional baseline correction, median?? false for now
    if BASELINE_CORRECT_EFFORT && length(trial_effort) > 100
        baseline = median(trial_effort(1:min(100, floor(length(trial_effort)/3))));
        trial_effort = trial_effort - baseline;
    end

    % Find when effort first exceeds 20% of threshold (everything else considered noise)
    baseline_threshold = highThr * 0.2;
    squeeze_start_idx = find(trial_effort > baseline_threshold, 1, 'first');
    t_squeeze_onset = trial_effort_time(squeeze_start_idx);
    t_start = t_squeeze_onset - PRE_EFFORT_TIME - 1.0; % then find times around that to plot
    t_end = t_squeeze_onset + POST_SOUND_TIME + 1.0;
    idx = find(pupil_time >= t_start & pupil_time <= t_end);
    
    % Now find pupil area during that time (Figure 2)
    pupil_trial = pupil_diameter(idx);
    time_trial = pupil_time(idx) - t_squeeze_onset;
    pupil_interp_squeeze = interp1(time_trial, pupil_trial, time_axis_sec, 'linear', NaN); %here need to interpolate to create common axis 
    high_pupil_aligned = [high_pupil_aligned; pupil_interp_squeeze];
        t_start_thr = t_threshold - PRE_EFFORT_TIME - 1.0;
    t_end_thr = t_sound + POST_SOUND_TIME + 1.0;
    
    idx_thr = find(pupil_time >= t_start_thr & pupil_time <= t_end_thr);
    if ~isempty(idx_thr)
        pupil_trial_thr = pupil_diameter(idx_thr);
        time_trial_thr = pupil_time(idx_thr) - t_threshold;
        pupil_interp_thr = interp1(time_trial_thr, pupil_trial_thr, time_axis_sec, 'linear', NaN);
        high_pupil_threshold_aligned = [high_pupil_threshold_aligned; pupil_interp_thr];
    end
    
    % align no effort 
    if has_effort_data
        idx_effort = find(effort_time >= t_start & effort_time <= t_end);
        if ~isempty(idx_effort)
            effort_trial = effort_voltage(idx_effort);
            time_effort = effort_time(idx_effort) - t_squeeze_onset;
            effort_interp = interp1(time_effort, effort_trial, time_axis_sec, 'linear', NaN);
            high_effort_aligned = [high_effort_aligned; effort_interp];
        end
    end
end

% LOW effort trials
for i = 1:height(low_trials)
    t_threshold = low_trials.thresholdOnset_rel(i);
    t_sound = low_trials.soundOnset_rel(i);
    trial_start = low_trials.cueOnset_rel(i);
    
    % Find squeeze onset
    if has_effort_data
        idx_trial_effort = find(effort_time >= trial_start & effort_time <= t_threshold);
        
        if ~isempty(idx_trial_effort)
            trial_effort = effort_voltage(idx_trial_effort);
            trial_effort_time = effort_time(idx_trial_effort);
            
            % Optional baseline correction
            if BASELINE_CORRECT_EFFORT && length(trial_effort) > 100
                baseline = median(trial_effort(1:min(100, floor(length(trial_effort)/3))));
                trial_effort = trial_effort - baseline;
            end
            
            % Find when effort first exceeds 20% of threshold
            baseline_threshold = lowThr * 0.2;
            squeeze_start_idx = find(trial_effort > baseline_threshold, 1, 'first');
            
            if ~isempty(squeeze_start_idx)
                t_squeeze_onset = trial_effort_time(squeeze_start_idx);
            else
                t_squeeze_onset = t_threshold;
            end
        else
            t_squeeze_onset = t_threshold;
        end
    else
        t_squeeze_onset = t_threshold;
    end
    
    % Squeeze-aligned pupil (for Figure 2 subplots)
    t_start = t_squeeze_onset - PRE_EFFORT_TIME - 1.0;
    t_end = t_squeeze_onset + POST_SOUND_TIME + 1.0;
    
    idx = find(pupil_time >= t_start & pupil_time <= t_end);
    if isempty(idx)
        continue;
    end
    
    pupil_trial = pupil_diameter(idx);
    time_trial = pupil_time(idx) - t_squeeze_onset;
    pupil_interp_squeeze = interp1(time_trial, pupil_trial, time_axis_sec, 'linear', NaN);
    low_pupil_aligned = [low_pupil_aligned; pupil_interp_squeeze];
    
    % Threshold-aligned pupil (for Figure 1 - fixed sound onset)
    t_start_thr = t_threshold - PRE_EFFORT_TIME - 1.0;
    t_end_thr = t_sound + POST_SOUND_TIME + 1.0;
    
    idx_thr = find(pupil_time >= t_start_thr & pupil_time <= t_end_thr);
    if ~isempty(idx_thr)
        pupil_trial_thr = pupil_diameter(idx_thr);
        time_trial_thr = pupil_time(idx_thr) - t_threshold;
        pupil_interp_thr = interp1(time_trial_thr, pupil_trial_thr, time_axis_sec, 'linear', NaN);
        low_pupil_threshold_aligned = [low_pupil_threshold_aligned; pupil_interp_thr];
    end
    
    % Effort data (squeeze-aligned only)
    if has_effort_data
        idx_effort = find(effort_time >= t_start & effort_time <= t_end);
        if ~isempty(idx_effort)
            effort_trial = effort_voltage(idx_effort);
            time_effort = effort_time(idx_effort) - t_squeeze_onset;
            effort_interp = interp1(time_effort, effort_trial, time_axis_sec, 'linear', NaN);
            low_effort_aligned = [low_effort_aligned; effort_interp];
        end
    end
end

% NO_SQUEEZE 
% Figure 1 (threshold-aligned): Shift so sound aligns with HIGH/LOW sound 
for i = 1:height(no_squeeze_trials)
    t_cue = no_squeeze_trials.cueOnset_rel(i);
    t_sound = no_squeeze_trials.soundOnset_rel(i);
    
    % For threshold-aligned plot: Shift backward so sound appears at avg_sound_time
    % Instead of 0ms = sound, we want avg_sound_time ms = sound
    % So shift the reference point backward by avg_sound_time
    t_reference = t_sound - avg_sound_time_sec;  % "Fake threshold" time
    
    t_start = t_reference - PRE_EFFORT_TIME - 1.0;
    t_end = t_reference + POST_SOUND_TIME + avg_sound_time_sec + 1.0;
    
    idx = find(pupil_time >= t_start & pupil_time <= t_end);
    if isempty(idx)
        continue;
    end
    
    pupil_trial = pupil_diameter(idx);
    time_trial = pupil_time(idx) - t_reference;  % Relative to fake threshold
    pupil_interp_threshold = interp1(time_trial, pupil_trial, time_axis_sec, 'linear', NaN);
    
    % Store threshold-aligned data (for Figure 1)
    no_squeeze_pupil_threshold_aligned = [no_squeeze_pupil_threshold_aligned; pupil_interp_threshold];
    
    % For squeeze-aligned (Figure 2), NO_SQUEEZE is not plotted
    % But store same data for compatibility
    no_squeeze_pupil_aligned = [no_squeeze_pupil_aligned; pupil_interp_threshold];
end



fprintf('  Included trials:\n');
fprintf('    HIGH: %d/%d\n', size(high_pupil_aligned, 1), height(high_trials));
fprintf('    LOW: %d/%d\n', size(low_pupil_aligned, 1), height(low_trials));
fprintf('    NO_SQUEEZE: %d/%d\n', size(no_squeeze_pupil_aligned, 1), height(no_squeeze_trials));

% Diagnostic: if no trials included, help debug
if size(high_pupil_aligned, 1) == 0 && size(low_pupil_aligned, 1) == 0
    fprintf('\n⚠ WARNING: No trials aligned!\n');
    fprintf('  Pupil time range: %.1f to %.1f sec\n', min(pupil_time), max(pupil_time));
    fprintf('  Handgrip time range: %.1f to %.1f sec\n', ...
        min(trialSumm_rel.cueOnset_rel), max(trialSumm_rel.soundOnset_rel));
    fprintf('  First HIGH trial threshold time: %.1f sec\n', high_trials.thresholdOnset_rel(1));
    error('Time ranges do not overlap - check that both use same time reference!');
end

%% Mean & SEM 

% HIGH effort (handle NaNs with nanmean/nanstd)
high_pupil_mean = nanmean(high_pupil_aligned, 1);
high_pupil_sem = nanstd(high_pupil_aligned, 0, 1) / sqrt(size(high_pupil_aligned, 1));

% LOW effort
low_pupil_mean = nanmean(low_pupil_aligned, 1);
low_pupil_sem = nanstd(low_pupil_aligned, 0, 1) / sqrt(size(low_pupil_aligned, 1));

% NO_SQUEEZE
no_squeeze_pupil_mean = nanmean(no_squeeze_pupil_aligned, 1);
no_squeeze_pupil_sem = nanstd(no_squeeze_pupil_aligned, 0, 1) / sqrt(size(no_squeeze_pupil_aligned, 1));

fprintf('  Means calculated (using nanmean to handle missing data)\n');

% Calculate threshold-aligned means (for Figure 1 - fixed sound onset)
high_pupil_thr_mean = nanmean(high_pupil_threshold_aligned, 1);
high_pupil_thr_sem = nanstd(high_pupil_threshold_aligned, 0, 1) / sqrt(size(high_pupil_threshold_aligned, 1));

low_pupil_thr_mean = nanmean(low_pupil_threshold_aligned, 1);
low_pupil_thr_sem = nanstd(low_pupil_threshold_aligned, 0, 1) / sqrt(size(low_pupil_threshold_aligned, 1));

no_squeeze_pupil_thr_mean = nanmean(no_squeeze_pupil_threshold_aligned, 1);
no_squeeze_pupil_thr_sem = nanstd(no_squeeze_pupil_threshold_aligned, 0, 1) / sqrt(size(no_squeeze_pupil_threshold_aligned, 1));

fprintf('  Threshold-aligned means calculated for Figure 1\n');

% Calculate effort means if available
if has_effort_data && ~isempty(high_effort_aligned)
    % Replace NaNs with 0  (released grip)
    high_effort_aligned_filled = high_effort_aligned;
    high_effort_aligned_filled(isnan(high_effort_aligned_filled)) = 0;
    
    low_effort_aligned_filled = low_effort_aligned;
    low_effort_aligned_filled(isnan(low_effort_aligned_filled)) = 0;
    
    % Calculate mean and SEM (now includes 0s from released trials)
    high_effort_mean = mean(high_effort_aligned_filled, 1) * 1000;  % Convert to mV
    high_effort_sem = std(high_effort_aligned_filled, 0, 1) / sqrt(size(high_effort_aligned_filled, 1)) * 1000;
    
    low_effort_mean = mean(low_effort_aligned_filled, 1) * 1000;
    low_effort_sem = std(low_effort_aligned_filled, 0, 1) / sqrt(size(low_effort_aligned_filled, 1)) * 1000;
    
    fprintf('  Effort means calculated (n_high=%d, n_low=%d)\n', ...
        size(high_effort_aligned, 1), size(low_effort_aligned, 1));
    fprintf('  Note: NaNs replaced with 0 (released grip) for full time range\n');
end

%% FIGURE 1: Pupil Response Aligned to Threshold (Fixed Sound Onset)
color_high = [0.3, 0.5, 0.3];       % Matte dark red
color_low = [0.2, 0.3, 0.5];        % Matte dark blue
color_no_squeeze = [0.7, 0.2, 0.2];  % Matte dark green


figure('Position', [100 100 1200 500]);

% Plot with shadedErrorBar - using THRESHOLD-aligned data
hold on;

% HIGH effort
H_high = shadedErrorBar(time_axis_ms, high_pupil_thr_mean, high_pupil_thr_sem, ...
    {'-', 'Color', color_high, 'LineWidth', 2}, 0);

% LOW effort
H_low = shadedErrorBar(time_axis_ms, low_pupil_thr_mean, low_pupil_thr_sem, ...
    {'-', 'Color', color_low, 'LineWidth', 2}, 0);

% NO_SQUEEZE - shifted so sound onset aligns with HIGH/LOW
H_no = shadedErrorBar(time_axis_ms, no_squeeze_pupil_thr_mean, no_squeeze_pupil_thr_sem, ...
    {'-', 'Color', color_no_squeeze, 'LineWidth', 2}, 0);

% NO_SQUEEZE: Shifted backward so sound aligns with HIGH/LOW sound timing
xline(0, '--k', 'Threshold Onset', 'LineWidth', 1.5, 'FontSize', 20);

% Mark sound onset - same time point for all three conditions
if height(high_trials) > 0
    avg_sound_time = avg_sound_time_sec * 1000;  % Convert to ms (already calculated)
    xline(avg_sound_time, '--k', sprintf('Sound (+%.0f ms)', avg_sound_time), ...
        'LineWidth', 1.5, 'FontSize', 20);
end


xlabel('Time from Threshold (ms)', 'FontSize', 22);
ylabel('Pupil Area', 'FontSize', 22);
title('Pupil Response Relative to Threshold', 'FontSize', 30);
legend([H_high.mainLine, H_low.mainLine, H_no.mainLine], ...
    {'HIGH', 'LOW', 'NO SQUEEZE'}, ...
    'Location', 'best', 'FontSize', 20);
xlim([min(time_axis_ms), max(time_axis_ms)]);
set(gca, 'FontSize', 22, 'LineWidth', 1.5)
grid on;
hold off;


%% FIGURE 2: Pupil + Handgrip Effort (Two Subplots)
figure('Position', [100 100 1200 800]);

% Top subplot: Pupil diameter
subplot(2,1,1);
hold on;

% HIGH and LOW only (no NO_SQUEEZE in this figure)
shadedErrorBar(time_axis_ms, high_pupil_mean, high_pupil_sem, ...
    {'-', 'Color', color_high, 'LineWidth', 2}, 0);
shadedErrorBar(time_axis_ms, low_pupil_mean, low_pupil_sem, ...
    {'-', 'Color', color_low, 'LineWidth', 2}, 0);

xline(0, '--k', 'Squeeze Onset', 'LineWidth', 1.5, 'FontSize', 15);

ylabel('Pupil Diameter', 'FontSize', 22);
title('Pupil Response During Effort', 'FontSize', 30);
xlim([min(time_axis_ms), max(time_axis_ms)]);
grid on;
set(gca, 'FontSize', 22, 'LineWidth', 1.5)
hold off;

% Bottom subplot: Handgrip Effort
subplot(2,1,2);
hold on;

% Plot actual effort data if available
if has_effort_data && exist('high_effort_mean', 'var')
    % Plot HIGH effort
    shadedErrorBar(time_axis_ms, high_effort_mean, high_effort_sem, ...
        {'-', 'Color', color_high, 'LineWidth', 2}, 0);
    
    % Plot LOW effort
    shadedErrorBar(time_axis_ms, low_effort_mean, low_effort_sem, ...
        {'-', 'Color', color_low, 'LineWidth', 2}, 0);
    
    % Plot threshold lines
    if ~isnan(highThr)
        yline(highThr * 1000, '--', 'HIGH Threshold', 'Color', color_high, ...
            'LineWidth', 1.5, 'FontSize', 20);
    end
    if ~isnan(lowThr)
        yline(lowThr * 1000, '--', 'LOW Threshold', 'Color', color_low, ...
            'LineWidth', 1.5, 'FontSize', 20);
    end
else
    % Fallback: show placeholder with threshold lines only
    if ~isnan(highThr)
        yline(highThr * 1000, '--', 'HIGH Threshold', 'Color', color_high, ...
            'LineWidth', 1.5, 'FontSize', 11);
    end
    if ~isnan(lowThr)
        yline(lowThr * 1000, '--', 'LOW Threshold', 'Color', color_low, ...
            'LineWidth', 1.5, 'FontSize', 20);
    end
    ylim([0, max([highThr, lowThr], [], 'omitnan') * 1200]);
    text(0, mean([highThr, lowThr], 'omitnan') * 500, ...
        'Effort data not available', 'FontSize', 20, 'HorizontalAlignment', 'center');
end

xline(0, '--k', 'Squeeze Onset', 'LineWidth', 1.5, 'FontSize', 15);

xlabel('Time from Squeeze Onset (ms)', 'FontSize', 22);
ylabel('Grip Force (mV)', 'FontSize', 22);
title('Handgrip Effort Level', 'FontSize', 30);
xlim([min(time_axis_ms), max(time_axis_ms)]);

% Auto y-limits to show full data range
if has_effort_data && exist('high_effort_mean', 'var')
    max_force = max([max(high_effort_mean), max(low_effort_mean)], [], 'omitnan');
    ylim([min(-2, min([min(high_effort_mean), min(low_effort_mean)])), max_force * 1.1]);
end
grid on;
set(gca, 'FontSize', 22, 'LineWidth', 1.5)
hold off;


%% Notes 
% Calculate safe time window to avoid overlap
%   - Squeeze to threshold: ~0.5s (fast squeeze)
%   - Threshold to sound: 0.2s (hold time)
%   - Sound to trial end: 0.05s (post-sound hold)
%   - Trial end to next cue: 4.0s (MIN_ITI)
%   - Next cue to next squeeze: ~0.5s (fast reaction)
% Total minimum: 5.25s from squeeze to next squeeze
