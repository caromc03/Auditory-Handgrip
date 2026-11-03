function results = runEcgAnalysis(data, opts)
% runEcgAnalysis  Run the full ECG analysis pipeline (thin wrapper).
%
%   results = runEcgAnalysis(data)
%   results = runEcgAnalysis(data, opts)
%
%   Delegates to four step functions:
%
%       Step 1  - runStep1_DetectPeaks       (R, T, three T-end methods; ectopic flagging)
%       Step 1b - detectMissedBeats          (long-gap detection on valid beats only)
%       Step 2  - runStep2_SystoleDiastole   (cardiac phase, isSystole)
%       Step 3  - runStep3_TagHeartRate      (slow / medium / fast labels)
%       Step 4  - runStep4_ComputeHRV        (time, freq, nonlinear HRV)
%
%   For a top-level, didactic entry point see runAnalysis.m.
%
%   Inputs
%   ------
%   data  - numeric ECG row vector, or struct with fields:
%             .ecg          nonempty numeric vector
%             .samplingrate (optional) scalar Hz
%             .time         (optional) time vector of same length as ecg
%   opts  - optional struct (filled from ecgPipelineConfig):
%             .samplingrate, .showPlots, .systoleDefinition, .hrTagging
%
%   Output struct fields:
%     ecg, myTime, samplingrate, options
%     idxRPeak, idxTPeak, idxTEnd, idxTEndTangent, idxTEndWavelet,
%     tEndComparison
%     isNoisyBeat, isEctopicBeat, isValidBeat
%       isValidBeat = false if ectopic OR flanking a missed-beat gap
%     idxRPeakValid, idxTPeakValid
%     diffRT, diffRR, diffTT
%     phase, isSystole, cycleSystole_s, cycleDiastole_s, cycleSystoleFrac
%     beatTagTertile, beatTagAbsolute, hrTagging
%     missedBeats  (struct from detectMissedBeats — on valid beats only)
%     hrv          (struct from runStep4_ComputeHRV)

if nargin < 2
    opts = struct();
end
opts = localDefaultOptions(opts);

[ecg, myTime, samplingrate] = localParseInput(data, opts);

% --- Step 1: peak detection ------------------------------------------
peaks = runStep1_DetectPeaks(ecg, samplingrate, opts);

% --- Step 1b: missed beat detection ----------------------------------
% Pass ALL R-peaks (including ectopics) — ectopics are real detected beats
% that fill time in the sequence.  Passing only valid peaks would create
% artificial gaps at every removed ectopic and generate false positives.
% Instead, post-filter: any gap whose time window contains a known ectopic
% beat is a compensatory pause, not a missed detection, and is removed.
missedBeats = detectMissedBeats(peaks.idxRPeak, myTime, ecg, opts.showPlots);

% Remove gaps that are explained by an ectopic beat falling inside them
if ~isempty(missedBeats.gapIndex) && any(peaks.isEctopicBeat)
    ectopicTimes = myTime(peaks.idxRPeak(peaks.isEctopicBeat));
    keepGap = true(1, numel(missedBeats.gapIndex));
    for k = 1:numel(missedBeats.gapIndex)
        % Any ectopic beat sitting inside this gap → compensatory pause, not missed beat
        if any(ectopicTimes > missedBeats.gapStart_s(k) & ...
               ectopicTimes < missedBeats.gapEnd_s(k))
            keepGap(k) = false;
        end
    end
    fields = fieldnames(missedBeats);
    for f = 1:numel(fields)
        v = missedBeats.(fields{f});
        if isvector(v) && numel(v) == numel(keepGap)
            missedBeats.(fields{f}) = v(keepGap);
        end
    end
    missedBeats.gapIndex = missedBeats.gapIndex(keepGap);
end

% --- Step 2: systole / diastole classification -----------------------
phaseResult = runStep2_SystoleDiastole(ecg, samplingrate, peaks, opts);

% --- Step 3: heart-rate tagging (valid beats only) -------------------
tagging = runStep3_TagHeartRate(peaks.idxRPeak, samplingrate, opts, peaks.isValidBeat);

% --- RT / RR / TT intervals ------------------------------------------
diffRT = computeRtIntervals(peaks.idxRPeak, peaks.idxTPeak, ...
                            myTime, opts.showPlots, peaks.isValidBeat);
diffRR = diff(myTime(peaks.idxRPeak));

% Build a full-length TT vector aligned beat-by-beat (length M-1).
% Only fill positions where both consecutive T-peaks are valid — this
% avoids silently spanning multi-beat gaps when a T-peak is missing.
nT     = numel(peaks.idxTPeak);
diffTT = nan(1, max(0, nT - 1));
for iTT = 1:nT-1
    if ~isnan(peaks.idxTPeak(iTT)) && ~isnan(peaks.idxTPeak(iTT+1))
        diffTT(iTT) = myTime(peaks.idxTPeak(iTT+1)) - myTime(peaks.idxTPeak(iTT));
    end
end

% NaN-fill beat-level intervals for noisy / ectopic beats.
% diffRR(j) spans beats j and j+1 — NaN when either endpoint is invalid.
% diffRT(j) belongs to beat j       — NaN when that beat is invalid.
% diffTT(j) spans beats j and j+1  — NaN when either endpoint is invalid.
iv = peaks.isValidBeat;
diffRR(~iv(1:end-1) | ~iv(2:end)) = NaN;
diffRT(~iv(1:end-1))              = NaN;
if ~isempty(diffTT)
    diffTT(~iv(1:end-1) | ~iv(2:end)) = NaN;
end

% --- Step 4: HRV analysis --------------------------------------------
% Temporarily bundle the minimum fields needed by runStep4_ComputeHRV
tempResults = struct('idxRPeak',    peaks.idxRPeak, ...
                     'myTime',      myTime, ...
                     'isValidBeat', peaks.isValidBeat);
hrvOpts = struct('showPlots', opts.showPlots);
hrv = runStep4_ComputeHRV(tempResults, hrvOpts);

% --- Bundle results --------------------------------------------------
results = struct();
results.myTime       = myTime;
results.ecg          = ecg;
results.samplingrate = samplingrate;

results.idxRPeak        = peaks.idxRPeak;
results.idxTPeak        = peaks.idxTPeak;
results.idxTEnd         = peaks.idxTEnd;          % Trapezium (default)
results.idxTEndTangent  = peaks.idxTEndTangent;   % Tangent / CSE
results.idxTEndWavelet  = peaks.idxTEndWavelet;   % Wavelet / Martinez
results.tEndComparison  = peaks.tEndComparison;
results.isNoisyBeat     = peaks.isNoisyBeat;      % true = beat in noisy ECG window
results.isEctopicBeat   = peaks.isEctopicBeat;    % true = ectopic or compensatory-pause beat
results.isValidBeat     = peaks.isValidBeat;      % false if ectopic OR flanks a missed-beat gap

% Convenience subsets — valid indices only (useful for EEG epoching etc.)
% idxRPeakValid : R-peak sample indices for beats where isValidBeat is true.
% idxTPeakValid : T-peak sample indices where the beat is valid AND
%                 T-peak detection succeeded (non-NaN).  Length may be
%                 less than sum(isValidBeat) when T-peaks are missing.
results.idxRPeakValid   = peaks.idxRPeak(peaks.isValidBeat);
validTMask              = peaks.isValidBeat(1:end-1) & ~isnan(peaks.idxTPeak);
results.idxTPeakValid   = peaks.idxTPeak(validTMask);

results.diffRT          = diffRT;
results.diffRR          = diffRR;
results.diffTT          = diffTT;

results.phase             = phaseResult.phase;
results.isSystole         = phaseResult.isSystole;

% Cycle durations: one per inter-beat interval (length M-1).
% NaN where either bounding beat is invalid.
cycValidity               = iv(1:end-1) & iv(2:end);
cs = phaseResult.cycleSystole_s;   cs(~cycValidity) = NaN;
cd = phaseResult.cycleDiastole_s;  cd(~cycValidity) = NaN;
cf = phaseResult.cycleSystoleFrac; cf(~cycValidity) = NaN;
results.cycleSystole_s    = cs;
results.cycleDiastole_s   = cd;
results.cycleSystoleFrac  = cf;

results.beatTagTertile    = tagging.beatTagTertile;
results.beatTagAbsolute   = tagging.beatTagAbsolute;
results.hrTagging         = tagging.hrTagging;

results.missedBeats       = missedBeats;
results.hrv               = hrv;

results.options           = opts;

end

% =========================================================================

function opts = localDefaultOptions(opts)

cfg = ecgPipelineConfig();
if ~isfield(opts, 'showPlots') || isempty(opts.showPlots)
    opts.showPlots = cfg.showPlots;
end
opts.showPlots = logical(opts.showPlots);
if ~isfield(opts, 'systoleDefinition') || isempty(opts.systoleDefinition)
    opts.systoleDefinition = cfg.systoleDefinition;
end
opts.systoleDefinition = char(opts.systoleDefinition);
if ~isfield(opts, 'rPeak') || isempty(opts.rPeak)
    opts.rPeak = cfg.rPeak;
end
if ~isfield(opts, 'tPeak') || isempty(opts.tPeak)
    opts.tPeak = cfg.tPeak;
end
if ~isfield(opts, 'tEnd') || isempty(opts.tEnd)
    opts.tEnd = cfg.tEnd;
end
if ~isfield(opts, 'tEndTangent') || isempty(opts.tEndTangent)
    opts.tEndTangent = cfg.tEndTangent;
end
if ~isfield(opts, 'tEndWavelet') || isempty(opts.tEndWavelet)
    opts.tEndWavelet = cfg.tEndWavelet;
end
if ~isfield(opts, 'hrTagging') || isempty(opts.hrTagging)
    opts.hrTagging = cfg.hrTagging;
end

end

% =========================================================================

function [ecg, myTime, samplingrate] = localParseInput(data, opts)

if isstruct(data)
    if ~isfield(data, 'ecg')
        error('runEcgAnalysis:InvalidInput', ...
              'Input struct must contain an ecg field.');
    end
    ecg = data.ecg;
    if ~isnumeric(ecg) || isempty(ecg) || ~isvector(ecg)
        error('runEcgAnalysis:InvalidInput', ...
              'ECG data must be a nonempty numeric vector.');
    end
    if isfield(data, 'samplingrate') && ~isempty(data.samplingrate)
        samplingrate = data.samplingrate;
    elseif isfield(opts, 'samplingrate') && ~isempty(opts.samplingrate)
        samplingrate = opts.samplingrate;   % explicit override still accepted
    else
        error('runEcgAnalysis:InvalidInput', ...
              ['Sampling rate not found. Load data with loadEcgFile() which ' ...
               'infers it from the file, or pass opts.samplingrate explicitly.']);
    end
    if isfield(data, 'time') && ~isempty(data.time)
        myTime = data.time;
    else
        myTime = (0:numel(ecg)-1) / samplingrate;
    end
elseif isnumeric(data)
    ecg = data;
    if isempty(ecg) || ~isvector(ecg)
        error('runEcgAnalysis:InvalidInput', ...
              'ECG data must be a nonempty numeric vector.');
    end
    if isfield(opts, 'samplingrate') && ~isempty(opts.samplingrate)
        samplingrate = opts.samplingrate;
    else
        error('runEcgAnalysis:InvalidInput', ...
              ['Sampling rate not found. Pass opts.samplingrate when providing ' ...
               'a raw numeric vector, or use loadEcgFile() which infers it from ' ...
               'the file.']);
    end
    myTime = (0:numel(ecg)-1) / samplingrate;
else
    error('runEcgAnalysis:InvalidInput', ...
          'Input must be an ECG vector or a struct with ecg data.');
end

ecg    = ecg(:).';
myTime = myTime(:).';
if numel(myTime) ~= numel(ecg)
    error('runEcgAnalysis:InvalidInput', ...
          'ECG and time vectors must have the same length.');
end
if any(~isfinite(ecg)) || any(~isfinite(myTime))
    error('runEcgAnalysis:InvalidInput', ...
          'ECG and time vectors must contain finite values only.');
end
if ~isscalar(samplingrate) || ~isnumeric(samplingrate) ...
        || ~isfinite(samplingrate) || samplingrate <= 0
    error('runEcgAnalysis:InvalidInput', ...
          'samplingrate must be a positive finite scalar.');
end

end
