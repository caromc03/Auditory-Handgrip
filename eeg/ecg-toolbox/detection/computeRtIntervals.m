function diffRT = computeRtIntervals(idxRPeak, idxTPeak, myTime, doPlot, isValidBeat)
% computeRtIntervals  Compute R-to-T intervals from peak sample indices.
%
%   diffRT = computeRtIntervals(idxRPeak, idxTPeak, myTime)
%   diffRT = computeRtIntervals(idxRPeak, idxTPeak, myTime, doPlot)
%   diffRT = computeRtIntervals(idxRPeak, idxTPeak, myTime, doPlot, isValidBeat)
%
%   Returns diffRT as a row vector of RT durations in seconds.
%   When doPlot is true (default), shows time-series plots of RT and RR.
%   isValidBeat (optional, length = numel(idxRPeak)) marks which beats to
%   highlight as outliers in the plots (noisy/ectopic beats are greyed
%   out; invalid values are overplotted as red crosses).

if nargin < 4
    doPlot = true;
end
if nargin < 5 || isempty(isValidBeat)
    isValidBeat = true(1, numel(idxRPeak));
end
if ~isnumeric(idxRPeak) || ~isvector(idxRPeak)
    error('computeRtIntervals:InvalidInput', 'idxRPeak must be a numeric vector.');
end
if ~isnumeric(idxTPeak) || ~isvector(idxTPeak)
    error('computeRtIntervals:InvalidInput', 'idxTPeak must be a numeric vector.');
end
if any(isnan(idxRPeak))
    error('computeRtIntervals:InvalidInput', 'idxRPeak must not contain NaN.');
end
if ~isnumeric(myTime) || isempty(myTime) || ~isvector(myTime)
    error('computeRtIntervals:InvalidInput', 'myTime must be a nonempty numeric vector.');
end
idxRPeak = idxRPeak(:).';
idxTPeak = idxTPeak(:).';
myTime   = myTime(:).';
if any(idxRPeak < 1) || any(idxRPeak > numel(myTime))
    error('computeRtIntervals:InvalidInput', 'R-peak indices must refer to valid positions in myTime.');
end
validT = ~isnan(idxTPeak);
if any(idxTPeak(validT) < 1) || any(idxTPeak(validT) > numel(myTime))
    error('computeRtIntervals:InvalidInput', 'T-peak indices must refer to valid positions in myTime.');
end

pairCount = min(numel(idxRPeak), numel(idxTPeak));
if pairCount == 0
    diffRT = [];
    return;
end
RPeakTime = myTime(idxRPeak(1:pairCount));
TPeakTime = nan(1, pairCount);
validT    = ~isnan(idxTPeak(1:pairCount));
TPeakTime(validT) = myTime(idxTPeak(validT));
diffRT    = TPeakTime - RPeakTime;

if doPlot
    isValidBeat = isValidBeat(:).';   % ensure row vector, length = numel(idxRPeak)
    isValidRT   = isValidBeat(1:pairCount);                    % one flag per RT pair
    isValidRR   = isValidBeat(1:end-1) & isValidBeat(2:end);  % one flag per RR interval (M-1)

    rtValid   = diffRT;    rtValid(  ~isValidRT) = NaN;
    rtInvalid = diffRT;    rtInvalid( isValidRT) = NaN;

    % RR from all M R-peaks so the last interval is not dropped
    rrAll     = diff(myTime(idxRPeak));
    rrXTime   = myTime(idxRPeak(1:end-1));   % x-axis: start of each RR interval
    rrValid   = rrAll;     rrValid(  ~isValidRR) = NaN;
    rrInvalid = rrAll;     rrInvalid( isValidRR) = NaN;

    nOutlierRT = sum(~isValidRT & validT);
    nOutlierRR = sum(~isValidRR);

    figure('Position', [100 100 1100 540]);

    % --- RT row (top) ---
    subplot(2,2,1); hold on
    plot(RPeakTime, rtValid,   '-o', 'Color', [0.2 0.5 0.9], ...
         'MarkerFaceColor', [0.2 0.5 0.9], 'MarkerSize', 3, ...
         'DisplayName', 'Valid beat')
    plot(RPeakTime, rtInvalid, 'x', 'Color', [0.85 0.2 0.2], ...
         'MarkerSize', 8, 'LineWidth', 2, ...
         'DisplayName', sprintf('Excluded (%d)', nOutlierRT))
    xlabel('Time (s)'), ylabel('RT interval (s)')
    title(sprintf('RT — all beats  (%d excluded)', nOutlierRT))
    legend('show', 'Location', 'best')
    hold off

    subplot(2,2,2); hold on
    plot(RPeakTime, rtValid, '-o', 'Color', [0.2 0.5 0.9], ...
         'MarkerFaceColor', [0.2 0.5 0.9], 'MarkerSize', 3, ...
         'HandleVisibility', 'off')
    xlabel('Time (s)'), ylabel('RT interval (s)')
    title(sprintf('RT — valid beats only  (n=%d)', sum(isValidRT & validT)))
    hold off

    % --- RR row (bottom) ---
    subplot(2,2,3); hold on
    plot(rrXTime, rrValid,   '-o', 'Color', [0.2 0.7 0.3], ...
         'MarkerFaceColor', [0.2 0.7 0.3], 'MarkerSize', 3, ...
         'DisplayName', 'Valid interval')
    plot(rrXTime, rrInvalid, 'x', 'Color', [0.85 0.2 0.2], ...
         'MarkerSize', 8, 'LineWidth', 2, ...
         'DisplayName', sprintf('Excluded (%d)', nOutlierRR))
    xlabel('Time (s)'), ylabel('RR interval (s)')
    title(sprintf('RR — all beats  (%d excluded)', nOutlierRR))
    legend('show', 'Location', 'best')
    hold off

    subplot(2,2,4); hold on
    plot(rrXTime, rrValid, '-o', 'Color', [0.2 0.7 0.3], ...
         'MarkerFaceColor', [0.2 0.7 0.3], 'MarkerSize', 3, ...
         'HandleVisibility', 'off')
    xlabel('Time (s)'), ylabel('RR interval (s)')
    title(sprintf('RR — valid beats only  (n=%d)', sum(isValidRR)))
    hold off

    sgtitle('RT and RR intervals — left: all beats (red \times = excluded)   right: valid only')

    fprintf('Mean RT: %.3f s   Mean RR: %.3f s\n', ...
            mean(rtValid, 'omitnan'), mean(rrValid, 'omitnan'))
end

end