function check_sampling_rates(paths, s)
%% CHECK_SAMPLING_RATES  Handgrip (effort log) and pupil sampling rates for one run.
% Usage:  check_sampling_rates(paths, s)    s = 0 (training run), 1 or 2 (main sessions)

f               = effort_run_files(paths, s);
handgripMatPath = f.gripMat;
pupilCsvClean   = f.pupilCsvClean;

if ~isfile(handgripMatPath)
    error('%s grip mat not found: %s', f.tag, handgripMatPath);
end
if ~isfile(pupilCsvClean)
    error('%s cleaned pupil CSV not found: %s\nRun eyecleaning_handgrip(paths, %d) first.', f.tag, pupilCsvClean, s);
end
fprintf('\n=== SAMPLING RATES: %s ===\n', f.tag);

%% Handgrip: effort log (samples inside the effort gate windows only)
S = load(handgripMatPath, 'data');
data = S.data;
if ~isfield(data, 'effortLog') || ~isfield(data.effortLog, 't_task') || numel(data.effortLog.t_task) < 2
    fprintf('  HANDGRIP: no effort log samples in this file.\n');
    handgrip_sampling_rate = NaN; handgrip_mean_interval = NaN;
else
    handgrip_time_diffs = diff(double(data.effortLog.t_task(:)));

    % Remove gaps (between gate windows / trials): anything above this is not a sampling interval
    THRESHOLD_SEC = 0.1;
    handgrip_normal_intervals = handgrip_time_diffs(handgrip_time_diffs > 0 & handgrip_time_diffs < THRESHOLD_SEC);
    handgrip_gaps             = handgrip_time_diffs(handgrip_time_diffs >= THRESHOLD_SEC);

    handgrip_mean_interval   = mean(handgrip_normal_intervals);
    handgrip_median_interval = median(handgrip_normal_intervals);
    handgrip_sampling_rate   = 1 / handgrip_mean_interval;

    fprintf('  HANDGRIP INTERVALS (effort log, %d samples, %d gate windows):\n', numel(data.effortLog.t_task), numel(handgrip_gaps) + 1);
    fprintf('  Mean:   %.4f seconds (%.1f ms)\n', handgrip_mean_interval, handgrip_mean_interval * 1000);
    fprintf('  Median: %.4f seconds (%.1f ms)\n', handgrip_median_interval, handgrip_median_interval * 1000);
    fprintf('  Range:  %.4f to %.4f seconds\n', min(handgrip_normal_intervals), max(handgrip_normal_intervals));
    fprintf('  Sample Rate: %.2f Hz\n', handgrip_sampling_rate);
end

% Continuous effort (release screen, ITI, fixation ...) uses the same sampler; report it too.
if isfield(data, 'continuousEffort') && isfield(data.continuousEffort, 't_task') && numel(data.continuousEffort.t_task) > 2
    ce_diffs = diff(double(data.continuousEffort.t_task(:)));
    ce_ok    = ce_diffs(ce_diffs > 0 & ce_diffs < 0.1);
    if ~isempty(ce_ok)
        fprintf('  CONTINUOUS EFFORT: %d samples, median interval %.1f ms (%.2f Hz)\n', ...
            numel(data.continuousEffort.t_task), median(ce_ok) * 1000, 1 / mean(ce_ok));
    end
end

%% Pupil
pupilData = readtable(pupilCsvClean);
if ~ismember('time', pupilData.Properties.VariableNames)
    error('No "time" column found in pupil CSV!');
end
pupil_time_ms = double(pupilData.time);

% Time differences (ms -> s); keep only normal sampling intervals (< 10 ms for 1000 Hz data)
pupil_time_diffs = diff(pupil_time_ms) / 1000;
PUPIL_THRESHOLD_SEC = 0.01;
pupil_normal_intervals = pupil_time_diffs(pupil_time_diffs > 0 & pupil_time_diffs < PUPIL_THRESHOLD_SEC);
pupil_gaps             = pupil_time_diffs(pupil_time_diffs >= PUPIL_THRESHOLD_SEC);

pupil_mean_interval   = mean(pupil_normal_intervals);
pupil_median_interval = median(pupil_normal_intervals);
pupil_sampling_rate   = 1 / pupil_mean_interval;

fprintf('  PUPIL SAMPLING RATE (%d samples, %d gaps >= %d ms):\n', numel(pupil_time_ms), numel(pupil_gaps), PUPIL_THRESHOLD_SEC * 1000);
fprintf('  Mean:   %.4f seconds (%.2f ms)\n', pupil_mean_interval, pupil_mean_interval * 1000);
fprintf('  Median: %.4f seconds (%.2f ms)\n', pupil_median_interval, pupil_median_interval * 1000);
fprintf('  Range:  %.4f to %.4f seconds\n', min(pupil_normal_intervals), max(pupil_normal_intervals));
fprintf('  Sampling Rate: %.2f Hz\n', pupil_sampling_rate);

%% Summary
fprintf('  SUMMARY (%s)\n', f.tag);
fprintf('Handgrip:  %.2f Hz (%.1f ms per sample)\n', handgrip_sampling_rate, handgrip_mean_interval * 1000);
fprintf('Pupil:     %.2f Hz (%.2f ms per sample)\n', pupil_sampling_rate, pupil_mean_interval * 1000);
if isfinite(handgrip_sampling_rate)
    fprintf('\nSampling ratio: %.1f pupil samples per handgrip sample\n', pupil_sampling_rate / handgrip_sampling_rate);
end
end
