function tagging = runStep3_TagHeartRate(idxRPeak, samplingrate, opts, isValidBeat)
% runStep3_TagHeartRate  Step 3 of the ECG pipeline: HR-band tagging.
%
%   tagging = runStep3_TagHeartRate(idxRPeak, samplingrate, opts)
%   tagging = runStep3_TagHeartRate(idxRPeak, samplingrate, opts, isValidBeat)
%
%   Classifies every beat as 1=slow / 2=medium / 3=fast using two methods
%   in parallel:
%     * Tertile  — within-subject balanced thirds of the smoothed HR.
%     * Absolute — fixed bpm thresholds (opts.hrTagging.absolute.edges).
%
%   When isValidBeat is supplied, HR is computed on valid beats only.
%   Noisy / ectopic beats receive NaN tags and do not distort the smoothed
%   HR series or the tertile boundaries.
%
%   Both label vectors have length numel(idxRPeak). Invalid beats and the
%   first valid beat (no preceding RR) receive NaN.
%
%   Output struct
%   -------------
%   tagging.beatTagTertile    1 x M numeric  (NaN/1/2/3)
%   tagging.beatTagAbsolute   1 x M numeric  (NaN/1/2/3)
%   tagging.hrTagging.tertile    full struct from tagBeatsByHeartRate
%   tagging.hrTagging.absolute   full struct from tagBeatsByHeartRate
%   tagging.hrTagging.config     copy of opts.hrTagging

nR    = numel(idxRPeak);
cfgHR = opts.hrTagging;

if nargin < 4 || isempty(isValidBeat)
    isValidBeat = true(1, nR);
end
isValidBeat = isValidBeat(:).';     % ensure row vector

% HR is computed on valid beats only; tags are mapped back to full length.
validIdx    = find(isValidBeat);
idxRPeakVal = idxRPeak(validIdx);
nVal        = numel(idxRPeakVal);

beatTagTertile  = nan(1, nR);
beatTagAbsolute = nan(1, nR);
hrTagging       = struct('tertile', [], 'absolute', [], 'config', cfgHR);

if nVal < 2
    tagging = struct('beatTagTertile',  beatTagTertile, ...
                     'beatTagAbsolute', beatTagAbsolute, ...
                     'hrTagging',       hrTagging);
    return;
end

baseOpts = struct( ...
    'smoothWindow_s', cfgHR.smoothWindow_s, ...
    'smoothMethod',   cfgHR.smoothMethod, ...
    'labels',         {cfgHR.labels}, ...
    'doPlot',         false);

% Tertile (within-subject balanced thirds)
if isfield(cfgHR, 'tertile') && isfield(cfgHR.tertile, 'enabled') ...
        && cfgHR.tertile.enabled
    o          = baseOpts;
    o.method   = 'tertile';
    tagT       = tagBeatsByHeartRate(idxRPeakVal, samplingrate, o);
    hrTagging.tertile           = tagT;
    beatTagTertile(validIdx(2:end)) = tagT.beatTagIdx;   % first valid beat has no preceding RR → stays NaN
end

% Absolute (fixed bpm thresholds)
if isfield(cfgHR, 'absolute') && isfield(cfgHR.absolute, 'enabled') ...
        && cfgHR.absolute.enabled
    o               = baseOpts;
    o.method        = 'absolute';
    o.absoluteEdges = cfgHR.absolute.edges;
    tagA            = tagBeatsByHeartRate(idxRPeakVal, samplingrate, o);
    hrTagging.absolute              = tagA;
    beatTagAbsolute(validIdx(2:end)) = tagA.beatTagIdx;
end

tagging = struct('beatTagTertile',  beatTagTertile, ...
                 'beatTagAbsolute', beatTagAbsolute, ...
                 'hrTagging',       hrTagging);

end
