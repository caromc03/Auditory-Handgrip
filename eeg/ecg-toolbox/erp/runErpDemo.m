%% runErpDemo.m
%
% Demo script for the ERP-style condition comparison analysis.
%
% This script shows how to:
%   1. Run the standard ECG pipeline (runEcgAnalysis)
%   2. Define experimental conditions by their time windows
%   3. Call runErpAnalysis to compare cardiac parameters across conditions
%
% The condition timing format is a struct array where each element
% represents one experimental condition and contains:
%   .label    — name string
%   .onsets   — vector of block start times (seconds)
%   .offsets  — vector of block end times   (seconds)
%
% Multiple blocks of the same condition are pooled together.
%
% -------------------------------------------------------------------------

FILE_NAME  = 'sub-EF053_task-avoid_eeg_ecg.mat';
SHOW_PLOTS = true;

clearvars -except FILE_NAME SHOW_PLOTS; close all; clc;

% Add all toolbox subfolders to path
root = fileparts(mfilename('fullpath'));
root = fileparts(root);   % step up from erp/ to toolbox root
addpath(root);
addpath(fullfile(root, 'detection'));
addpath(fullfile(root, 'systole'));
addpath(fullfile(root, 'hrgroup'));
addpath(fullfile(root, 'hrv'));
addpath(fullfile(root, 'erp'));
addpath(fullfile(root, 'utils'));

cfg = ecgPipelineConfig();

%% Step 1 — Load ECG
fprintf('=== Loading ECG ===\n');
data    = loadEcgFile(fullfile(cfg.paths.rawData, FILE_NAME));
totalDur = numel(data.ecg) / data.samplingrate;
fprintf('  Total duration: %.1f s\n', totalDur);

%% Step 2 — Run full ECG pipeline
fprintf('\n=== Running ECG pipeline ===\n');
opts    = struct('showPlots', false);
results = runEcgAnalysis(data, opts);

%% Step 3 — Define conditions
%
% Edit these time windows to match your experimental design.
% Here we create two dummy conditions that split the recording in half
% so the demo works on any dataset without a real condition file.
%
% In real usage, load your condition timing from a log file, e.g.:
%   logData = readtable('my_experiment_log.csv');
%   conditions(1).label   = 'Fear';
%   conditions(1).onsets  = logData.fearOnset;
%   conditions(1).offsets = logData.fearOffset;

midPoint = totalDur / 2;

conditions(1).label   = 'First half';
conditions(1).onsets  = 0;
conditions(1).offsets = midPoint;

conditions(2).label   = 'Second half';
conditions(2).onsets  = midPoint;
conditions(2).offsets = totalDur;

%% Step 4 — Run ERP condition comparison
fprintf('\n=== Running ERP analysis ===\n');
erpOpts = struct( ...
    'epochPre_s',  0.2,        ...   % 200 ms before R-peak
    'epochPost_s', 0.6,        ...   % 600 ms after R-peak
    'showPlots',   SHOW_PLOTS, ...
    'alpha',       0.05);

erpResults = runErpAnalysis(results, conditions, erpOpts);

fprintf('\n=== Demo complete ===\n');
fprintf('erpResults has %d conditions.\n', erpResults.nCond);
fprintf('Access per-condition data via erpResults.erp(c).*\n');
fprintf('Access statistics via erpResults.stats(p).*\n');
