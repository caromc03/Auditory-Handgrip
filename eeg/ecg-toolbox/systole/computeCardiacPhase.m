function phaseResult = computeCardiacPhase(idxRPeak, systoleBoundaryIdx, signalLength, samplingrate, doPlot, ecg)
% computeCardiacPhase  Normalise each cardiac cycle to phase 0-1 and label
%                      every sample as systole or diastole.
%
%   phaseResult = computeCardiacPhase(idxRPeak, systoleBoundaryIdx, ...
%                                     signalLength, samplingrate)
%   phaseResult = computeCardiacPhase(..., doPlot, ecg)
%
%   Inputs
%   ------
%   idxRPeak           1 x M vector of R-peak sample indices
%   systoleBoundaryIdx 1 x (M-1) vector marking the end of systole within
%                      each cycle (T-peak, T-end, or T-peak+offset).
%                      NaN entries mark beats where systole cannot be
%                      defined; the cycle is still labelled but its
%                      systole/diastole split is NaN.
%   signalLength       length of the ECG signal in samples
%   samplingrate       Hz
%   doPlot             (optional) logical, default false
%   ecg                (optional) ECG vector — only used for plotting
%
%   Output struct
%   -------------
%   phaseResult.phase              1 x N vector, normalised cycle phase
%                                  in [0,1]; NaN before first R-peak and
%                                  after last R-peak.
%   phaseResult.isSystole          1 x N logical vector
%   phaseResult.cycleSystole_s     1 x K systole duration per cycle (s)
%   phaseResult.cycleDiastole_s    1 x K diastole duration per cycle (s)
%   phaseResult.cycleSystoleFrac   1 x K systole / RR ratio per cycle
%   phaseResult.cycleStartIdx      1 x K sample index of cycle onset
%   phaseResult.cycleEndIdx        1 x K sample index of cycle end
%
%   K = numel(idxRPeak) - 1.  Cycles whose systole boundary is NaN have
%   NaN for cycleSystole_s, cycleDiastole_s, cycleSystoleFrac, and their
%   samples are labelled as systole=false (treated as diastole/unknown).

if nargin < 5, doPlot = false; end
if nargin < 6, ecg    = [];    end

if ~isnumeric(idxRPeak) || ~isvector(idxRPeak)
    error('computeCardiacPhase:InvalidInput', 'idxRPeak must be a numeric vector.');
end
if ~isnumeric(systoleBoundaryIdx) || ~isvector(systoleBoundaryIdx)
    error('computeCardiacPhase:InvalidInput', 'systoleBoundaryIdx must be a numeric vector.');
end
if ~isscalar(signalLength) || signalLength <= 0
    error('computeCardiacPhase:InvalidInput', 'signalLength must be a positive scalar.');
end
if ~isscalar(samplingrate) || samplingrate <= 0
    error('computeCardiacPhase:InvalidInput', 'samplingrate must be a positive scalar.');
end

idxRPeak           = idxRPeak(:).';
systoleBoundaryIdx = systoleBoundaryIdx(:).';
N                  = signalLength;
nCycles            = numel(idxRPeak) - 1;

if numel(systoleBoundaryIdx) ~= nCycles
    error('computeCardiacPhase:InvalidInput', ...
        'systoleBoundaryIdx must have length numel(idxRPeak)-1 (got %d, expected %d).', ...
        numel(systoleBoundaryIdx), nCycles);
end

phase     = nan(1, N);
isSystole = false(1, N);

cycleSystole_s   = nan(1, nCycles);
cycleDiastole_s  = nan(1, nCycles);
cycleSystoleFrac = nan(1, nCycles);
cycleStartIdx    = nan(1, nCycles);
cycleEndIdx      = nan(1, nCycles);

for k = 1:nCycles
    cStart = idxRPeak(k);
    cEnd   = idxRPeak(k + 1) - 1;
    if cEnd > N, cEnd = N; end
    if cStart < 1 || cStart > cEnd, continue; end

    cycleStartIdx(k) = cStart;
    cycleEndIdx(k)   = cEnd;

    % Linear phase 0 -> 1 across the cycle (1 exclusive at next R-peak)
    nSamples         = cEnd - cStart + 1;
    phase(cStart:cEnd) = linspace(0, 1 - 1/nSamples, nSamples);

    boundary = systoleBoundaryIdx(k);
    if isnan(boundary) || boundary <= cStart || boundary > cEnd
        continue;   % cycle labelled, but no systole/diastole split
    end

    isSystole(cStart:boundary) = true;

    cycleSystole_s(k)   = (boundary - cStart) / samplingrate;
    cycleDiastole_s(k)  = (cEnd - boundary)   / samplingrate;
    cycleSystoleFrac(k) = cycleSystole_s(k) / ...
                         (cycleSystole_s(k) + cycleDiastole_s(k));
end

phaseResult.phase            = phase;
phaseResult.isSystole        = isSystole;
phaseResult.cycleSystole_s   = cycleSystole_s;
phaseResult.cycleDiastole_s  = cycleDiastole_s;
phaseResult.cycleSystoleFrac = cycleSystoleFrac;
phaseResult.cycleStartIdx    = cycleStartIdx;
phaseResult.cycleEndIdx      = cycleEndIdx;

%% Plot
if doPlot && ~isempty(ecg)
    ecg = ecg(:).';
    t   = (0:N-1) / samplingrate;
    yL  = [min(ecg) max(ecg)];
    yPad = 0.05 * (yL(2) - yL(1) + eps);
    yL  = [yL(1) - yPad, yL(2) + yPad];

    figure,
    subplot(2,1,1), hold on

    % Shade systole windows per cycle with a coloured patch
    for k = 1:nCycles
        if isnan(cycleSystole_s(k)), continue; end
        cStart   = cycleStartIdx(k);
        boundary = cStart + round(cycleSystole_s(k) * samplingrate);
        if boundary <= cStart, continue; end
        boundary = min(boundary, N);
        xPatch = [t(cStart), t(boundary), t(boundary), t(cStart)];
        yPatch = [yL(1),     yL(1),       yL(2),       yL(2)];
        patch(xPatch, yPatch, [0.6 0.8 1.0], ...
              'EdgeColor', 'none', 'FaceAlpha', 0.35, ...
              'HandleVisibility', 'off');
    end

    plot(t, ecg, 'Color', [0.25 0.25 0.25], 'DisplayName', 'ECG')
    plot(t(idxRPeak), ecg(idxRPeak), 'g^', ...
         'MarkerFaceColor', 'g', 'DisplayName', 'R-peak')

    ylim(yL)
    legend('show', 'Location', 'best')
    title('ECG with systole (blue) / diastole (white) shading')
    xlabel('Time (s)'), ylabel('Amplitude')

    subplot(2,1,2)
    plot(t, phase)
    title('Normalised cardiac phase')
    xlabel('Time (s)'), ylabel('Phase (0 = R-peak, 1 = next R)')
    ylim([-0.05 1.05])
end

end
