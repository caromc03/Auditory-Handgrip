function idxTPeak = detectTPeaks(idxRPeak, ecg, samplingrate, doPlot, opts)
% detectTPeaks  Detect T-peaks in an ECG signal using R-peak locations.
%
%   idxTPeak = detectTPeaks(idxRPeak, ecg, samplingrate)
%   idxTPeak = detectTPeaks(idxRPeak, ecg, samplingrate, doPlot)
%   idxTPeak = detectTPeaks(idxRPeak, ecg, samplingrate, doPlot, opts)
%
%   Returns a vector of length numel(idxRPeak)-1.  Each element holds the
%   sample index of the T-peak that follows the corresponding R-peak, or
%   NaN if no T-peak could be detected in that beat.
%
%   opts fields (all in ms unless noted, defaults match ecgPipelineConfig):
%     .minPostR_ms, .maxPreNextR_ms, .absMaxPostR_ms
%     .fracEarly, .fracLate  (dimensionless fraction of RR)
%     .refractory_ms, .rescueStart_ms, .rescueLate_ms, .minWidth_ms

if nargin < 4
    doPlot = false;
end
if nargin < 5 || isempty(opts), opts = struct(); end
if ~isnumeric(idxRPeak) || ~isvector(idxRPeak)
    error('detectTPeaks:InvalidInput', 'idxRPeak must be a numeric vector.');
end
if ~isnumeric(ecg) || isempty(ecg) || ~isvector(ecg)
    error('detectTPeaks:InvalidInput', 'ecg must be a nonempty numeric vector.');
end
if ~isscalar(samplingrate) || ~isnumeric(samplingrate) || ~isfinite(samplingrate) || samplingrate <= 0
    error('detectTPeaks:InvalidInput', 'samplingrate must be a positive finite scalar.');
end
ecg      = ecg(:).';
idxRPeak = idxRPeak(:).';

if numel(idxRPeak) < 2
    idxTPeak = nan(1, 0);   % proper empty row vector — isvector(nan(1,0)) == true
    if doPlot
        figure, hold on, plot(ecg);
        if ~isempty(idxRPeak)
            plot(idxRPeak, ecg(idxRPeak), 'go')
        end
    end
    return;
end

% Window parameters — read from opts, fall back to validated defaults
minPostR_s    = localGetOpt(opts, 'minPostR_ms',    80)  / 1000;
maxPreNextR_s = localGetOpt(opts, 'maxPreNextR_ms', 50)  / 1000;
absMaxPostR_s = localGetOpt(opts, 'absMaxPostR_ms', 500) / 1000;
fracEarly     = localGetOpt(opts, 'fracEarly',      0.15);
fracLate      = localGetOpt(opts, 'fracLate',       0.55);
refractory_s  = localGetOpt(opts, 'refractory_ms',  120) / 1000;
rescueStart_s = localGetOpt(opts, 'rescueStart_ms', 150) / 1000;
rescueLate_s  = localGetOpt(opts, 'rescueLate_ms',  400) / 1000;
minWidth_s    = localGetOpt(opts, 'minWidth_ms',    40)  / 1000;

minPostR    = ceil(minPostR_s    * samplingrate);
maxPreNextR = ceil(maxPreNextR_s * samplingrate);
absMaxPostR = ceil(absMaxPostR_s * samplingrate);
refractory  = ceil(refractory_s  * samplingrate);
rescueStart = ceil(rescueStart_s * samplingrate);
rescueLate  = ceil(rescueLate_s  * samplingrate);
minWidth    = ceil(minWidth_s    * samplingrate);

N        = numel(ecg);
nBeats   = numel(idxRPeak) - 1;
idxTPeak = nan(1, nBeats);
nMissed  = 0;
nRescued = 0;

for iPeaks = 1:nBeats
    rNow  = idxRPeak(iPeaks);
    rNext = idxRPeak(iPeaks + 1);
    rrLen = rNext - rNow;

    % ----- Primary RR-adaptive window -----
    earlyOff = max(minPostR, round(fracEarly * rrLen));
    lateOff  = min(absMaxPostR, round(fracLate * rrLen));
    sStart   = rNow + earlyOff;
    sEnd     = min(rNow + lateOff, rNext - maxPreNextR);
    sStart   = max(1, sStart);
    sEnd     = min(N, sEnd);

    tPeak = localFindPeak(ecg, sStart, sEnd, minWidth);
    if ~isnan(tPeak) && tPeak < rNow + refractory
        tPeak = NaN;   % refractory violation
    end

    % ----- Re-search fallback -----
    if isnan(tPeak)
        rsStart = rNow + rescueStart;
        rsEnd   = min([rNow + rescueLate, rNow + lateOff, rNext - maxPreNextR]);
        rsStart = max(1, rsStart);
        rsEnd   = min(N, rsEnd);
        if rsEnd - rsStart >= minWidth
            tPeakRescue = localFindPeak(ecg, rsStart, rsEnd, minWidth);
            if ~isnan(tPeakRescue) && tPeakRescue >= rNow + refractory
                tPeak    = tPeakRescue;
                nRescued = nRescued + 1;
            end
        end
    end

    if isnan(tPeak)
        nMissed = nMissed + 1;
    end
    idxTPeak(iPeaks) = tPeak;
end

if nMissed > 0 || nRescued > 0
    fprintf('detectTPeaks: %d / %d beats marked NaN; %d rescued by re-search.\n', ...
        nMissed, nBeats, nRescued);
end

if doPlot
    validT = idxTPeak(~isnan(idxTPeak));
    figure, hold on
    plot(ecg, 'Color', [0.4 0.4 0.4])
    plot(idxRPeak, ecg(idxRPeak), 'g^', 'MarkerFaceColor', 'g', 'DisplayName', 'R-peak')
    plot(validT, ecg(validT), 'ro', 'MarkerFaceColor', 'r', 'DisplayName', 'T-peak')
    legend('show')
    title('ECG - detected R-peaks and T-peaks')
    xlabel('Sample'), ylabel('Amplitude')
end

end

function pk = localFindPeak(ecg, sStart, sEnd, minWidth)
% Return sample index of maximum amplitude in ecg(sStart:sEnd).
% Returns NaN if the window is too narrow OR if the max sits on the
% first/last sample (boundary reject: true peak is outside the window).

pk = NaN;
if sEnd - sStart < minWidth
    return;
end
seg = ecg(sStart:sEnd);
[~, li] = max(seg);
if li == 1 || li == numel(seg)
    return;   % boundary reject
end
pk = sStart + li - 1;

end

function v = localGetOpt(opts, field, default)
if isfield(opts, field) && ~isempty(opts.(field))
    v = opts.(field);
else
    v = default;
end
end
