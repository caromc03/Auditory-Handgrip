function idxTEnd = detectTEndTangent(idxTPeak, idxRPeak, ecg, samplingrate, doPlot, opts)
% detectTEndTangent  T-wave end via the tangent (Lepeschkin) method.
%
%   idxTEnd = detectTEndTangent(idxTPeak, idxRPeak, ecg, samplingrate)
%   idxTEnd = detectTEndTangent(..., doPlot)
%
%   Classical clinical method:
%     1. On the descending limb of each T-wave find the point of maximum
%        downward slope (largest |dV/dt|, i.e. the inflection point).
%     2. Draw the tangent at that point.
%     3. T-end = intersection of the tangent with the local isoelectric
%        baseline (estimated from a short window between this T-end
%        candidate and the next R-peak).
%
%   This is the de-facto clinical reference used to annotate the CSE and
%   QT databases.  It typically lies BETWEEN the wavelet inflection point
%   (slightly earlier) and the trapezium knee-point (slightly later).
%
%   Inputs / outputs identical to detectTEnd.m so the three methods can
%   be compared.

if nargin < 5, doPlot = false; end
if nargin < 6 || isempty(opts), opts = struct(); end
if ~isnumeric(idxTPeak) || ~isvector(idxTPeak)
    error('detectTEndTangent:InvalidInput', 'idxTPeak must be a numeric vector.');
end
if ~isnumeric(idxRPeak) || ~isvector(idxRPeak)
    error('detectTEndTangent:InvalidInput', 'idxRPeak must be a numeric vector.');
end
if ~isnumeric(ecg) || isempty(ecg) || ~isvector(ecg)
    error('detectTEndTangent:InvalidInput', 'ecg must be a nonempty numeric vector.');
end
if ~isscalar(samplingrate) || samplingrate <= 0
    error('detectTEndTangent:InvalidInput', 'samplingrate must be a positive scalar.');
end

ecg      = ecg(:).';
idxTPeak = idxTPeak(:).';
idxRPeak = idxRPeak(:).';
N        = numel(ecg);
nBeats   = numel(idxTPeak);

idxTEnd       = nan(1, nBeats);
% Window parameters — read from opts, fall back to defaults
pWaveGuard    = ceil(localGetOpt(opts, 'pWaveGuard_ms',   150) / 1000 * samplingrate);
baselineEnd   = ceil(localGetOpt(opts, 'baselineEnd_ms',  200) / 1000 * samplingrate);
baselineWin   = ceil(localGetOpt(opts, 'baselineWin_ms',   30) / 1000 * samplingrate);
maxPostPeak   = ceil(localGetOpt(opts, 'maxPostPeak_ms',  180) / 1000 * samplingrate);
maxPostPeakFrc = localGetOpt(opts, 'maxPostPeakFrc', 0.50);
minPostPeak   = ceil(localGetOpt(opts, 'minPostPeak_ms',   20) / 1000 * samplingrate);

for i = 1:nBeats
    tPeak = idxTPeak(i);
    if isnan(tPeak), continue; end

    if i + 1 <= numel(idxRPeak)
        rNext = idxRPeak(i + 1);
    else
        rNext = N;
    end

    sStart = tPeak + minPostPeak;
    % Limit search to the T-wave descending limb only:
    %   never closer than pWaveGuard ms to next R
    %   never further than min(T+180 ms, T+50 %·(rNext-T))
    rrFracEnd = tPeak + round(maxPostPeakFrc * (rNext - tPeak));
    sEnd   = min([tPeak + maxPostPeak, rrFracEnd, rNext - pWaveGuard, N]);
    if sEnd - sStart < minPostPeak, continue; end

    seg = ecg(sStart:sEnd);
    % First derivative (central difference)
    if numel(seg) < 3, continue; end
    dseg = gradient(seg);

    % Find the most negative slope (steepest descent on the T-tail)
    [minSlope, locMin] = min(dseg);
    if minSlope >= 0
        % T-wave is not descending in this window - skip
        continue;
    end

    inflIdx = sStart + locMin - 1;       % absolute sample of inflection
    inflVal = ecg(inflIdx);

    % Baseline estimate: median amplitude of a 30 ms window in the TP
    % segment, safely before the next P-wave (ends 200 ms before next R).
    blEnd    = min(rNext - baselineEnd, N);
    blStart  = max(blEnd - baselineWin + 1, inflIdx + 1);
    if blEnd <= blStart, continue; end
    baseline = median(ecg(blStart:blEnd));

    % Tangent y = inflVal + minSlope * (x - inflIdx)
    % Solve for x at y = baseline:
    %   x = inflIdx + (baseline - inflVal) / minSlope
    if minSlope == 0, continue; end
    xEnd = inflIdx + (baseline - inflVal) / minSlope;
    xEnd = round(xEnd);

    % Sanity: T-end must lie after inflection and before next P-wave
    if xEnd <= inflIdx, continue; end
    xEnd = min(xEnd, rNext - pWaveGuard);
    if xEnd > N, xEnd = N; end
    if xEnd <= tPeak, continue; end

    idxTEnd(i) = xEnd;
end

if doPlot
    figure, hold on
    plot(ecg, 'Color', [0.4 0.4 0.4])
    plot(idxRPeak, ecg(idxRPeak), 'g^', 'MarkerFaceColor', 'g')
    validT = idxTPeak(~isnan(idxTPeak));
    plot(validT, ecg(validT), 'ro', 'MarkerFaceColor', 'r')
    validE = idxTEnd(~isnan(idxTEnd));
    plot(validE, ecg(validE), 'ms', 'MarkerFaceColor', 'm')
    legend('ECG', 'R-peak', 'T-peak', 'T-end (tangent)')
    title('detectTEndTangent')
end

end

function v = localGetOpt(opts, field, default)
if isfield(opts, field) && ~isempty(opts.(field))
    v = opts.(field);
else
    v = default;
end
end
