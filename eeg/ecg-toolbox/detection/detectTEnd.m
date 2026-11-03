function idxTEnd = detectTEnd(idxTPeak, idxRPeak, ecg, samplingrate, doPlot, opts)
% detectTEnd  Detect T-wave end using the trapezium method.
%
%   idxTEnd = detectTEnd(idxTPeak, idxRPeak, ecg, samplingrate)
%   idxTEnd = detectTEnd(idxTPeak, idxRPeak, ecg, samplingrate, doPlot)
%
%   Implements the trapezium-area method of Vázquez-Seisdedos et al. 2011.
%   For each beat the algorithm:
%     1. Sets a search window from the T-peak to (R-peak + 60 % of RR) or
%        the next R-peak minus 50 ms, whichever comes first.
%     2. Picks a reference point xR at the end of that window.
%     3. For every candidate point xi in the descending limb of the T-wave
%        between T-peak and xR, computes the area of the triangle formed
%        by T-peak, (xi, ecg(xi)), and xR.
%     4. Returns the xi that maximises this triangular area as T-end.
%
%   Inputs
%   ------
%   idxTPeak     1 x N vector of T-peak sample indices (NaN where missing)
%   idxRPeak     1 x M vector of R-peak sample indices (M = N+1 expected)
%   ecg          ECG signal (numeric vector)
%   samplingrate Hz
%   doPlot       (optional) logical, default false
%
%   Output
%   ------
%   idxTEnd  1 x N vector of T-end sample indices, NaN where T-peak missing
%           or the window is too small to compute T-end.
%
%   Reference: Vázquez-Seisdedos C.R. et al.,
%   "New approach for T-wave end detection on electrocardiogram:
%   Performance in noisy conditions", BioMedical Engineering OnLine 2011.

if nargin < 5, doPlot = false; end
if nargin < 6 || isempty(opts), opts = struct(); end
if ~isnumeric(idxTPeak) || ~isvector(idxTPeak)
    error('detectTEnd:InvalidInput', 'idxTPeak must be a numeric vector.');
end
if ~isnumeric(idxRPeak) || ~isvector(idxRPeak)
    error('detectTEnd:InvalidInput', 'idxRPeak must be a numeric vector.');
end
if ~isnumeric(ecg) || isempty(ecg) || ~isvector(ecg)
    error('detectTEnd:InvalidInput', 'ecg must be a nonempty numeric vector.');
end
if ~isscalar(samplingrate) || samplingrate <= 0
    error('detectTEnd:InvalidInput', 'samplingrate must be a positive scalar.');
end

ecg      = ecg(:).';
idxTPeak = idxTPeak(:).';
idxRPeak = idxRPeak(:).';
N        = numel(ecg);
nBeats   = numel(idxTPeak);

idxTEnd       = nan(1, nBeats);
guardEnd      = ceil(localGetOpt(opts, 'guardEnd_ms',    50)  / 1000 * samplingrate);
xRPostPeak    = round(localGetOpt(opts, 'xRPostPeak_ms', 120) / 1000 * samplingrate);
minPostPeak   = ceil(localGetOpt(opts, 'minPostPeak_ms', 40)  / 1000 * samplingrate);

for i = 1:nBeats
    tPeak = idxTPeak(i);
    if isnan(tPeak), continue; end

    % End of the search window (xR): T-peak + 120 ms by default, but
    % never closer than 50 ms to the next R-peak.
    if i < numel(idxRPeak)
        rNext     = idxRPeak(i + 1);
        searchEnd = min(tPeak + xRPostPeak, rNext - guardEnd);
    else
        searchEnd = tPeak + xRPostPeak;
    end
    searchEnd   = min(N, searchEnd);
    searchStart = tPeak + 1;

    if searchEnd - searchStart < minPostPeak
        continue;
    end

    % Reference point (xR, yR) at the end of the window
    xR = searchEnd;

    % T-peak coordinates
    xP = tPeak;
    yP = ecg(xP);

    % Vázquez-Seisdedos 2011, eq. (2): trapezium area for each candidate
    % point (xi, yi) on the descending limb of the T-wave:
    %
    %   A(xi) = 0.5 * (y_peak - y_i) * (2*xR - x_peak - xi)
    %
    % Geometrically the trapezium has vertices
    %   (x_peak, y_peak), (xi, yi), (xR, yi), (xR, y_peak).
    % Maximising A picks the "knee" of the descent, i.e. the T-wave end.
    xi   = searchStart:searchEnd - 1;
    yi   = ecg(xi);
    area = (yP - yi) .* (2*xR - xP - xi);

    [aMax, locMax] = max(area);
    if aMax <= 0
        continue;   % T-wave not descending in this window (biphasic / inverted / noisy)
    end
    idxTEnd(i)     = xi(locMax);
end

if doPlot
    figure, hold on
    plot(ecg, 'Color', [0.5 0.5 0.5])
    validT = idxTPeak(~isnan(idxTPeak));
    validE = idxTEnd(~isnan(idxTEnd));
    plot(idxRPeak, ecg(idxRPeak), 'g^', 'MarkerFaceColor', 'g', 'DisplayName', 'R-peak')
    plot(validT, ecg(validT), 'ro', 'MarkerFaceColor', 'r', 'DisplayName', 'T-peak')
    plot(validE, ecg(validE), 'bs', 'MarkerFaceColor', 'b', 'DisplayName', 'T-end')
    legend('show')
    title('detectTEnd — trapezium method')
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
