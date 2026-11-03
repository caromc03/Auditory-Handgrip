function idxRPeak = detectRPeaks(ecg, samplingrate, opts)
% detectRPeaks  Detect R-peaks in an ECG signal.
%
%   idxRPeak = detectRPeaks(ecg, samplingrate)
%   idxRPeak = detectRPeaks(ecg, samplingrate, opts)
%
%   ecg          - nonempty numeric row vector
%   samplingrate - sampling rate in Hz (positive scalar)
%   opts         - (optional) struct; configurable fields:
%                    .detectorWindow_ms  first-pass window length (default 571 ms)

if nargin < 2
    error('detectRPeaks:InvalidInput', 'ecg and samplingrate are required.');
end
if nargin < 3 || isempty(opts), opts = struct(); end
if ~isnumeric(ecg) || isempty(ecg) || ~isvector(ecg)
    error('detectRPeaks:InvalidInput', 'ecg must be a nonempty numeric vector.');
end
if ~isscalar(samplingrate) || ~isnumeric(samplingrate) || ~isfinite(samplingrate) || samplingrate <= 0
    error('detectRPeaks:InvalidInput', 'samplingrate must be a positive finite scalar.');
end
ecg = ecg(:).';

%% Detection signal: HP-5 Hz → derivative → squaring → 30 ms MWI
%
% T-wave suppression strategy
% ----------------------------
% The key insight from Pan & Tompkins (1985) is that the derivative and
% squaring steps — not a strict high-pass cutoff — are what suppress
% T-wave oversensing:
%
%   • T-wave dV/dt is 5–10× smaller than QRS dV/dt.
%   • Squaring amplifies this difference quadratically: a T-wave with
%     30% of QRS slope produces only 9% of the detection signal.
%
% Using HP-5 Hz (rather than BP-8-25 Hz) preserves QRS energy for signals
% where the QRS complex is broad or morphologically altered — which is
% common in EEG-derived ECG recordings.  A strict 8 Hz high-pass can
% attenuate the QRS itself, leaving T-wave residuals as the dominant peaks
% in the detection signal and causing the very oversensing it was meant
% to prevent.
%
% The `corrected` signal (same HP-5 Hz filter) is used for both the
% detection signal base and downstream functions (detectTPeaks, etc.) so
% there is no branch between detection and analysis.

% Zero-phase HP-5 Hz with reflection padding to prevent FFT wrap-around.
% Padding length covers 2 s at each end — enough to contain any QRS that
% sits close to the signal boundary.
N      = numel(ecg);
padLen = min(round(2.0 * samplingrate), floor(N / 4));
ecgPad = [ecg(padLen:-1:1), ecg, ecg(end:-1:end-padLen+1)];
Np     = numel(ecgPad);

fresultHP = fft(ecgPad);
hpBin5    = round(Np * 5 / samplingrate);
fresultHP(1 : hpBin5) = 0;
fresultHP(end - hpBin5 + 1 : end) = 0;
corrected = real(ifft(fresultHP));
corrected = corrected(padLen + 1 : padLen + N);     % trim padding

% Derivative → squaring → 30 ms moving-window integration
deriv  = diff(corrected);
deriv  = [deriv(1), deriv];          % preserve length
detSig = deriv .^ 2;
mwiWin = max(1, round(0.030 * samplingrate));
detSig = movmean(detSig, mwiWin);

%% First-pass windowed local-maximum filter
detectorWindow_ms = localGetOpt(opts, 'detectorWindow_ms', 571);
WinSize = floor(samplingrate * detectorWindow_ms / 1000);
if rem(WinSize, 2) == 0
    WinSize = WinSize + 1;
end
filtered1 = localSparseLocalMax(detSig, WinSize);

%% Threshold to binary mask — robust 95th-percentile reference
% The global maximum is a fragile reference: a single large-amplitude
% artifact or a high-amplitude participant would set a threshold that
% suppresses all other R-peaks.  Using the 95th-percentile of detected
% local-max amplitudes makes the reference robust to isolated outlier
% peaks (any artifact that is < 5 % of all local maxima).
posVals = sort(filtered1(filtered1 > 0), 'descend');
if isempty(posVals)
    idxRPeak = zeros(1, 0);
    return;
end
refIdx = max(1, round(0.05 * numel(posVals)));
maxRef = posVals(refIdx);
peaks1 = filtered1 / (maxRef / 7);
peaks1(peaks1 < 4)  = 0;
peaks1(peaks1 >= 4) = 1;
positions = find(peaks1);
if numel(positions) < 2
    idxRPeak = positions;
    return;
end
distance = min(diff(positions));

%% Optimise window for second pass using detected R-R distance
QRdistance = floor(0.04 * samplingrate);
if rem(QRdistance, 2) == 0
    QRdistance = QRdistance + 1;
end
WinSize = max(3, 2 * distance - QRdistance);
if rem(WinSize, 2) == 0
    WinSize = WinSize + 1;
end

%% Second-pass filter, threshold and extract R-peak indices
filtered2 = localSparseLocalMax(detSig, WinSize);
idxRPeak  = find(filtered2 > 0);

%% Post-processing: refractory period filter
% After detection, adjacent pairs closer than refractoryMin_ms cannot both
% be true R-peaks (physiological minimum RR ~ 250-300 ms).  Keep the taller
% one (by amplitude in the baseline-corrected signal).
refractoryMin = round(localGetOpt(opts, 'refractoryMin_ms', 200) / 1000 * samplingrate);
changed = true;
while changed && numel(idxRPeak) > 1
    changed    = false;
    rrSamples  = diff(idxRPeak);
    tooClose   = find(rrSamples < refractoryMin, 1);
    if ~isempty(tooClose)
        a = idxRPeak(tooClose);
        b = idxRPeak(tooClose + 1);
        if corrected(a) >= corrected(b)
            idxRPeak(tooClose + 1) = [];
        else
            idxRPeak(tooClose) = [];
        end
        changed = true;
    end
end

%% Snap each peak to raw-ECG maximum within ±40 ms
% The derivative peak is at the QRS upslope, 20–30 ms before the R-tip.
% A ±40 ms snap window reliably captures the true R-peak maximum in the
% raw ECG.  T-waves start ≥80 ms after R (enforced by detectTPeaks) so
% this window cannot accidentally capture a T-wave.
halfSnap = round(40 / 1000 * samplingrate);
for k = 1:numel(idxRPeak)
    lo = max(1,          idxRPeak(k) - halfSnap);
    hi = min(numel(ecg), idxRPeak(k) + halfSnap);
    [~, relIdx]  = max(ecg(lo:hi));
    idxRPeak(k)  = lo + relIdx - 1;
end
% Remove any duplicates that arose when two peaks snapped to the same sample.
% unique() preserves ascending order, which is already guaranteed here.
idxRPeak = unique(idxRPeak);

%% T-wave elimination pass
% When T-waves are detected as R-peaks the output contains alternating
% short (R→T) and long (T→R) RR intervals.  The median RR is unreliable
% in that case (contaminated), but the 80th-percentile RR still falls in
% the true-beat cluster as long as fewer than ~40% of detected peaks are
% T-waves.  Any pair shorter than 55% of p80(RR) is a candidate R–T pair;
% the lower-amplitude peak (in the baseline-corrected signal) is dropped.
%
% The threshold recomputes after each removal so it tracks the true beat
% period as T-wave peaks are progressively eliminated.
if numel(idxRPeak) >= 4
    tWaveChanged = true;
    while tWaveChanged && numel(idxRPeak) >= 4
        tWaveChanged = false;
        rrSamp   = diff(idxRPeak);
        p80RR    = prctile(rrSamp, 80);
        tooShort = find(rrSamp < 0.55 * p80RR, 1);
        if ~isempty(tooShort)
            a = idxRPeak(tooShort);
            b = idxRPeak(tooShort + 1);
            if corrected(a) >= corrected(b)
                idxRPeak(tooShort + 1) = [];
            else
                idxRPeak(tooShort) = [];
            end
            tWaveChanged = true;
        end
    end
end

end

function filtered = localSparseLocalMax(signal, winSize)
halfWindow   = max(1, floor(winSize / 2));
localMaxMask = islocalmax(signal, 'MinSeparation', halfWindow);
filtered     = zeros(size(signal));
filtered(localMaxMask) = signal(localMaxMask);
end

function v = localGetOpt(opts, field, default)
if isfield(opts, field) && ~isempty(opts.(field))
    v = opts.(field);
else
    v = default;
end
end