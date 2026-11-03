function idxTEnd = detectTEndWavelet(idxTPeak, idxRPeak, ecg, samplingrate, doPlot, opts)
% detectTEndWavelet  T-wave end detection using the Martínez 2004 algorithm.
%
%   idxTEnd = detectTEndWavelet(idxTPeak, idxRPeak, ecg, samplingrate)
%   idxTEnd = detectTEndWavelet(..., doPlot)
%
%   Implementation summary
%   ----------------------
%   Martínez et al. 2004 ("A wavelet-based ECG delineator", IEEE TBME) detect
%   T-wave end via the Maximal Overlap Discrete Wavelet Transform (MODWT)
%   using a quadratic spline mother wavelet at scale 2^4.  We approximate
%   the quadratic spline with 'sym4', a near-symmetric biorthogonal wavelet
%   that produces the same modulus-maxima behaviour for ECG morphology.
%
%   Per beat the algorithm:
%     1. Computes the MODWT detail coefficients at level L.
%        L is chosen so the analysed scale ~ 64 ms (level 4 at fs=250 Hz,
%        matching Martínez 2004 scale 2^4).
%     2. Searches in a window starting at the T-peak and ending at
%        min(next R - 50 ms, T-peak + 250 ms).
%     3. Finds the modulus maximum within that window (sign + or -).
%     4. T-end = first sample AFTER the modulus maximum where either:
%          (a) the wavelet coefficient crosses zero, OR
%          (b) |w[n]| drops below GAMMA * |w_max|  (GAMMA = 0.25 per Martínez)
%
%   Requires Wavelet Toolbox (modwt).
%
%   Inputs / outputs identical to detectTEnd.m so the two can be compared.

if nargin < 5, doPlot = false; end
if nargin < 6 || isempty(opts), opts = struct(); end
if ~license('test', 'wavelet_toolbox')
    error('detectTEndWavelet:NoWaveletToolbox', ...
        'This function requires the MATLAB Wavelet Toolbox.');
end

ecg      = ecg(:).';
idxTPeak = idxTPeak(:).';
idxRPeak = idxRPeak(:).';
N        = numel(ecg);
nBeats   = numel(idxTPeak);

% Window parameters — read from opts, fall back to defaults
targetScaleSec   = localGetOpt(opts, 'targetScale_ms',  64)  / 1000;
GAMMA            = localGetOpt(opts, 'gamma',           0.25);
guardEnd         = ceil(localGetOpt(opts, 'guardEnd_ms',     250) / 1000 * samplingrate);
postPeakSkip     = ceil(localGetOpt(opts, 'postPeakSkip_ms', 30)  / 1000 * samplingrate);
maxPostPeak      = ceil(localGetOpt(opts, 'maxPostPeak_ms',  250) / 1000 * samplingrate);
minPostPeak      = ceil(localGetOpt(opts, 'minPostPeak_ms',  20)  / 1000 * samplingrate);
postExtremumSkip = max(1, ceil(0.010 * samplingrate)); % 10 ms after extremum

% Choose decomposition level so the analysed scale matches targetScaleSec
% (Martínez 2004 uses scale 2^4 at 250 Hz → 64 ms; we keep that time scale)
levelL   = max(3, round(log2(targetScaleSec * samplingrate)));
maxLevel = floor(log2(N));
levelL   = min(levelL, maxLevel);

% MODWT detail coefficients (rows = levels, columns = time)
w      = modwt(ecg, levelL, 'sym4');
detail = w(levelL, :);

idxTEnd = nan(1, nBeats);

for i = 1:nBeats
    tPeak = idxTPeak(i);
    if isnan(tPeak), continue; end

    % End of search window — three independent guards, take the tightest:
    %   (1) next R-peak minus guardEnd_ms  (P-wave guard)
    %   (2) T-peak plus maxPostPeak_ms     (absolute duration cap)
    %   (3) 70 % of the current RR interval past current R  (relative cap)
    %       → prevents window creeping into P territory when T-peak is late
    if i < numel(idxRPeak)
        rNext     = idxRPeak(i + 1);
        rrSamp    = rNext - idxRPeak(i);
        rFracCap  = idxRPeak(i) + round(0.70 * rrSamp);
        searchEnd = min([rNext - guardEnd, tPeak + maxPostPeak, rFracCap]);
    else
        searchEnd = min(N, tPeak + maxPostPeak);
    end
    searchStart = tPeak + postPeakSkip;
    searchEnd   = min(N, searchEnd);
    if searchEnd - searchStart < minPostPeak, continue; end

    seg = detail(searchStart:searchEnd);
    if isempty(seg), continue; end

    % Locate the modulus maximum on the T-wave descending limb.
    [wMax, locMax] = max(abs(seg));
    if wMax < eps, continue; end

    % Search AFTER the extremum (skip ~10 ms so we are clearly past it)
    % for either the first zero crossing or the first sample where the
    % magnitude has decayed below GAMMA * |w_max|.
    afterStart = locMax + postExtremumSkip;
    if afterStart > numel(seg), continue; end
    afterMax = seg(afterStart:end);
    if numel(afterMax) < 2, continue; end

    threshold = GAMMA * wMax;
    belowThr  = find(abs(afterMax) < threshold, 1, 'first');
    zeroCross = find(diff(sign(afterMax)) ~= 0, 1, 'first');

    candidates = [];
    if ~isempty(belowThr),  candidates(end+1) = belowThr;  end %#ok<AGROW>
    if ~isempty(zeroCross), candidates(end+1) = zeroCross; end %#ok<AGROW>
    if isempty(candidates), continue; end

    endOffset    = min(candidates);
    idxTEnd(i)   = searchStart + (afterStart - 1) + endOffset - 1;
end

if doPlot
    figure, hold on
    plot(ecg, 'Color', [0.5 0.5 0.5])
    validT = idxTPeak(~isnan(idxTPeak));
    validE = idxTEnd(~isnan(idxTEnd));
    plot(idxRPeak, ecg(idxRPeak), 'g^', 'MarkerFaceColor', 'g', 'DisplayName', 'R-peak')
    plot(validT, ecg(validT), 'ro', 'MarkerFaceColor', 'r', 'DisplayName', 'T-peak')
    plot(validE, ecg(validE), 'm*', 'MarkerSize', 10, 'DisplayName', 'T-end (wavelet)')
    legend('show')
    title(sprintf('detectTEndWavelet \u2014 MODWT level %d, sym4', levelL))
    xlabel('Sample'), ylabel('Amplitude')
end

end

function v = localGetOpt(opts, field, default)
if isfield(opts, field) && ~isempty(opts.(field))
    v = opts.(field);
else
    v = default;
end
end
