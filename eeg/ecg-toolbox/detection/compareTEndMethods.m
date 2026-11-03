function comparison = compareTEndMethods(idxTEndTrap, idxTEndWave, samplingrate, sdThreshold, doPlot, ecg, idxRPeak)
% compareTEndMethods  Compare trapezium vs wavelet T-end detection.
%
%   comparison = compareTEndMethods(idxTEndTrap, idxTEndWave, samplingrate)
%   comparison = compareTEndMethods(..., sdThreshold, doPlot, ecg, idxRPeak)
%
%   Bland-Altman-style comparison.  For each beat where both methods return
%   a valid T-end the signed difference (wavelet - trapezium) is computed
%   in milliseconds.  A beat is flagged as an outlier when its deviation
%   from the MEDIAN difference exceeds  sdThreshold * MAD-based sigma.
%   Default sdThreshold = 3 (~ 99.7 % limit for normal data).
%
%   This catches individual beat-level disagreements while ignoring the
%   systematic offset between the two methods.  With the paper-correct
%   Vazquez 2011 formula the trapezium typically places T-end ~ 40-60 ms
%   later than the Martinez wavelet inflection (wavelet = max repolarisation
%   rate; trapezium = knee near baseline).
%
%   Output struct fields:
%     .diff_ms       1 x N vector of (wavelet - trapezium) in ms, NaN if
%                    either method failed for that beat
%     .isOutlier     1 x N logical, true where beat-level disagreement
%                    deviates from median by > sdThreshold * sigma
%     .meanDiff_ms   mean signed difference (systematic offset)
%     .medianDiff_ms median signed difference (used as Bland-Altman bias)
%     .stdDiff_ms    std of differences
%     .madSigma_ms   1.4826 * MAD (robust sigma estimate)
%     .nValid        number of beats both methods agreed on
%     .nOutliers     number of flagged outlier beats
%     .sdThreshold   threshold used (in units of sigma)

if nargin < 4 || isempty(sdThreshold), sdThreshold = 3; end
if nargin < 5, doPlot   = false; end
if nargin < 6, ecg      = [];    end
if nargin < 7, idxRPeak = [];    end

idxTEndTrap = idxTEndTrap(:).';
idxTEndWave = idxTEndWave(:).';
if numel(idxTEndTrap) ~= numel(idxTEndWave)
    error('compareTEndMethods:InvalidInput', ...
        'Both T-end vectors must have the same length (%d vs %d).', ...
        numel(idxTEndTrap), numel(idxTEndWave));
end

validBoth = ~isnan(idxTEndTrap) & ~isnan(idxTEndWave);
diff_ms   = nan(1, numel(idxTEndTrap));
diff_ms(validBoth) = (idxTEndWave(validBoth) - idxTEndTrap(validBoth)) / samplingrate * 1000;

medDiff   = median(diff_ms, 'omitnan');
madSigma  = 1.4826 * median(abs(diff_ms - medDiff), 'omitnan');
if madSigma == 0 || isnan(madSigma)
    madSigma = std(diff_ms, 'omitnan');   % fallback when MAD is degenerate
end

isOutlier = abs(diff_ms - medDiff) > sdThreshold * madSigma;

comparison.diff_ms       = diff_ms;
comparison.isOutlier     = isOutlier;
comparison.meanDiff_ms   = mean(diff_ms, 'omitnan');
comparison.medianDiff_ms = medDiff;
comparison.stdDiff_ms    = std(diff_ms, 'omitnan');
comparison.madSigma_ms   = madSigma;
comparison.nValid        = sum(validBoth);
comparison.nOutliers     = sum(isOutlier);
comparison.sdThreshold   = sdThreshold;

fprintf('T-end method comparison (wavelet - trapezium):\n');
fprintf('  beats with both methods valid : %d\n', comparison.nValid);
fprintf('  median diff (systematic bias) : %+.1f ms\n', medDiff);
fprintf('  MAD-based sigma               : %.1f ms\n',  madSigma);
fprintf('  beat-level outliers (>%g SD)  : %d  (%.1f %%)\n', ...
    sdThreshold, comparison.nOutliers, 100 * comparison.nOutliers / max(1, comparison.nValid));

if doPlot
    figure,
    subplot(2,1,1)
    histogram(diff_ms, 50)
    xlabel('T-end difference (wavelet - trapezium) [ms]')
    ylabel('Count')
    title(sprintf('T-end agreement (n=%d, beat-level outliers=%d)', ...
        comparison.nValid, comparison.nOutliers))
    hold on
    xline(medDiff, 'k-', 'LineWidth', 1.5)
    xline(medDiff + sdThreshold * madSigma, 'r--')
    xline(medDiff - sdThreshold * madSigma, 'r--')

    if ~isempty(ecg)
        subplot(2,1,2), hold on
        plot(ecg, 'Color', [0.6 0.6 0.6])
        if ~isempty(idxRPeak)
            plot(idxRPeak, ecg(idxRPeak), 'g^', 'MarkerSize', 6, 'HandleVisibility', 'off')
        end
        flaggedIdx = find(isOutlier);
        if ~isempty(flaggedIdx)
            for k = 1:numel(flaggedIdx)
                xline(idxTEndTrap(flaggedIdx(k)), 'b-',  'LineWidth', 0.5)
                xline(idxTEndWave(flaggedIdx(k)), 'm-',  'LineWidth', 0.5)
            end
            title('Beat-level disagreements: trapezium (blue) vs wavelet (magenta)')
        else
            title('No beat-level T-end outliers detected')
        end
        xlabel('Sample'), ylabel('Amplitude')
    end
end

end
