function missed = detectMissedBeats(idxRPeak, myTime, ecg, doPlot)
% detectMissedBeats  Identify R-R gaps that suggest a missed beat detection.
%
%   missed = detectMissedBeats(idxRPeak, myTime)
%   missed = detectMissedBeats(idxRPeak, myTime, ecg)
%   missed = detectMissedBeats(idxRPeak, myTime, ecg, doPlot)
%
%   Detection principle
%   -------------------
%   Computes the R-R interval sequence and flags any gap that is >= 1.8x
%   the median R-R interval.  Such a gap most likely contains one (or more)
%   beats that the R-peak detector failed to find.
%
%   For every flagged gap the estimated position of the missing beat is
%   interpolated at the midpoint of the gap.  When the raw ECG is provided
%   the actual local maximum near that midpoint is returned instead.
%
%   Inputs
%   ------
%   idxRPeak  - 1xN integer vector of R-peak sample indices (from detectRPeaks)
%   myTime    - 1xM time axis in seconds (same length as ECG)
%   ecg       - (optional) raw ECG signal; enables local-max refinement
%   doPlot    - (optional) logical, default true
%
%   Output
%   ------
%   missed struct fields:
%     .gapIndex      index into idxRPeak of the R-peak BEFORE the gap (1 x K)
%     .gapStart_s    time of the R-peak before the gap (s)            (1 x K)
%     .gapEnd_s      time of the R-peak after  the gap (s)            (1 x K)
%     .gapDuration_s duration of the gap (s)                          (1 x K)
%     .estimatedIdx  estimated sample index of the missing beat        (1 x K)
%     .estimatedTime estimated time of the missing beat (s)            (1 x K)
%     .medianRR_s    median R-R interval used as reference (scalar)
%     .threshold     detection threshold (= 1.8 x medianRR_s)

if nargin < 3, ecg    = []; end
if nargin < 4, doPlot = true; end

if ~isnumeric(idxRPeak) || ~isvector(idxRPeak)
    error('detectMissedBeats:InvalidInput', 'idxRPeak must be a numeric vector.');
end
if ~isnumeric(myTime) || isempty(myTime) || ~isvector(myTime)
    error('detectMissedBeats:InvalidInput', 'myTime must be a nonempty numeric vector.');
end
if ~isempty(ecg) && (~isnumeric(ecg) || ~isvector(ecg) || numel(ecg) ~= numel(myTime))
    error('detectMissedBeats:InvalidInput', 'ecg must be a numeric vector of same length as myTime.');
end

idxRPeak = idxRPeak(:).';
myTime   = myTime(:).';

% Guard: need at least 2 R-peaks to compute any interval
if numel(idxRPeak) < 2
    missed = localEmptyResult();
    missed.medianRR_s = NaN;
    missed.threshold  = NaN;
    fprintf('detectMissedBeats: fewer than 2 R-peaks — no intervals to analyse.\n');
    return;
end

%% Compute R-R intervals and detection threshold
rrIntervals = diff(myTime(idxRPeak));   % seconds between consecutive R-peaks
medianRR    = median(rrIntervals);
threshold   = 1.8 * medianRR;

%% Find gaps exceeding the threshold
gapMask = rrIntervals >= threshold;
gapIdx  = find(gapMask);               % indices into idxRPeak (beat before gap)

missed             = localEmptyResult();
missed.medianRR_s  = medianRR;
missed.threshold   = threshold;

if isempty(gapIdx)
    fprintf('detectMissedBeats: no missed beats detected (threshold %.3f s).\n', threshold);
    return;
end

%% For each gap: interpolate or refine estimated beat position
nGaps          = numel(gapIdx);
gapStart_s     = zeros(1, nGaps);
gapEnd_s       = zeros(1, nGaps);
gapDuration_s  = zeros(1, nGaps);
estimatedIdx   = zeros(1, nGaps);
estimatedTime  = zeros(1, nGaps);

searchRadius = round(0.08 / median(diff(myTime)));   % ±80 ms window

for k = 1:nGaps
    i           = gapIdx(k);
    tStart      = myTime(idxRPeak(i));
    tEnd        = myTime(idxRPeak(i + 1));
    tMid        = (tStart + tEnd) / 2;

    gapStart_s(k)    = tStart;
    gapEnd_s(k)      = tEnd;
    gapDuration_s(k) = tEnd - tStart;

    % Midpoint sample index
    [~, midIdx] = min(abs(myTime - tMid));

    if ~isempty(ecg)
        % Refine: find local max near midpoint within ±80 ms
        searchStart = max(1,             midIdx - searchRadius);
        searchEnd   = min(numel(myTime), midIdx + searchRadius);
        [~, localOff]  = max(ecg(searchStart:searchEnd));
        refinedIdx     = searchStart + localOff - 1;
        estimatedIdx(k)  = refinedIdx;
        estimatedTime(k) = myTime(refinedIdx);
    else
        estimatedIdx(k)  = midIdx;
        estimatedTime(k) = tMid;
    end
end

missed.gapIndex      = gapIdx;
missed.gapStart_s    = gapStart_s;
missed.gapEnd_s      = gapEnd_s;
missed.gapDuration_s = gapDuration_s;
missed.estimatedIdx  = estimatedIdx;
missed.estimatedTime = estimatedTime;

%% Report
fprintf('detectMissedBeats: %d gap(s) found (median RR = %.3f s, threshold = %.3f s)\n', ...
    nGaps, medianRR, threshold);
for k = 1:nGaps
    nMissed = round(gapDuration_s(k) / medianRR) - 1;
    fprintf('  Gap %d: t = %.3f – %.3f s  (%.3f s,  ~%d missed beat(s))  estimated at t = %.3f s\n', ...
        k, gapStart_s(k), gapEnd_s(k), gapDuration_s(k), nMissed, estimatedTime(k));
end

%% Plot
if doPlot && ~isempty(ecg)
    localPlot(idxRPeak, myTime, ecg, gapIdx, missed);
end

end

% -------------------------------------------------------------------------

function missed = localEmptyResult()
missed = struct( ...
    'gapIndex',      [], ...
    'gapStart_s',    [], ...
    'gapEnd_s',      [], ...
    'gapDuration_s', [], ...
    'estimatedIdx',  [], ...
    'estimatedTime', [], ...
    'medianRR_s',    [], ...
    'threshold',     []);
end

% -------------------------------------------------------------------------

function localPlot(idxRPeak, myTime, ecg, gapIdx, missed)

figure, hold on
plot(myTime, ecg, 'Color', [0.6 0.6 0.6], 'DisplayName', 'ECG')
plot(myTime(idxRPeak), ecg(idxRPeak), 'g^', ...
    'MarkerFaceColor', 'g', 'DisplayName', 'Detected R-peaks')

if ~isempty(gapIdx)
    % Shade each gap region
    for k = 1:numel(missed.gapIndex)
        yLim = [min(ecg) max(ecg)];
        xPatch = [missed.gapStart_s(k) missed.gapEnd_s(k) ...
                  missed.gapEnd_s(k)   missed.gapStart_s(k)];
        yPatch = [yLim(1) yLim(1) yLim(2) yLim(2)];
        patch(xPatch, yPatch, [1 0.85 0.85], ...
            'FaceAlpha', 0.5, 'EdgeColor', 'none', 'HandleVisibility', 'off')
    end
    % Estimated missing beat positions
    plot(missed.estimatedTime, ecg(missed.estimatedIdx), 'rv', ...
        'MarkerSize', 10, 'MarkerFaceColor', 'r', 'DisplayName', 'Estimated missed beat')
end

legend('show', 'Location', 'best')
xlabel('Time (s)'), ylabel('Amplitude')
title(sprintf('Missed beat detection  —  %d gap(s) found', numel(gapIdx)))

end
