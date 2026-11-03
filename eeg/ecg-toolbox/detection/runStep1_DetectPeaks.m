function peaks = runStep1_DetectPeaks(ecg, samplingrate, opts)
% runStep1_DetectPeaks  Step 1 of the ECG pipeline: peak detection.
%
%   peaks = runStep1_DetectPeaks(ecg, samplingrate, opts)
%
%   All tunable parameters are read from opts (filled from ecgPipelineConfig):
%     opts.showPlots      — show the combined overlay plot
%     opts.rPeak.*        — R-peak detector settings
%     opts.tPeak.*        — T-peak search window settings
%     opts.tEnd.*         — T-end (Trapezium) settings
%     opts.tEndTangent.*  — T-end (Tangent) settings
%     opts.tEndWavelet.*  — T-end (Wavelet) settings
%
%   Detects:
%     - R-peaks                      (detectRPeaks)
%     - T-peaks                      (detectTPeaks, RR-adaptive)
%     - T-end via three methods:
%         * Trapezium — true knee of repolarisation  (Vazquez 2011)
%         * Tangent   — clinical CSE standard        (Lepeschkin)
%         * Wavelet   — MODWT inflection point       (Martinez 2004)
%
%   Output struct
%   -------------
%   peaks.idxRPeak        R-peak sample indices           (1 x M)
%   peaks.idxTPeak        T-peak sample indices           (1 x M-1)
%   peaks.idxTEnd         T-end (Trapezium, default)      (1 x M-1)
%   peaks.idxTEndTangent  T-end (Tangent)                 (1 x M-1)
%   peaks.idxTEndWavelet  T-end (Wavelet)                 (1 x M-1)
%   peaks.tEndComparison  wavelet-vs-trapezium agreement stats
%   peaks.haveWavelet     logical — Wavelet Toolbox available
%   peaks.isNoisyBeat     logical (1×M) — signal-power outlier window
%   peaks.isEctopicBeat   logical (1×M) — RR-interval outlier (ectopic or compensatory pause)
%   peaks.isValidBeat     logical (1×M) — ~isNoisyBeat & ~isEctopicBeat; use for statistics

if nargin < 3 || isempty(opts), opts = struct(); end
showPlots = localGetOpt(opts, 'showPlots', false);

ecg = ecg(:).';

% --- R-peaks -----------------------------------------------------------
rOpts = localGetOpt(opts, 'rPeak', struct());
idxRPeak = detectRPeaks(ecg, samplingrate, rOpts);

% --- T-peaks -----------------------------------------------------------
tOpts = localGetOpt(opts, 'tPeak', struct());
idxTPeak = detectTPeaks(idxRPeak, ecg, samplingrate, false, tOpts);

% --- T-end: three independent methods ---------------------------------
%
%   (1) Trapezium  (Vazquez-Seisdedos 2011)
%       Knee point of the descending T-limb.  Closest to the physiological
%       end of repolarisation.  Used as the default systole/diastole boundary.
%
%   (2) Tangent    (Lepeschkin; CSE / clinical standard)
%       Intersection of the steepest-descent tangent with the baseline.
%
%   (3) Wavelet    (Martinez 2004)
%       MODWT modulus maximum — the inflection point of the descending
%       T-limb (earlier than the true T-end).
eOpts  = localGetOpt(opts, 'tEnd',        struct());
etOpts = localGetOpt(opts, 'tEndTangent', struct());
ewOpts = localGetOpt(opts, 'tEndWavelet', struct());

idxTEndTrap = detectTEnd       (idxTPeak, idxRPeak, ecg, samplingrate, false, eOpts);
idxTEndTan  = detectTEndTangent(idxTPeak, idxRPeak, ecg, samplingrate, false, etOpts);

haveWavelet = license('test', 'wavelet_toolbox');
if haveWavelet
    idxTEndWave    = detectTEndWavelet(idxTPeak, idxRPeak, ecg, samplingrate, false, ewOpts);
    tEndComparison = compareTEndMethods(idxTEndTrap, idxTEndWave, samplingrate, 3, false);
else
    idxTEndWave    = nan(size(idxTEndTrap));
    tEndComparison = struct('nValid', 0, 'nOutliers', 0, ...
                            'note', 'Wavelet Toolbox not available');
end

% --- Beat quality flags ------------------------------------------------
% isEctopicBeat(k) — beat whose adjacent RR or RT interval deviates beyond
%                    the MAD-based threshold; covers ectopic beats and
%                    the compensatory-pause beats that follow them.
% isValidBeat(k)   — ~isEctopicBeat; use to filter statistics.
% isNoisyBeat      — always false; retained for backward compatibility.
%                    ECG amplitude varies too widely between participants
%                    and recording conditions for a universal amplitude
%                    criterion to be meaningful.  Artifact periods produce
%                    timing outliers and are caught by isEctopicBeat.
isNoisyBeat   = false(1, numel(idxRPeak));
isEctopicBeat = localTagEctopicBeats(idxRPeak, idxTPeak, samplingrate, rOpts);
isValidBeat   = ~isEctopicBeat;

% --- Optional: combined R/T/T-end overlay plot -------------------------
if showPlots
    localPlotPeakOverlay(ecg, idxRPeak, idxTPeak, ...
                         idxTEndTrap, idxTEndTan, idxTEndWave, haveWavelet, ...
                         isNoisyBeat, isEctopicBeat, samplingrate);
end

peaks = struct( ...
    'idxRPeak',        idxRPeak, ...
    'idxTPeak',        idxTPeak, ...
    'idxTEnd',         idxTEndTrap, ...
    'idxTEndTangent',  idxTEndTan, ...
    'idxTEndWavelet',  idxTEndWave, ...
    'tEndComparison',  tEndComparison, ...
    'haveWavelet',     haveWavelet, ...
    'isNoisyBeat',     isNoisyBeat, ...
    'isEctopicBeat',   isEctopicBeat, ...
    'isValidBeat',     isValidBeat);

end

% =========================================================================

function v = localGetOpt(opts, field, default)
if isfield(opts, field) && ~isempty(opts.(field))
    v = opts.(field);
else
    v = default;
end
end

% =========================================================================

function isEctopicBeat = localTagEctopicBeats(idxRPeak, idxTPeak, samplingrate, rOpts)
% Flag beats whose adjacent RR interval OR whose RT interval is a clear
% statistical outlier, indicating an ectopic beat or a beat where T-peak
% detection has failed.
%
% RR criterion (both must fire):
%   Relative : |RR - median(RR)| > ectopicRR_MAD × MAD(RR)
%   Absolute : |RR - median(RR)| > ectopicMinDev_ms
%
% RT criterion (both must fire):
%   Relative : |RT - median(RT)| > ectopicRT_MAD × MAD(RT)
%   Absolute : |RT - median(RT)| > ectopicRT_minDev_ms
% The absolute floors prevent false positives for low-HRV / low-QT-variability
% participants where MAD is very small.

rrThresh    = localGetOpt(rOpts, 'ectopicRR_MAD',       7.0);
rrMinDevMs  = localGetOpt(rOpts, 'ectopicMinDev_ms',    200);
rtThresh    = localGetOpt(rOpts, 'ectopicRT_MAD',       3.5);
rtMinDevMs  = localGetOpt(rOpts, 'ectopicRT_minDev_ms',  50);
nBeats      = numel(idxRPeak);
isEctopicBeat = false(1, nBeats);

if nBeats < 3
    return;
end

%% --- RR criterion -------------------------------------------------------
rrSamples    = diff(idxRPeak);
medRR        = median(rrSamples);
madRR        = median(abs(rrSamples - medRR));
rrMinDevSamp = rrMinDevMs / 1000 * samplingrate;

isRROutlier = false(1, nBeats);
if madRR >= eps
    loRR = medRR - rrThresh * madRR;
    hiRR = medRR + rrThresh * madRR;
    for k = 1:nBeats
        % Flag beat k when the interval ARRIVING at it (from beat k-1) is
        % an outlier.  This catches:
        %   - the ectopic beat itself  (short preceding RR)
        %   - the compensatory-pause beat after it (long preceding RR)
        % It does NOT flag the normal beat immediately before the ectopic
        % (which was incorrectly caught by the old nextOK branch).
        prevOK = k > 1 && (rrSamples(k-1) < loRR || rrSamples(k-1) > hiRR) ...
                       && abs(rrSamples(k-1) - medRR) >= rrMinDevSamp;
        if prevOK
            isRROutlier(k) = true;
        end
    end
end

%% --- RT criterion -------------------------------------------------------
% RT = index of T-peak minus index of its preceding R-peak (in samples).
% Only computed for beats with a valid (non-NaN) T-peak.
isRTOutlier = false(1, nBeats);
rtSamples   = NaN(1, nBeats);
nTPeak      = numel(idxTPeak);   % idxTPeak has M-1 entries (one per RR interval)
for k = 1:min(nBeats, nTPeak)
    if ~isnan(idxTPeak(k))
        rtSamples(k) = idxTPeak(k) - idxRPeak(k);
    end
end
validRT = rtSamples(~isnan(rtSamples));
if numel(validRT) >= 3
    medRT        = median(validRT);
    madRT        = median(abs(validRT - medRT));
    rtMinDevSamp = rtMinDevMs / 1000 * samplingrate;
    if madRT >= eps
        for k = 1:nBeats
            if ~isnan(rtSamples(k))
                devRT = abs(rtSamples(k) - medRT);
                if devRT > rtThresh * madRT && devRT >= rtMinDevSamp
                    isRTOutlier(k) = true;
                end
            end
        end
    end
end

%% --- Combine and report -------------------------------------------------
isEctopicBeat = isRROutlier | isRTOutlier;

nEctopic = sum(isEctopicBeat);
if nEctopic > 0
    fprintf('runStep1: %d / %d beats flagged as ectopic (%.1f%%)\n', ...
            nEctopic, nBeats, 100*nEctopic/nBeats);
end
end

% =========================================================================

function localPlotPeakOverlay(ecg, idxRPeak, idxTPeak, ...
                              idxTEndTrap, idxTEndTan, idxTEndWave, haveWavelet, ...
                              isNoisyBeat, isEctopicBeat, samplingrate)

validT = idxTPeak(~isnan(idxTPeak));
vTrap  = idxTEndTrap(~isnan(idxTEndTrap));
vTan   = idxTEndTan(~isnan(idxTEndTan));
vWave  = idxTEndWave(~isnan(idxTEndWave));

noisyRPeaks   = idxRPeak(isNoisyBeat);
ectopicRPeaks = idxRPeak(isEctopicBeat & ~isNoisyBeat);

% Pre-compute ECG range for patch y-coordinates
eMin = min(ecg); eMax = max(ecg);
marg = 0.05 * max(abs(eMax - eMin), eps);
yLo  = eMin - marg;
yHi  = eMax + marg;

figure('Name', 'Step 1 — Peak detection overview', ...
       'Position', [60 60 1200 700]);

% =====================================================================
% Top panel — full ECG with all markers
% =====================================================================
ax1 = subplot(2, 1, 1);
hold(ax1, 'on');

% --- Noisy-period shading ----------------------------------------
if any(isNoisyBeat)
    halfWin = round(0.5 * samplingrate);
    lo = max(1,           noisyRPeaks - halfWin);
    hi = min(numel(ecg),  noisyRPeaks + halfWin);
    lo = lo(:); hi = hi(:);
    [lo, ord] = sort(lo); hi = hi(ord);
    mergedLo = lo(1); mergedHi = hi(1);
    for i = 2:numel(lo)
        if lo(i) <= mergedHi(end)
            mergedHi(end) = max(mergedHi(end), hi(i));
        else
            mergedLo(end+1) = lo(i); %#ok<AGROW>
            mergedHi(end+1) = hi(i); %#ok<AGROW>
        end
    end
    firstPatch = true;
    for i = 1:numel(mergedLo)
        px = [mergedLo(i) mergedHi(i) mergedHi(i) mergedLo(i)];
        py = [yLo yLo yHi yHi];
        h  = fill(ax1, px, py, [1 0.75 0.75], 'EdgeColor', 'none', 'FaceAlpha', 0.4);
        if firstPatch
            set(h, 'DisplayName', 'Noisy period');
            firstPatch = false;
        else
            set(h, 'HandleVisibility', 'off');
        end
    end
end

% --- Signal + peak markers -------------------------------------------
plot(ax1, ecg, 'Color', [0.4 0.4 0.4], 'DisplayName', 'ECG')
plot(ax1, idxRPeak, ecg(idxRPeak), 'g^', ...
     'MarkerFaceColor', 'g', 'DisplayName', 'R-peak')
if any(isNoisyBeat) && ~isempty(noisyRPeaks)
    plot(ax1, noisyRPeaks, ecg(noisyRPeaks), 'kx', ...
         'MarkerSize', 10, 'LineWidth', 2, 'DisplayName', 'Noisy beat')
end
if any(isEctopicBeat) && ~isempty(ectopicRPeaks)
    plot(ax1, ectopicRPeaks, ecg(ectopicRPeaks), 'o', ...
         'Color', [1 0.5 0], 'MarkerFaceColor', [1 0.5 0], ...
         'MarkerSize', 9, 'DisplayName', 'Ectopic / compensatory beat')
end
plot(ax1, validT, ecg(validT), 'ro', ...
     'MarkerFaceColor', 'r', 'DisplayName', 'T-peak')
plot(ax1, vTrap, ecg(vTrap), 's', ...
     'Color', [0.1 0.3 0.9], 'MarkerFaceColor', [0.1 0.3 0.9], ...
     'MarkerSize', 5, 'DisplayName', 'T-end (Trapezium / true end)')
plot(ax1, vTan, ecg(vTan), 'd', ...
     'Color', [0.85 0.1 0.85], 'MarkerFaceColor', [0.85 0.1 0.85], ...
     'MarkerSize', 5, 'DisplayName', 'T-end (Tangent / CSE)')
if haveWavelet
    plot(ax1, vWave, ecg(vWave), 'v', ...
         'Color', [0.95 0.55 0.0], 'MarkerFaceColor', [0.95 0.55 0.0], ...
         'MarkerSize', 5, 'DisplayName', 'T-inflection (Wavelet / Martinez)')
end
legend(ax1, 'show', 'Location', 'best')
title(ax1, 'Full recording — R-peaks, T-peaks, and three T-end estimates')
xlabel(ax1, 'Sample'), ylabel(ax1, 'Amplitude')

% =====================================================================
% Bottom panel — 6-beat zoom from the middle of the recording
% =====================================================================
ax2 = subplot(2, 1, 2);
hold(ax2, 'on');

nR = numel(idxRPeak);
if nR >= 2
    % Pick 6 consecutive beats centred on the middle of the recording
    midBeat  = round(nR / 2);
    zFirst   = max(1,  midBeat - 3);
    zLast    = min(nR, zFirst  + 5);   % up to 6 beats
    % Window: 300 ms before first beat, 500 ms after last beat
    zStart   = max(1,         idxRPeak(zFirst) - round(0.3 * samplingrate));
    zEnd     = min(numel(ecg), idxRPeak(zLast)  + round(0.5 * samplingrate));
    zSamples = zStart:zEnd;

    plot(ax2, zSamples, ecg(zSamples), 'Color', [0.4 0.4 0.4], ...
         'HandleVisibility', 'off')

    % Helper: keep only indices within zoom window
    inZ = @(idx) idx(idx >= zStart & idx <= zEnd);

    zR    = inZ(idxRPeak);
    zT    = inZ(validT);
    zTrap = inZ(vTrap);
    zTan  = inZ(vTan);
    zWave = inZ(vWave);
    zEct  = inZ(ectopicRPeaks);
    zNsy  = inZ(noisyRPeaks);

    if ~isempty(zR)
        plot(ax2, zR, ecg(zR), 'g^', 'MarkerFaceColor', 'g', ...
             'HandleVisibility', 'off')
    end
    if ~isempty(zNsy)
        plot(ax2, zNsy, ecg(zNsy), 'kx', 'MarkerSize', 10, 'LineWidth', 2, ...
             'HandleVisibility', 'off')
    end
    if ~isempty(zEct)
        plot(ax2, zEct, ecg(zEct), 'o', 'Color', [1 0.5 0], ...
             'MarkerFaceColor', [1 0.5 0], 'MarkerSize', 9, ...
             'HandleVisibility', 'off')
    end
    if ~isempty(zT)
        plot(ax2, zT, ecg(zT), 'ro', 'MarkerFaceColor', 'r', ...
             'HandleVisibility', 'off')
    end
    if ~isempty(zTrap)
        plot(ax2, zTrap, ecg(zTrap), 's', ...
             'Color', [0.1 0.3 0.9], 'MarkerFaceColor', [0.1 0.3 0.9], ...
             'MarkerSize', 7, 'HandleVisibility', 'off')
    end
    if ~isempty(zTan)
        plot(ax2, zTan, ecg(zTan), 'd', ...
             'Color', [0.85 0.1 0.85], 'MarkerFaceColor', [0.85 0.1 0.85], ...
             'MarkerSize', 7, 'HandleVisibility', 'off')
    end
    if haveWavelet && ~isempty(zWave)
        plot(ax2, zWave, ecg(zWave), 'v', ...
             'Color', [0.95 0.55 0.0], 'MarkerFaceColor', [0.95 0.55 0.0], ...
             'MarkerSize', 7, 'HandleVisibility', 'off')
    end

    % Draw a shaded rectangle on the full-ECG panel to indicate zoom region
    patch(ax1, [zStart zEnd zEnd zStart], [yLo yLo yHi yHi], ...
          [0.85 0.95 0.85], 'FaceAlpha', 0.25, 'EdgeColor', [0.2 0.6 0.2], ...
          'LineStyle', '--', 'HandleVisibility', 'off');

    nZoomBeats = zLast - zFirst + 1;
    title(ax2, sprintf('Zoom — %d beats from the middle of the recording (beats %d–%d)', ...
          nZoomBeats, zFirst, zLast))
    xlim(ax2, [zStart zEnd])
end

xlabel(ax2, 'Sample'), ylabel(ax2, 'Amplitude')

end
