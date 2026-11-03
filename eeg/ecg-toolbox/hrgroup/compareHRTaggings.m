function compareHRTaggings(tagA, tagB, idxRPeak, samplingrate, ecg, myTime, nameA, nameB)
% compareHRTaggings  Side-by-side visualization of two HR-tagging methods.
%
%   compareHRTaggings(tagA, tagB, idxRPeak, samplingrate, ecg, myTime)
%   compareHRTaggings(..., nameA, nameB)
%
%   Three panels:
%     1) ECG with R-peaks coloured by tagA.beatTag
%     2) ECG with R-peaks coloured by tagB.beatTag
%     3) Beat-by-beat strip: one row per method, one column per beat,
%        cell colour = HR band.  This makes per-beat agreement /
%        disagreement immediately visible.
%
%   Inputs
%   ------
%   tagA, tagB    structs returned by tagBeatsByHeartRate
%   idxRPeak      R-peak sample indices used to compute the tags
%   samplingrate  Hz
%   ecg, myTime   the ECG signal and its time vector (s)
%   nameA, nameB  (optional) labels for the panels

if nargin < 7, nameA = sprintf('Method A (%s)', tagA.method); end
if nargin < 8, nameB = sprintf('Method B (%s)', tagB.method); end

ecg     = ecg(:).';
myTime  = myTime(:).';
idxRPeak = idxRPeak(:).';

if numel(tagA.beatTagIdx) ~= numel(tagB.beatTagIdx)
    error('compareHRTaggings:LengthMismatch', ...
        'tagA and tagB must have the same number of beats (%d vs %d).', ...
        numel(tagA.beatTagIdx), numel(tagB.beatTagIdx));
end
nBeats = numel(tagA.beatTagIdx);

% Shared cool->warm palette (slow=blue, medium=green, fast=orange, ...)
cmap = [0.20 0.45 0.95;
        0.55 0.75 0.40;
        0.95 0.45 0.20;
        0.85 0.20 0.55;
        0.40 0.20 0.80];

nA = numel(tagA.bandLabels);
nB = numel(tagB.bandLabels);
cmapA = cmap(1:nA, :);
cmapB = cmap(1:nB, :);

rIdxTagged = idxRPeak(2:end);          % beats 1..nBeats refer to R(2:end)
xRP        = myTime(rIdxTagged);
yRP        = ecg(rIdxTagged);

figure('Color', 'w');

% --- Panel 1: ECG + method A R-peaks ----------------------------------
ax1 = subplot(3,1,1); hold on
plot(myTime, ecg, 'Color', [0.45 0.45 0.45], 'HandleVisibility', 'off');
for k = 1:nA
    sel = tagA.beatTagIdx == k;
    if ~any(sel), continue; end
    plot(xRP(sel), yRP(sel), '^', ...
        'Color', cmapA(k,:), 'MarkerFaceColor', cmapA(k,:), ...
        'MarkerSize', 6, ...
        'DisplayName', sprintf('%s (n=%d)', tagA.bandLabels{k}, tagA.bandCounts(k)));
end
title(sprintf('%s  —  R-peaks coloured by HR band', nameA));
xlabel('Time (s)'); ylabel('ECG');
legend('show', 'Location', 'best');

% --- Panel 2: ECG + method B R-peaks ----------------------------------
ax2 = subplot(3,1,2); hold on
plot(myTime, ecg, 'Color', [0.45 0.45 0.45], 'HandleVisibility', 'off');
for k = 1:nB
    sel = tagB.beatTagIdx == k;
    if ~any(sel), continue; end
    plot(xRP(sel), yRP(sel), '^', ...
        'Color', cmapB(k,:), 'MarkerFaceColor', cmapB(k,:), ...
        'MarkerSize', 6, ...
        'DisplayName', sprintf('%s (n=%d)', tagB.bandLabels{k}, tagB.bandCounts(k)));
end
title(sprintf('%s  —  R-peaks coloured by HR band', nameB));
xlabel('Time (s)'); ylabel('ECG');
legend('show', 'Location', 'best');

linkaxes([ax1 ax2], 'x');

% --- Panel 3: beat-by-beat strip --------------------------------------
ax3 = subplot(3,1,3); hold on

% Build a 2 x nBeats colour image plotted as patches at the beat time.
% Each "cell" gets the colour of its band; unclassified beats are white.
for b = 1:nBeats
    x = xRP(b);
    % half the median beat spacing for cell width
    if b == 1
        w = (xRP(2) - xRP(1));
    elseif b == nBeats
        w = (xRP(end) - xRP(end-1));
    else
        w = 0.5 * (xRP(b+1) - xRP(b-1));
    end
    x0 = x - w/2; x1 = x + w/2;

    kA = tagA.beatTagIdx(b);
    cA = [1 1 1];
    if ~isnan(kA), cA = cmapA(kA, :); end
    patch([x0 x1 x1 x0], [1 1 2 2], cA, 'EdgeColor', 'none');

    kB = tagB.beatTagIdx(b);
    cB = [1 1 1];
    if ~isnan(kB), cB = cmapB(kB, :); end
    patch([x0 x1 x1 x0], [0 0 1 1], cB, 'EdgeColor', 'none');
end
ylim([0 2]);
yticks([0.5 1.5]);
yticklabels({nameB, nameA});
xlabel('Time (s)');
title('Per-beat classification (one cell = one beat)');

linkaxes([ax1 ax2 ax3], 'x');

% --- Agreement summary ------------------------------------------------
agree = sum(tagA.beatTagIdx == tagB.beatTagIdx & ~isnan(tagA.beatTagIdx));
valid = sum(~isnan(tagA.beatTagIdx) & ~isnan(tagB.beatTagIdx));
fprintf('compareHRTaggings: %d / %d beats receive the SAME band index (%.1f %%)\n', ...
    agree, valid, 100 * agree / max(1, valid));

% Cross-tabulation
fprintf('Cross-tabulation (rows = %s, cols = %s):\n', nameA, nameB);
ct = zeros(nA, nB);
for ia = 1:nA
    for ib = 1:nB
        ct(ia, ib) = sum(tagA.beatTagIdx == ia & tagB.beatTagIdx == ib);
    end
end
fprintf('               ');
for ib = 1:nB, fprintf('%10s', tagB.bandLabels{ib}); end
fprintf('\n');
for ia = 1:nA
    fprintf('  %-12s', tagA.bandLabels{ia});
    for ib = 1:nB, fprintf('%10d', ct(ia, ib)); end
    fprintf('\n');
end

end
