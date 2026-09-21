function check_sampling_rates(paths, s)
%% Check Sampling Rates - Handgrip and Pupil Data
% Usage: check_sampling_rates(paths, s)  where s = 1 or 2

handgripMatPath = paths.gripMat{s};
pupilCsvClean   = paths.pupilCsvClean{s};

%% Load data and calculate sample rate
load(handgripMatPath);

% Get time differences (in seconds)
handgrip_time_diffs = diff(data.effortLog.t_task);

% Remove outliers (gaps between trials/conditions)
THRESHOLD_SEC = 0.1;  % Anything above this is a gap, not sampling interval
handgrip_normal_intervals = handgrip_time_diffs(handgrip_time_diffs < THRESHOLD_SEC);
handgrip_gaps = handgrip_time_diffs(handgrip_time_diffs >= THRESHOLD_SEC);

handgrip_mean_interval = mean(handgrip_normal_intervals);
handgrip_median_interval = median(handgrip_normal_intervals);
handgrip_sampling_rate = 1 / handgrip_mean_interval;

fprintf('  HANDGRIP INTERVALS:\n'); 
fprintf('  Mean:   %.4f seconds (%.1f ms)\n', handgrip_mean_interval, handgrip_mean_interval * 1000);
fprintf('  Median: %.4f seconds (%.1f ms)\n', handgrip_median_interval, handgrip_median_interval * 1000);
fprintf('  Range:  %.4f to %.4f seconds\n', min(handgrip_normal_intervals), max(handgrip_normal_intervals));
fprintf('  Sample Rate: %.2f Hz\n', handgrip_sampling_rate);

%% puil data
pupilData = readtable(pupilCsvClean);

% Time column (ms)
if ismember('time', pupilData.Properties.VariableNames)
    pupil_time_ms = pupilData.time;
else
    error('No "time" column found in pupil CSV!');
end

% Calculate time differences (convert ms to seconds)
pupil_time_diffs = diff(pupil_time_ms) / 1000;  % Convert ms to seconds

% Remove outliers (gaps between trials/conditions)
% Keep only normal sampling intervals (< 0.01 sec = 10 ms for 1000 Hz data)
PUPIL_THRESHOLD_SEC = 0.01;  % 10 ms threshold
pupil_normal_intervals = pupil_time_diffs(pupil_time_diffs < PUPIL_THRESHOLD_SEC);
pupil_gaps = pupil_time_diffs(pupil_time_diffs >= PUPIL_THRESHOLD_SEC);

% Calculate sampling rate from normal intervals only
pupil_mean_interval = mean(pupil_normal_intervals);
pupil_median_interval = median(pupil_normal_intervals);
pupil_sampling_rate = 1 / pupil_mean_interval;


fprintf('  PUPIL SAMPLING RATE:\n'); 
fprintf('  Mean:   %.4f seconds (%.2f ms)\n', pupil_mean_interval, pupil_mean_interval * 1000);
fprintf('  Median: %.4f seconds (%.2f ms)\n', pupil_median_interval, pupil_median_interval * 1000);
fprintf('  Range:  %.4f to %.4f seconds\n', min(pupil_normal_intervals), max(pupil_normal_intervals));
fprintf('  Sampling Rate: %.2f Hz\n', pupil_sampling_rate);

%% summary 
fprintf('  SUMMARY\n');
fprintf('Handgrip:  %.2f Hz (%.1f ms per sample)\n', handgrip_sampling_rate, handgrip_mean_interval * 1000);
fprintf('Pupil:     %.2f Hz (%.2f ms per sample)\n', pupil_sampling_rate, pupil_mean_interval * 1000);
fprintf('\nSampling ratio: %.1f pupil samples per handgrip sample\n', pupil_sampling_rate / handgrip_sampling_rate);

end