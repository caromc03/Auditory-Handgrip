function tag = tagBeatsByHeartRate(idxRPeak, samplingrate, opts)
% tagBeatsByHeartRate  Classify each beat as slow / medium / fast based on
%                      its local (smoothed) heart rate.
%
%   tag = tagBeatsByHeartRate(idxRPeak, samplingrate)
%   tag = tagBeatsByHeartRate(idxRPeak, samplingrate, opts)
%   tag = tagBeatsByHeartRate(idxRPeak, myTime)              % time-axis form
%
%   Use this to split trials by local HR phase: every beat receives a tag
%   (e.g. 'slow' / 'medium' / 'fast') so subsequent trial-level analyses
%   can be conditioned on the HR regime the heart was in around that beat.
%
%   Inputs
%   ------
%   idxRPeak     1 x M vector of R-peak sample indices (from detectRPeaks).
%   samplingrate Hz, OR a time vector of the same length as the original
%                ECG (e.g. results.myTime).
%   opts (struct, all optional):
%     .method          'tertile' (default) — within-subject relative bands
%                                              (balanced count per band)
%                      'quantile'           — custom quantile edges
%                      'absolute'           — fixed bpm thresholds
%     .nBands          number of bands; default 3
%     .quantileEdges   1 x (nBands-1) vector of probabilities in (0,1)
%                       (only for method='quantile';
%                        if missing, equal-width quantiles are used).
%     .absoluteEdges   1 x (nBands-1) vector of bpm thresholds
%                       (only for method='absolute').
%     .labels          cellstr of length nBands.
%                       Defaults: {'slow','medium','fast'} for nBands=3,
%                                 otherwise {'band1', ..., 'bandN'}.
%     .smoothWindow_s  window length for HR smoothing, default 30 s.
%                       Set to 0 to disable smoothing (instantaneous HR).
%     .smoothMethod    'median' (default; robust) | 'mean'
%     .doPlot          logical, default true
%     .ecg             (optional) ECG vector — when supplied, an extra
%                       panel shows the ECG with R-peaks coloured by band.
%     .myTime          (optional) time vector matching .ecg (otherwise the
%                       sample-rate form is used to build it).
%
%   Output struct
%   -------------
%   tag.beatTimes_s   1 x (M-1) time of the END R-peak of each RR pair (s)
%   tag.beatHR_inst   1 x (M-1) instantaneous HR (bpm) = 60 / RR
%   tag.beatHR_smooth 1 x (M-1) smoothed HR (bpm)
%   tag.beatTag       1 x (M-1) categorical label per beat
%   tag.beatTagIdx    1 x (M-1) numeric band index 1..nBands
%   tag.bandEdges     1 x (nBands+1) bpm edges (Inf on the outer sides)
%   tag.bandLabels    cellstr of length nBands
%   tag.bandCounts    1 x nBands beat counts per band
%   tag.method        echo of method used
%   tag.options       resolved options struct
%
%   The first beat of idxRPeak has no preceding RR, so the output has
%   length M-1 and is aligned to the *later* R-peak of each RR pair
%   (so e.g. idxRPeak(2:end) maps to tag.beatTimes_s(1:end)).

if nargin < 2
    error('tagBeatsByHeartRate:InvalidInput', ...
        'idxRPeak and samplingrate (or time vector) are required.');
end
if nargin < 3 || isempty(opts), opts = struct(); end

% -------- Defaults --------
defaults = struct( ...
    'method',         'tertile', ...
    'nBands',         3, ...
    'quantileEdges',  [], ...
    'absoluteEdges',  [], ...
    'labels',         {{}}, ...
    'smoothWindow_s', 30, ...
    'smoothMethod',   'median', ...
    'doPlot',         true, ...
    'ecg',            [], ...
    'myTime',         []);
opts = localFillDefaults(opts, defaults);

% -------- Validate inputs --------
if ~isnumeric(idxRPeak) || ~isvector(idxRPeak) || numel(idxRPeak) < 2
    error('tagBeatsByHeartRate:InvalidInput', ...
        'idxRPeak must be a numeric vector with at least 2 R-peaks.');
end
idxRPeak = idxRPeak(:).';

if isscalar(samplingrate) && samplingrate > 0
    rTimes = (idxRPeak - 1) / samplingrate;
elseif isvector(samplingrate) && numel(samplingrate) >= max(idxRPeak)
    tAxis  = samplingrate(:).';
    rTimes = tAxis(idxRPeak);
else
    error('tagBeatsByHeartRate:InvalidInput', ...
        'samplingrate must be a positive scalar OR a time vector long enough to index R-peaks.');
end

method = lower(opts.method);
if ~any(strcmp(method, {'tertile', 'quantile', 'absolute'}))
    error('tagBeatsByHeartRate:InvalidOption', ...
        'method must be ''tertile'', ''quantile'' or ''absolute''.');
end
if ~isscalar(opts.nBands) || opts.nBands < 2 || opts.nBands ~= round(opts.nBands)
    error('tagBeatsByHeartRate:InvalidOption', ...
        'nBands must be an integer >= 2.');
end
nBands = double(opts.nBands);

% -------- Per-beat HR --------
rr_s     = diff(rTimes);                  % 1 x (M-1) RR in seconds
hrInst   = 60 ./ rr_s;                    % bpm
beatTime = rTimes(2:end);                 % aligned to second R of each RR

% Drop non-finite (e.g. duplicate R-peaks) — keep as NaN so length stays
hrInst(~isfinite(hrInst)) = NaN;

% -------- Smoothing --------
if opts.smoothWindow_s > 0 && sum(~isnan(hrInst)) >= 2
    % Time-aware moving window using movmedian/movmean with the SamplePoints
    % option ensures the window is in SECONDS rather than #-of-beats, which
    % is the right thing because HR fluctuates on time scales (~ breathing).
    switch lower(opts.smoothMethod)
        case 'median'
            hrSmooth = movmedian(hrInst, opts.smoothWindow_s, ...
                                 'omitnan', 'SamplePoints', beatTime);
        case 'mean'
            hrSmooth = movmean(hrInst, opts.smoothWindow_s, ...
                               'omitnan', 'SamplePoints', beatTime);
        otherwise
            error('tagBeatsByHeartRate:InvalidOption', ...
                'smoothMethod must be ''median'' or ''mean''.');
    end
else
    hrSmooth = hrInst;
end

% -------- Band edges --------
validHR = hrSmooth(~isnan(hrSmooth));
switch method
    case 'tertile'
        probs     = (1:nBands-1) / nBands;
        innerEdge = quantile(validHR, probs);
    case 'quantile'
        if isempty(opts.quantileEdges)
            probs = (1:nBands-1) / nBands;
        else
            probs = opts.quantileEdges(:).';
            if numel(probs) ~= nBands-1
                error('tagBeatsByHeartRate:InvalidOption', ...
                    'quantileEdges must have length nBands-1 (= %d).', nBands-1);
            end
            if any(probs <= 0) || any(probs >= 1) || any(diff(probs) <= 0)
                error('tagBeatsByHeartRate:InvalidOption', ...
                    'quantileEdges must be strictly increasing values in (0,1).');
            end
        end
        innerEdge = quantile(validHR, probs);
    case 'absolute'
        if isempty(opts.absoluteEdges)
            error('tagBeatsByHeartRate:InvalidOption', ...
                'absoluteEdges must be provided for method=''absolute''.');
        end
        innerEdge = opts.absoluteEdges(:).';
        if numel(innerEdge) ~= nBands-1
            error('tagBeatsByHeartRate:InvalidOption', ...
                'absoluteEdges must have length nBands-1 (= %d).', nBands-1);
        end
        if any(diff(innerEdge) <= 0)
            error('tagBeatsByHeartRate:InvalidOption', ...
                'absoluteEdges must be strictly increasing.');
        end
end
bandEdges = [-Inf, innerEdge, Inf];

% -------- Labels --------
if isempty(opts.labels)
    if nBands == 3
        labels = {'slow', 'medium', 'fast'};
    else
        labels = arrayfun(@(k) sprintf('band%d', k), 1:nBands, ...
                          'UniformOutput', false);
    end
else
    labels = cellstr(opts.labels);
    if numel(labels) ~= nBands
        error('tagBeatsByHeartRate:InvalidOption', ...
            'labels must have length nBands (= %d).', nBands);
    end
end

% -------- Assign band index per beat --------
beatTagIdx = nan(size(hrSmooth));
for k = 1:nBands
    inBand = hrSmooth >  bandEdges(k) & hrSmooth <= bandEdges(k+1);
    beatTagIdx(inBand) = k;
end
% Beats with NaN HR stay NaN.

% Build categorical tag (with explicit category order so plots/tables sort
% in the natural slow->fast order).  NaN-tag beats are left as <undefined>.
beatTagStr = repmat({''}, 1, numel(beatTagIdx));
for k = 1:nBands
    beatTagStr(beatTagIdx == k) = labels(k);
end
beatTag = categorical(beatTagStr, labels, 'Ordinal', true);

% -------- Counts --------
bandCounts = zeros(1, nBands);
for k = 1:nBands
    bandCounts(k) = sum(beatTagIdx == k);
end

% -------- Report --------
fprintf('  HR tagging (%s): %.1f-%.1f bpm (med %.1f)  slow=%d  med=%d  fast=%d\n', ...
    method, min(validHR), max(validHR), median(validHR), ...
    bandCounts(1), bandCounts(2), bandCounts(3));

% -------- Output struct --------
tag.beatTimes_s   = beatTime;
tag.beatHR_inst   = hrInst;
tag.beatHR_smooth = hrSmooth;
tag.beatTag       = beatTag;
tag.beatTagIdx    = beatTagIdx;
tag.bandEdges     = bandEdges;
tag.bandLabels    = labels;
tag.bandCounts    = bandCounts;
tag.method        = method;
tag.options       = opts;

% -------- Plot --------
if opts.doPlot
    localPlot(tag, idxRPeak, samplingrate);
end

end

% =========================================================================

function opts = localFillDefaults(opts, defaults)
fn = fieldnames(defaults);
for k = 1:numel(fn)
    if ~isfield(opts, fn{k}) || isempty(opts.(fn{k}))
        opts.(fn{k}) = defaults.(fn{k});
    end
end
end

% -------------------------------------------------------------------------

function localPlot(tag, idxRPeak, samplingrate)

nBands  = numel(tag.bandLabels);
% Distinct ordered colours (cool->warm) so slow=cool, fast=warm.
cmap    = [0.20 0.45 0.95;   ...
           0.55 0.75 0.40;   ...
           0.95 0.45 0.20;   ...
           0.85 0.20 0.55;   ...
           0.40 0.20 0.80];
cmap    = cmap(1:nBands, :);

hasEcg = ~isempty(tag.options.ecg);
nRows  = 2 + double(hasEcg);

figure,
% --- Top panel: smoothed HR with band shading -------------------------
subplot(nRows,1,1), hold on

yLo = min([tag.beatHR_inst, tag.beatHR_smooth], [], 'omitnan');
yHi = max([tag.beatHR_inst, tag.beatHR_smooth], [], 'omitnan');
if ~isfinite(yLo) || ~isfinite(yHi)
    yLo = 40; yHi = 120;
end
yPad = 0.05 * (yHi - yLo + eps);
yLim = [yLo - yPad, yHi + yPad];

xLim = [min(tag.beatTimes_s), max(tag.beatTimes_s)];

% Horizontal band shading
for k = 1:nBands
    lo = max(tag.bandEdges(k),   yLim(1));
    hi = min(tag.bandEdges(k+1), yLim(2));
    if hi <= lo, continue; end
    patch([xLim(1) xLim(2) xLim(2) xLim(1)], [lo lo hi hi], cmap(k,:), ...
          'EdgeColor', 'none', 'FaceAlpha', 0.15, ...
          'HandleVisibility', 'off');
end

plot(tag.beatTimes_s, tag.beatHR_inst, '.', ...
     'Color', [0.55 0.55 0.55], 'MarkerSize', 6, ...
     'DisplayName', 'instantaneous HR');
plot(tag.beatTimes_s, tag.beatHR_smooth, '-', ...
     'Color', [0 0 0], 'LineWidth', 1.4, ...
     'DisplayName', sprintf('smoothed HR (%g s, %s)', ...
                            tag.options.smoothWindow_s, tag.options.smoothMethod));

% Horizontal lines for inner edges
for k = 2:numel(tag.bandEdges)-1
    yline(tag.bandEdges(k), 'k--', 'Alpha', 0.6, 'HandleVisibility', 'off');
end

xlim(xLim); ylim(yLim);
xlabel('Time (s)'); ylabel('Heart rate (bpm)');
title(sprintf('Beat HR with %d-band classification (%s)', ...
              nBands, tag.method));
legend('show', 'Location', 'best');

% --- Middle panel: histogram of smoothed HR ---------------------------
subplot(nRows,1,2), hold on
edgesHist = linspace(min(tag.beatHR_smooth, [], 'omitnan'), ...
                     max(tag.beatHR_smooth, [], 'omitnan'), 40);
[counts, ctrs] = histcounts(tag.beatHR_smooth, edgesHist);
ctrCenters = 0.5 * (ctrs(1:end-1) + ctrs(2:end));
% colour bars by which band each centre falls into
barColours = zeros(numel(ctrCenters), 3);
for j = 1:numel(ctrCenters)
    for k = 1:nBands
        if ctrCenters(j) > tag.bandEdges(k) && ctrCenters(j) <= tag.bandEdges(k+1)
            barColours(j, :) = cmap(k, :);
            break;
        end
    end
end
for j = 1:numel(ctrCenters)
    bar(ctrCenters(j), counts(j), ctrs(j+1)-ctrs(j), ...
        'FaceColor', barColours(j, :), 'EdgeColor', 'none', ...
        'HandleVisibility', 'off');
end
for k = 2:numel(tag.bandEdges)-1
    xline(tag.bandEdges(k), 'k--', 'Alpha', 0.6, 'HandleVisibility', 'off');
end

xlabel('Smoothed HR (bpm)');
ylabel('Beat count');
title(sprintf('HR distribution  —  counts per band: %s', ...
              strjoin(arrayfun(@(k) sprintf('%s=%d', tag.bandLabels{k}, tag.bandCounts(k)), ...
                               1:nBands, 'UniformOutput', false), ', ')));

% --- Bottom panel: ECG with R-peaks coloured by HR band ---------------
if hasEcg
    ecg = tag.options.ecg(:).';
    if ~isempty(tag.options.myTime) && numel(tag.options.myTime) == numel(ecg)
        tEcg = tag.options.myTime(:).';
    elseif isscalar(samplingrate)
        tEcg = (0:numel(ecg)-1) / samplingrate;
    else
        tEcg = samplingrate(:).';
    end

    subplot(nRows,1,3), hold on
    plot(tEcg, ecg, 'Color', [0.35 0.35 0.35], 'HandleVisibility', 'off');

    % R-peaks are length M; beat tags are length M-1 and refer to the
    % SECOND R-peak of each RR pair, so we plot idxRPeak(2:end).
    rIdxTagged = idxRPeak(2:end);
    yRP        = ecg(rIdxTagged);
    xRP        = tEcg(rIdxTagged);

    for k = 1:nBands
        sel = tag.beatTagIdx == k;
        if ~any(sel), continue; end
        plot(xRP(sel), yRP(sel), '^', ...
             'Color', cmap(k, :), 'MarkerFaceColor', cmap(k, :), ...
             'MarkerSize', 6, ...
             'DisplayName', sprintf('%s (n=%d)', tag.bandLabels{k}, tag.bandCounts(k)));
    end

    xlabel('Time (s)'); ylabel('ECG');
    title('R-peaks coloured by HR band');
    legend('show', 'Location', 'best');
end

end
