function heartrateplot(results)
%% Heart-rate summary plot
%
% Two-panel figure:
%   Top    — instantaneous HR time series, coloured by HR band (tertile).
%   Bottom — HR histogram with band boundaries marked.
%
% This gives a quick visual summary of the HR distribution over the
% recording, split by the within-subject tertile bands used in analysis.

validMask  = results.isValidBeat;
rTimes     = results.myTime(results.idxRPeak);

% Instantaneous HR for every valid consecutive pair
pairValid  = validMask(1:end-1) & validMask(2:end);
rrSec      = diff(results.myTime(results.idxRPeak));
hrInst     = 60 ./ rrSec;                    % bpm, length M-1
hrTimes    = rTimes(2:end);                   % time of the later R-peak
hrInst(~pairValid) = NaN;

% HR-band tag (tertile, length M aligned to R-peaks)
tag    = results.beatTagTertile;              % NaN / 1 / 2 / 3
tagRR  = tag(2:end);                          % align to RR pairs (later peak)

bandColours = [0.25 0.55 0.90;   % band 1 (slow)   — blue
               0.20 0.70 0.35;   % band 2 (medium)  — green
               0.90 0.30 0.25];  % band 3 (fast)    — red

figure('Name', 'Heart-rate summary', 'Position', [80 80 1100 560]);

% --- Top panel: HR time series ---
ax1 = subplot(2,1,1); hold on; grid on; box on;
for b = 1:3
    sel = tagRR == b & ~isnan(hrInst);
    scatter(hrTimes(sel), hrInst(sel), 10, bandColours(b,:), 'filled', ...
        'DisplayName', sprintf('Band %d', b));
end
% overlay NaN gaps as thin grey line to show continuity
plot(hrTimes, hrInst, '-', 'Color', [0.7 0.7 0.7 0.4], 'LineWidth', 0.5, ...
    'HandleVisibility', 'off');
xlabel('Time (s)');  ylabel('Instantaneous HR (bpm)');
title('Heart rate over time — coloured by tertile band');
legend('Location', 'best');
ylim([max(20, min(hrInst, [], 'omitnan') - 10), ...
      min(220, max(hrInst, [], 'omitnan') + 10)]);

% --- Bottom panel: histogram ---
ax2 = subplot(2,1,2); hold on; grid on; box on;
edges = 20 : 5 : 220;
allHR = hrInst(~isnan(hrInst));
for b = 1:3
    sel = tagRR == b & ~isnan(hrInst);
    histogram(hrInst(sel), edges, 'FaceColor', bandColours(b,:), ...
        'FaceAlpha', 0.6, 'EdgeColor', 'none', ...
        'DisplayName', sprintf('Band %d (n=%d)', b, sum(sel)));
end
% draw tertile boundaries
if ~isempty(allHR)
    q = quantile(allHR, [1/3, 2/3]);
    for qi = 1:numel(q)
        xline(q(qi), '--', sprintf('%.0f bpm', q(qi)), ...
            'Color', [0.3 0.3 0.3], 'LineWidth', 1.3, ...
            'HandleVisibility', 'off');
    end
end
xlabel('Heart rate (bpm)');  ylabel('Beat count');
title('HR distribution — tertile boundaries (dashed)');
legend('Location', 'best');

linkaxes([ax1 ax2], 'off');
sgtitle(sprintf('HR summary  |  %d beats  |  median %.0f bpm', ...
    sum(~isnan(hrInst)), median(allHR, 'omitnan')), 'FontWeight', 'bold');