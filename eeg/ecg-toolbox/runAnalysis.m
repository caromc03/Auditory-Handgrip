%% runAnalysis.m
%
% Master entry point for the full ECG analysis pipeline.
%
% Usage
% -----
%   1. Set FILE_NAME to the filename inside data/raw/.
%   2. Run this script (F5 in MATLAB / VS Code).
%
% Pipeline steps
% --------------
%   Step 1 — Load ECG file and auto-detect signal, time axis, sampling rate
%   Step 2 — R-peak and T-peak detection; three T-end methods  ┐
%   Step 2b— Missed beat detection                              │ inside
%   Step 3 — Cardiac phase classification (systole / diastole)  │ runEcgAnalysis
%   Step 4 — Heart-rate tagging (slow / medium / fast)          │
%   Step 5 — HRV analysis (time-domain, Poincaré, freq, SampEn)┘
%   Step 6 — Save results (MAT + CSV)
%   Step 7 — Summary plots (ECG overview, HR distribution)
%
% Folder structure
% ----------------
%   runAnalysis.m          ← this file (master entry point)
%   ecgPipelineConfig.m    ← central parameter config
%   runEcgAnalysis.m       ← pipeline orchestrator (Steps 2-4)
%   loadEcgFile.m          ← data loader
%   saveEcgResults.m       ← result exporter
%   detection/             ← R/T-peak detectors, missed-beat detector
%   systole/               ← cardiac phase computation
%   hrgroup/               ← HR tagging
%   hrv/                   ← HRV metrics (runStep4_ComputeHRV.m + bundled robust_hrv-main/)
%   data/raw/              ← input .mat files
%   data/results/          ← output .mat and .csv files
% -------------------------------------------------------------------------

FILE_NAME    = 'sub-EF053_task-avoid_eeg_ecg.mat';   % filename inside data/raw/
SHOW_PLOTS   = true;
SAVE_RESULTS = [];   % [] = use cfg.saveResults from ecgPipelineConfig; true/false overrides

% -------------------------------------------------------------------------
clearvars -except FILE_NAME SHOW_PLOTS SAVE_RESULTS; close all; clc;

% Add toolbox root to the path; ecgPipelineConfig() then adds every
% subfolder (single source of truth — see Section 11 of that file).
root = fileparts(mfilename('fullpath'));
addpath(root);

cfg       = ecgPipelineConfig();
FILE_PATH = fullfile(cfg.paths.rawData, FILE_NAME);

% Resolve save flag: local override wins; fallback to config default
if isempty(SAVE_RESULTS)
    SAVE_RESULTS = cfg.saveResults;
end

%% Step 1 — Load file
data = loadEcgFile(FILE_PATH);

%% Steps 2-4 — Peak detection, cardiac phase, HR tagging
fprintf('=== ECG analysis: %s ===\n', FILE_NAME);
opts    = struct('showPlots', SHOW_PLOTS);
results = runEcgAnalysis(data, opts);

fprintf('  R-peaks=%d  T-peaks=%d  valid=%d/%d  meanRR=%.3fs  meanRT=%.3fs  missed=%d\n', ...
    numel(results.idxRPeak), numel(results.idxTPeak), ...
    sum(results.isValidBeat), numel(results.isValidBeat), ...
    mean(results.diffRR,'omitnan'), mean(results.diffRT,'omitnan'), ...
    numel(results.missedBeats.gapIndex));

%% Step 5 — HRV (printed by runStep4_ComputeHRV above)

%% Step 6 — Save results
% Derive prefix from filename, e.g. sub-EF053_task-avoid_eeg_ecg.mat → 'EF053'
[~, srcName] = fileparts(FILE_PATH);
tok = regexp(srcName, '(?i)sub-([A-Za-z]{2}\d+)', 'tokens', 'once');
filePrefix = ternary(~isempty(tok), tok{1}, srcName);

if SAVE_RESULTS
    fprintf('\n=== Step 6: Saving results ===\n');
    outDir     = cfg.paths.results;
    savedFiles = saveEcgResults(results, outDir, filePrefix); %#ok<NASGU>
    fprintf('  Results written to: %s\n', outDir);
else
    fprintf('\n=== Step 6: Saving skipped (SAVE_RESULTS = false) ===\n');
end

%% Step 7 — Heart-rate summary plot
if SHOW_PLOTS
    fprintf('\n=== Step 7: HR summary plot ===\n');
    heartrateplot(results);
end

fprintf('\n=== Analysis complete ===\n');

% =========================================================================
% Local helpers
% =========================================================================

function out = ternary(cond, a, b)
    if cond, out = a; else, out = b; end
end
