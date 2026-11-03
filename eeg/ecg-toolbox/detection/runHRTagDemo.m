%% runHRTagDemo.m
%
% Demo for tagBeatsByHeartRate.  Runs the full ECG pipeline on a real
% .mat file (or a synthetic demo signal), then classifies every beat
% as slow / medium / fast according to its local (smoothed) HR.
%
% Two recommended modes:
%   (1) TERTILE — within-subject balanced thirds.  Use when you want
%       equal-sized trial groups *per subject*; band edges are subject-
%       specific so 'fast' for one person may be 'slow' for another.
%   (2) ABSOLUTE — fixed bpm thresholds shared across subjects.  Use when
%       you want absolute HR categories that are physiologically defined
%       (e.g. clinical brady < 60, normo 60-80, tachy > 80 bpm) and that
%       are directly comparable between subjects.
%
% Set FILE_NAME below (just the filename); leave '' to use the synthetic demo signal.
% The full path is resolved via cfg.paths.rawData in ecgPipelineConfig.m.
% -------------------------------------------------------------------------

FILE_NAME       = 'sub-EP042_task-avoid_eeg_ecg.mat';

% Cross-subject absolute HR bands (bpm).  Edit to match your population.
% Two inner edges define three bands: < EDGE1 / EDGE1..EDGE2 / > EDGE2.
ABSOLUTE_EDGES  = [70 95];

clearvars -except FILE_NAME ABSOLUTE_EDGES; close all; clc;
addpath(fileparts(mfilename('fullpath')));

cfg = ecgPipelineConfig();
if isempty(FILE_NAME)
    FILE_PATH = '';
else
    FILE_PATH = fullfile(cfg.paths.rawData, FILE_NAME);
end

%% 1 — Load data and run the pipeline
if isempty(FILE_PATH)
    fprintf('=== Using synthetic demo signal ===\n');
    data = generateDemoEcg(1);
    opts = struct('showPlots', false);
else
    fprintf('=== Loading %s ===\n', FILE_PATH);
    data = loadEcgFile(FILE_PATH);
    opts = struct('showPlots', false, 'samplingrate', data.samplingrate);
end
results = runEcgAnalysis(data, opts);
fprintf('  detected %d R-peaks, fs = %.0f Hz, duration = %.1f s\n', ...
    numel(results.idxRPeak), results.samplingrate, ...
    numel(results.ecg) / results.samplingrate);

%% 2 — Tag each beat by local HR
fprintf('\n=== TERTILE classification (within-subject balanced thirds) ===\n');
tagTertile = tagBeatsByHeartRate(results.idxRPeak, results.samplingrate, ...
    struct('method',         'tertile', ...
           'smoothWindow_s', 30, ...
           'smoothMethod',   'median', ...
           'ecg',            results.ecg, ...
           'myTime',         results.myTime, ...
           'doPlot',         true));

fprintf('\n=== ABSOLUTE classification (cross-subject bpm bands: <%g / %g-%g / >%g) ===\n', ...
        ABSOLUTE_EDGES(1), ABSOLUTE_EDGES(1), ABSOLUTE_EDGES(2), ABSOLUTE_EDGES(2));
tagAbs = tagBeatsByHeartRate(results.idxRPeak, results.samplingrate, ...
    struct('method',         'absolute', ...
           'absoluteEdges',  ABSOLUTE_EDGES, ...
           'smoothWindow_s', 30, ...
           'smoothMethod',   'median', ...
           'ecg',            results.ecg, ...
           'myTime',         results.myTime, ...
           'doPlot',         true));

%% 3 — Example: select trials by HR band
%
% Each tag* struct carries:
%   .beatTimes_s   time of the second R-peak of each RR pair
%   .beatTag       categorical (slow/medium/fast) — use directly to index
%   .beatTagIdx    numeric 1..nBands
%
% Typical use: align trial events to beat times, then split by tag.

isSlow   = tagTertile.beatTag == 'slow';
isMedium = tagTertile.beatTag == 'medium';
isFast   = tagTertile.beatTag == 'fast';

fprintf('\nExample selection (tertile):\n');
fprintf('  slow   beats: %d   first at t = %.2f s\n', sum(isSlow),   ...
    tagTertile.beatTimes_s(find(isSlow,   1, 'first')));
fprintf('  medium beats: %d   first at t = %.2f s\n', sum(isMedium), ...
    tagTertile.beatTimes_s(find(isMedium, 1, 'first')));
fprintf('  fast   beats: %d   first at t = %.2f s\n', sum(isFast),   ...
    tagTertile.beatTimes_s(find(isFast,   1, 'first')));

fprintf('\nTo tag your trials:\n');
fprintf('  1. For each trial event at time t_event, find the nearest beat:\n');
fprintf('       [~, iBeat] = min(abs(tagTertile.beatTimes_s - t_event));\n');
fprintf('  2. Read tagTertile.beatTag(iBeat) to get the HR-band label.\n');

%% 4 — Side-by-side comparison of both classifications
fprintf('\n=== Side-by-side comparison (tertile vs absolute) ===\n');
compareHRTaggings(tagTertile, tagAbs, ...
    results.idxRPeak, results.samplingrate, ...
    results.ecg, results.myTime, ...
    'Tertile (within-subject)', ...
    sprintf('Absolute (<%g / %g-%g / >%g bpm)', ...
            ABSOLUTE_EDGES(1), ABSOLUTE_EDGES(1), ABSOLUTE_EDGES(2), ABSOLUTE_EDGES(2)));
