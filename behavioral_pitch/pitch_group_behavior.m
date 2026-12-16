function G = pitch_group_behavior(paths, participants, opts)
% PITCH_GROUP_BEHAVIOR  Group figures and summary table of the pitch-task pilots.
%
%   G = pitch_group_behavior(paths)                       everyone found in data/pitch_pilot
%   G = pitch_group_behavior(paths, {'P001', 'P003'})     only these participants
%   G = pitch_group_behavior(paths, participants, opts)   opts: see pitch_options
%
% Every participant is loaded from their own files (pitch_load_participant) and summarized
% (pitch_participant_summary); nothing is read from the individual figures. With few participants
% the figures show EVERY PERSON (one line or one marker each) and one mean across all of them, not
% group averages. The limit on keys played per answer is shown by the marker: FILLED = a limit
% ('3 tries'), OPEN = no limit; online and lab runs are not told apart. Figures name no participant,
% only n.
%
% Saved in paths.pitch.groupResults:
%   group_pitch_accuracy.png             error size from the first key to the final answer (one line
%                                        per person), how the errors are spread (first key over
%                                        final answer, everyone together), prediction error
%   group_pitch_perceptual_bias.png      pull toward the prediction on ordinary rounds: one fitted
%                                        line per person and their mean, first key and final answer
%                                        (the single rounds are in each person's own figure)
%   group_pitch_bias_surprise.png        pull on ordinary rounds against shift rounds (changepoint)
%                                        and stray rounds (oddball), one line per person, with
%                                        95% intervals
%   group_pitch_bias_after_surprise.png  pull of the first key in the rounds after a shift / stray
%   group_pitch_prediction_update.png    how far predictions moved after a shift, after a stray and
%                                        on ordinary rounds, one line per person
%   group_pitch_summary.csv / .mat       one row per participant with every summary number
%                                        (practice errors included; these are in no figure)
% G: labels, summary (struct array, one per participant), condition (cell), conditions (list),
%    conditionN, limited (true = that participant had a limit on keys played).

if nargin < 2 || isempty(participants), participants = pitch_list_participants(paths); end
if nargin < 3, opts = struct(); end
opts = pitch_options(opts);
st = pitch_style();
outDir = paths.pitch.groupResults;
if ~exist(outDir, 'dir'), mkdir(outDir); end

%% Load and summarize everyone
summary = []; labels = {}; pairs = {};
for i = 1:numel(participants)
    p = pitch_participant_paths(paths, participants{i});
    try
        B = pitch_load_participant(p);
    catch err
        fprintf('  SKIPPED %s: %s\n', participants{i}, err.message);
        continue;
    end
    S = pitch_participant_summary(B, opts);
    if S.nMain == 0
        fprintf('  SKIPPED %s: no main-session rounds (practice only).\n', participants{i});
        continue;
    end
    if S.n_CP == 0 || S.n_OB == 0
        fprintf('  NOTE: %s has only one of the two styles; the other one stays empty in the figures.\n', participants{i});
    end
    if isempty(summary), summary = S; else, summary(end + 1) = S; end %#ok<AGROW>
    labels{end + 1} = participants{i}; %#ok<AGROW>
    pairs{end + 1} = pitch_pair_trials(B); %#ok<AGROW>
end
nP = numel(labels);
if nP == 0
    error('pitch_group_behavior: no participant with main-session rounds.');
end

%% Limit on keys played: shown by the marker (filled = limit, open = no limit)
maxKeys = [summary.maxKeys];
levels = unique(maxKeys);                               % 0 (no limit) first
nC = numel(levels);
condNames = cell(1, nC); condN = zeros(1, nC);
for c = 1:nC
    members = find(maxKeys == levels(c));
    condNames{c} = summary(members(1)).condition;
    condN(c) = numel(members);
end
limited = maxKeys > 0;
G = struct('labels', {labels}, 'summary', summary, 'condition', {{summary.condition}}, 'conditions', {condNames}, ...
    'conditionN', condN, 'limited', limited);

fprintf('\n==== Pitch pilots, group: n = %d participants ====\n', nP);
for c = 1:nC, fprintf('  %s: n = %d\n', condNames{c}, condN(c)); end
local_write_table(summary, outDir);

dark = [0.2 0.2 0.2];
limitKey = {};
if any(limited)
    limitKey{end + 1} = {'dot', st.grey, sprintf('filled: %s (n = %d)', strjoin(condNames(levels > 0), ' / '), sum(limited))};
end
if any(~limited)
    limitKey{end + 1} = {'circle', st.grey, sprintf('open: no limit (n = %d)', sum(~limited))};
end
meanKey = {};
if nP >= 2, meanKey = {{'tick', dark, 'mean of all participants'}}; end
off = zeros(1, nP);                                     % small sideways shift so that people do not hide each other
if nP > 1, off = linspace(-0.10, 0.10, nP); end
who = sprintf('One line = one participant (n = %d).', nP);


%% Figure 1: accuracy
fig = pitch_new_figure(1500, 640, opts);
pitch_figure_title(fig, sprintf('Pitch pilots (n = %d) | Accuracy: from the first key to the final answer', nP));

% left: first key -> final answer, one line per person
ax = axes('Parent', fig, 'Position', [0.060 0.235 0.235 0.615]);
hold(ax, 'on');
first = [summary.firstKeyAbsErr_ALL]; final = [summary.absErr_ALL];
top = 1.18 * max([first, final, 0.6]);
plot(ax, [0.5 2.5], [0.5 0.5], ':', 'Color', [0.6 0.6 0.6], 'LineWidth', 1);
text(2.48, 0.5, 'one key', 'Parent', ax, 'FontSize', st.font - 3, 'Color', [0.4 0.4 0.4], 'HorizontalAlignment', 'right', 'VerticalAlignment', 'bottom');
for i = 1:nP
    if isfinite(first(i)) && isfinite(final(i))
        plot(ax, [1 2] + off(i), [first(i) final(i)], '-', 'Color', [0.72 0.72 0.72], 'LineWidth', 1.3);
    end
end
for i = 1:nP
    local_mark(ax, 1 + off(i), first(i), st.firstKey, 'o', limited(i), 9);
    local_mark(ax, 2 + off(i), final(i), st.final, 'o', limited(i), 9);
end
local_mean_tick(ax, 1, first, 0.30, dark);
local_mean_tick(ax, 2, final, 0.30, dark);
set(ax, 'XLim', [0.5 2.5], 'YLim', [0 top], 'XTick', [1 2], 'XTickLabel', {'First key', 'Final answer'}, ...
    'FontSize', st.font, 'Box', 'off', 'TickDir', 'out', 'LineWidth', 1);
ylabel(ax, 'Mean error size (semitones)', 'FontSize', st.font);
title(ax, 'Error size', 'FontSize', st.fontTitle, 'FontWeight', 'normal');

% middle: how the errors are spread, first key laid over final answer, everyone together
ax = axes('Parent', fig, 'Position', [0.365 0.235 0.365 0.615]);
hold(ax, 'on');
centers = summary(1).errCenters; edge = 4;
show = abs(centers) <= edge + 1e-9;
Mfinal = nan(nP, numel(centers)); Mfirst = nan(nP, numel(centers));
for i = 1:nP
    Mfinal(i, :) = summary(i).errPctFinal(3, :);
    Mfirst(i, :) = summary(i).errPctFirst(3, :);
end
muFinal = local_colmean(Mfinal); muFirst = local_colmean(Mfirst);
bar(ax, centers(show), muFinal(show), 1, 'FaceColor', [0.32 0.32 0.32], 'EdgeColor', 'w');
xs = [centers(show) - 0.25; centers(show) + 0.25]; ys = [muFirst(show); muFirst(show)];
plot(ax, xs(:), ys(:), '-', 'Color', st.firstKey, 'LineWidth', 2.4);
topH = max(10, 10 * ceil(max([muFinal, muFirst]) * 1.45 / 10));
notes = {sprintf('exact answers: first key %.0f%%, final answer %.0f%%', local_mean([summary.firstKeyPctExact_ALL]), local_mean([summary.pctExact_ALL])), ...
         sprintf('within one key: first key %.0f%%, final answer %.0f%%', sum(muFirst(abs(centers) <= 0.5 + 1e-9)), sum(muFinal(abs(centers) <= 0.5 + 1e-9)))};
beyondFirst = 100 - sum(muFirst(show)); beyondFinal = 100 - sum(muFinal(show));
if beyondFirst > 0.05 || beyondFinal > 0.05
    notes{end + 1} = sprintf('beyond %d st (not shown): first key %.1f%%, final answer %.1f%%', edge, max(beyondFirst, 0), max(beyondFinal, 0));
end
text(0.03, 0.97, notes, 'Parent', ax, 'Units', 'normalized', 'VerticalAlignment', 'top', 'FontSize', st.font - 2);
set(ax, 'XLim', [-edge - 0.5, edge + 0.5], 'YLim', [0 topH], 'XTick', -edge:1:edge, 'FontSize', st.font, 'Box', 'off', 'TickDir', 'out', 'LineWidth', 1);
xlabel(ax, 'Error: answer minus note (semitones)', 'FontSize', st.font);
ylabel(ax, '% of rounds', 'FontSize', st.font);
title(ax, 'How the errors are spread', 'FontSize', st.fontTitle, 'FontWeight', 'normal');

% right: prediction error, changepoint -> oddball
ax = axes('Parent', fig, 'Position', [0.800 0.235 0.185 0.615]);
hold(ax, 'on');
pcp = [summary.predAbsErr_CP]; pob = [summary.predAbsErr_OB];
for i = 1:nP
    if isfinite(pcp(i)) && isfinite(pob(i))
        plot(ax, [1 2] + off(i), [pcp(i) pob(i)], '-', 'Color', [0.72 0.72 0.72], 'LineWidth', 1.3);
    end
end
for i = 1:nP
    local_mark(ax, 1 + off(i), pcp(i), st.cp, st.styleMarkers{1}, limited(i), 9);
    local_mark(ax, 2 + off(i), pob(i), st.ob, st.styleMarkers{2}, limited(i), 9);
end
local_mean_tick(ax, 1, pcp, 0.30, dark);
local_mean_tick(ax, 2, pob, 0.30, dark);
v = [pcp, pob]; v = v(isfinite(v)); if isempty(v), v = 1; end
set(ax, 'XLim', [0.5 2.5], 'YLim', [0, 1.18 * max(v)], 'XTick', [1 2], 'XTickLabel', {'Changepoint', 'Oddball'}, ...
    'FontSize', st.font, 'Box', 'off', 'TickDir', 'out', 'LineWidth', 1);
ylabel(ax, 'Mean error size (semitones)', 'FontSize', st.font);
title(ax, 'Predicting the next note', 'FontSize', st.fontTitle, 'FontWeight', 'normal');

entries = [{{'dot', st.firstKey, 'first key played'}, {'dot', st.final, 'final answer'}, {'dot', st.cp, 'changepoint'}, {'square', st.ob, 'oddball'}}, limitKey, meanKey];
pitch_legend_row(fig, [0.060 0.005 0.925 0.115], entries, ...
    [who ' Middle panel: bars = final answer, line = first key; mean over participants, each counting equally. One key = 0.5 semitones.'], st.font - 1);
pitch_save_figure(fig, outDir, 'group_pitch_accuracy', opts);


%% Figure 2: pull toward the prediction on ordinary rounds (one fitted line per person, no single rounds)
fig = pitch_new_figure(1400, 740, opts);
pitch_figure_title(fig, sprintf('Pitch pilots (n = %d) | Is the answer pulled toward the prediction? Ordinary rounds', nP));
area = [0.070 0.205 0.985 0.875];
xl = opts.groupScatterLimits(1);
yNames = {'firstKeyError', 'perceptualError'};
slopeNames = {'biasFirst_ALL_normal', 'biasFinal_ALL_normal'};
posNames = {'biasFirstPos_ALL_normal', 'biasFinalPos_ALL_normal'};
panelNames = {'First key played', 'Final answer'};
lineCols = {st.firstKey, st.final};
% the fitted line of every person (ordinary rounds, both styles), for both answers first, so that
% the two panels get the same axes
slopes = nan(2, nP); icepts = nan(2, nP); xFrom = nan(2, nP); xTo = nan(2, nP);
for r = 1:2
    for i = 1:nP
        sel = ~pairs{i}.isSurprise;
        x = pairs{i}.predictionError(sel); y = pairs{i}.(yNames{r})(sel);
        [bFit, ~, ~, aFit, ok] = pitch_fit_slope(x, y, opts.minTrialsRegress);
        if ~ok, continue; end
        g = isfinite(x) & isfinite(y);
        slopes(r, i) = bFit; icepts(r, i) = aFit;
        xFrom(r, i) = max(min(x(g)), -xl); xTo(r, i) = min(max(x(g)), xl);
    end
end
ends = [icepts + slopes .* xFrom, icepts + slopes .* xTo];
ends = abs(ends(isfinite(ends)));
yl = opts.groupScatterLimits(2);
if ~isempty(ends), yl = max(yl, ceil(max(ends) + 0.2)); end
for r = 1:2
    ax = axes('Parent', fig, 'Position', pitch_panel_position(1, 2, 1, r, area, [0.075 0]));
    hold(ax, 'on');
    plot(ax, [-xl xl], [0 0], ':', 'Color', [0.55 0.55 0.55], 'LineWidth', 1);
    plot(ax, [0 0], [-yl yl], ':', 'Color', [0.55 0.55 0.55], 'LineWidth', 1);
    d = min(xl, yl);
    plot(ax, [-d d], [-d d], '--', 'Color', [0.78 0.78 0.78], 'LineWidth', 1);      % slope 1: answer on the prediction
    for i = 1:nP
        if ~isfinite(slopes(r, i)), continue; end
        xr = [xFrom(r, i), xTo(r, i)];
        ls = '--'; if limited(i), ls = '-'; end
        plot(ax, xr, icepts(r, i) + slopes(r, i) * xr, ls, 'Color', [0.38 0.38 0.38], 'LineWidth', 1.5);
    end
    have = isfinite(slopes(r, :));
    msg = {'too few rounds for a line'};
    if any(have)
        mb = mean(slopes(r, have)); ma = mean(icepts(r, have));
        plot(ax, [-xl xl], ma + mb * [-xl xl], '-', 'Color', lineCols{r}, 'LineWidth', 3.4);
        if sum(have) >= 2
            msg = {sprintf('mean slope %s (participants: %s to %s)', local_f2(mb), local_f2(min(slopes(r, have))), local_f2(max(slopes(r, have))))};
        else
            msg = {sprintf('slope %s', local_f2(mb))};
        end
        pos = [summary.(posNames{r})]; pos = pos(isfinite(pos));
        if ~isempty(pos)
            msg{end + 1} = sprintf('with the note''s position in the fit: %s', local_f2(mean(pos))); %#ok<AGROW>
        end
    end
    text(0.03, 0.985, msg, 'Parent', ax, 'Units', 'normalized', 'VerticalAlignment', 'top', 'FontSize', st.font - 1);
    set(ax, 'XLim', [-xl xl], 'YLim', [-yl, 1.30 * yl], 'YTick', -yl:1:yl, 'FontSize', st.font, 'Box', 'off', 'TickDir', 'out', 'LineWidth', 1);
    xlabel(ax, 'Prediction minus note (semitones)', 'FontSize', st.font);
    if r == 1, ylabel(ax, 'Answer minus note (semitones)', 'FontSize', st.font); end
    title(ax, panelNames{r}, 'FontSize', st.fontTitle, 'FontWeight', 'normal', 'Color', lineCols{r});
end
entries = {};
if any(limited), entries{end + 1} = {'line', [0.38 0.38 0.38], sprintf('fitted line of one participant, %s', strjoin(condNames(levels > 0), ' / '))}; end
if any(~limited), entries{end + 1} = {'dashed', [0.38 0.38 0.38], 'fitted line of one participant, no limit'}; end
if nP >= 2, entries{end + 1} = {'tick', dark, 'mean of the participants'' lines'}; end
pitch_legend_row(fig, [0.070 0.005 0.92 0.105], entries, ...
    'Tilting upward = answer pulled toward the prediction. Flat = no pull (slope 0); pale dashed diagonal = answer on the prediction (slope 1). Ordinary rounds, both styles.', st.font - 1);
pitch_save_figure(fig, outDir, 'group_pitch_perceptual_bias', opts);
% the slopes in this figure are the summary's own numbers (kept in step by using the same fit)
for r = 1:2
    dd = abs(slopes(r, :) - [summary.(slopeNames{r})]);
    dd = dd(isfinite(dd));
    if ~isempty(dd) && max(dd) > 1e-9
        warning('pitch:groupSlope', 'Slopes drawn in group_pitch_perceptual_bias differ from the summary table by up to %.3g.', max(dd));
    end
end


%% Figure 3: pull on ordinary rounds against shift rounds (changepoint) and stray rounds (oddball)
fig = pitch_new_figure(1300, 900, opts);
pitch_figure_title(fig, sprintf('Pitch pilots (n = %d) | Pull toward the prediction: ordinary rounds against shift / stray rounds', nP));
area = [0.085 0.150 0.985 0.900]; gaps = [0.075 0.125];
which = {'biasFirst', 'biasFinal'}; whichPos = {'biasFirstPos', 'biasFinalPos'};
rowLab = {'First key played: pull (slope)', 'Final answer: pull (slope)'};
allv = [];
for r = 1:2
    for s = 1:2
        for k = 1:2
            f = sprintf('%s_%s_%s', which{r}, st.styleShort{s}, local_kind(k));
            allv = [allv, summary.(f), summary.([f '_lo']), summary.([f '_hi'])]; %#ok<AGROW>
        end
    end
end
allv = allv(isfinite(allv)); if isempty(allv), allv = [0 0.5]; end
ylo = max(-0.6, min(-0.2, floor(min(allv) * 10) / 10)); yhi = min(1.0, max(0.6, ceil(max(allv) * 10) / 10));
ytop = yhi + 0.20 * (yhi - ylo);                         % head room for the text
nEv = zeros(1, 0);
for r = 1:2
    for s = 1:2
        ax = axes('Parent', fig, 'Position', pitch_panel_position(2, 2, r, s, area, gaps));
        hold(ax, 'on');
        plot(ax, [0.5 2.5], [0 0], '-', 'Color', [0.7 0.7 0.7], 'LineWidth', 1);
        fo = sprintf('%s_%s_normal', which{r}, st.styleShort{s}); fe = sprintf('%s_%s_surprise', which{r}, st.styleShort{s});
        vo = [summary.(fo)]; ve = [summary.(fe)];
        if r == 1, nEv = [nEv, summary.([fe '_n'])]; end %#ok<AGROW>
        for i = 1:nP
            if isfinite(vo(i)) && isfinite(ve(i))
                plot(ax, [1 2] + off(i), [vo(i) ve(i)], '-', 'Color', [0.75 0.75 0.75], 'LineWidth', 1.2);
            end
        end
        for i = 1:nP
            local_interval(ax, 1 + off(i), summary(i).([fo '_lo']), summary(i).([fo '_hi']), st.normal, ylo, yhi);
            local_interval(ax, 2 + off(i), summary(i).([fe '_lo']), summary(i).([fe '_hi']), st.styleColors{s}, ylo, yhi);
        end
        for i = 1:nP
            local_mark(ax, 1 + off(i), vo(i), st.normal, st.styleMarkers{s}, limited(i), 9);
            local_mark(ax, 2 + off(i), ve(i), st.styleColors{s}, st.styleMarkers{s}, limited(i), 9);
        end
        local_mean_tick(ax, 1, vo, 0.30, dark);
        local_mean_tick(ax, 2, ve, 0.30, dark);
        po = [summary.(sprintf('%s_%s_normal', whichPos{r}, st.styleShort{s}))]; pe = [summary.(sprintf('%s_%s_surprise', whichPos{r}, st.styleShort{s}))];
        evName = strrep(st.surpriseNames{s}, ' rounds', '');
        text(0.03, 0.985, {sprintf('mean: ordinary %s, %s %s', local_num(vo), evName, local_num(ve)), ...
            sprintf('with the note''s position in the fit: ordinary %s, %s %s', local_num(po), evName, local_num(pe))}, ...
            'Parent', ax, 'Units', 'normalized', 'VerticalAlignment', 'top', 'FontSize', st.font - 2);
        set(ax, 'XLim', [0.5 2.5], 'YLim', [ylo ytop], 'XTick', [1 2], 'XTickLabel', {'ordinary rounds', st.surpriseNames{s}}, ...
            'FontSize', st.font, 'Box', 'off', 'TickDir', 'out', 'LineWidth', 1);
        if s == 1, ylabel(ax, rowLab{r}, 'FontSize', st.font); end
        if r == 1, title(ax, st.styleNames{s}, 'FontSize', st.fontTitle, 'FontWeight', 'normal', 'Color', st.styleColors{s}); end
    end
end
nEv = nEv(nEv > 0);
restsOn = '';
if ~isempty(nEv), restsOn = sprintf(' A shift / stray slope rests on %s rounds per participant.', local_range(nEv)); end
entries = [{{'dot', st.normal, 'ordinary rounds'}, {'dot', st.cp, 'shift rounds'}, {'square', st.ob, 'stray rounds'}}, limitKey, meanKey];
pitch_legend_row(fig, [0.085 0.005 0.90 0.085], entries, ...
    [who ' Bars: 95% interval (rounds treated as independent; cut at the panel edge).' restsOn], st.font - 1);
pitch_save_figure(fig, outDir, 'group_pitch_bias_surprise', opts);


%% Figure 4: pull of the first key in the rounds after a shift / stray
lags = summary(1).lags;
fig = pitch_new_figure(1400, 600, opts);
pitch_figure_title(fig, sprintf('Pitch pilots (n = %d) | First key played: pull toward the prediction in the rounds after a shift / stray', nP));
area = [0.065 0.250 0.985 0.850];
allv = [];
for i = 1:nP, allv = [allv; summary(i).lagFirst(:)]; end %#ok<AGROW>
allv = allv(isfinite(allv));
if isempty(allv), allv = [0; 0.5]; end
ylo = max(-0.8, min(-0.2, floor(min(allv) * 5) / 5)); yhi = min(1.4, max(0.6, ceil(max(allv) * 5) / 5));
ybot = ylo - 0.14 * (yhi - ylo);                         % room for the number of rounds
for s = 1:3
    ax = axes('Parent', fig, 'Position', pitch_panel_position(1, 3, 1, s, area, [0.05 0]));
    hold(ax, 'on');
    col = st.styleColors{s};
    light = col + 0.55 * (1 - col);
    plot(ax, [lags(1) - 0.5, lags(end) + 0.5], [0 0], '-', 'Color', [0.7 0.7 0.7], 'LineWidth', 1);
    M = nan(nP, numel(lags)); N = zeros(nP, numel(lags));
    for i = 1:nP
        M(i, :) = summary(i).lagFirst(s, :);
        N(i, :) = double(summary(i).lagN(s, :));
        good = isfinite(M(i, :));
        if ~any(good), continue; end
        yy = min(max(M(i, good), ylo), yhi);
        plot(ax, lags(good), yy, '-', 'Color', light, 'LineWidth', 1.3);
        face = 'w'; if limited(i), face = light; end
        plot(ax, lags(good), yy, st.styleMarkers{s}, 'MarkerSize', 5, 'MarkerFaceColor', face, 'MarkerEdgeColor', light, 'LineWidth', 1.1);
    end
    mu = local_colmean(M);
    good = isfinite(mu);
    if nP >= 2 && any(good)
        plot(ax, lags(good), mu(good), ['-' st.styleMarkers{s}], 'Color', col, 'LineWidth', 2.6, 'MarkerSize', 9, 'MarkerFaceColor', col, 'MarkerEdgeColor', 'w');
    end
    for k = 1:numel(lags)
        nk = N(isfinite(M(:, k)), k);
        if isempty(nk), continue; end
        text(lags(k), ybot + 0.02 * (yhi - ylo), ['n=' local_range(nk')], 'Parent', ax, 'FontSize', st.font - 3, 'Color', [0.4 0.4 0.4], ...
            'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom');
    end
    set(ax, 'XLim', [lags(1) - 0.5, lags(end) + 0.5], 'YLim', [ybot yhi], 'XTick', lags, 'FontSize', st.font, 'Box', 'off', 'TickDir', 'out', 'LineWidth', 1);
    xlabel(ax, sprintf('Rounds since the last %s', strrep(strrep(st.surpriseNames{s}, ' rounds', ''), ' / ', ' or ')), 'FontSize', st.font);
    if s == 1, ylabel(ax, 'First key: pull toward the prediction (slope)', 'FontSize', st.font); end
    title(ax, st.styleNames{s}, 'FontSize', st.fontTitle, 'FontWeight', 'normal', 'Color', col);
end
entries = [{{'line', [0.70 0.70 0.70], 'thin lines: one participant each'}}, limitKey];
if nP >= 2, entries{end + 1} = {'tick', dark, 'thick line: mean of all participants'}; end
pitch_legend_row(fig, [0.065 0.005 0.92 0.125], entries, ...
    '0 = the shift / stray round itself. Slope 0 = no pull, 1 = answer on the prediction. n = rounds per participant behind each point (lowest to highest). Lines are cut at the panel edge.', st.font - 1);
pitch_save_figure(fig, outDir, 'group_pitch_bias_after_surprise', opts);


%% Figure 5: how far predictions moved
fig = pitch_new_figure(1300, 640, opts);
pitch_figure_title(fig, sprintf('Pitch pilots (n = %d) | How far the prediction moved toward the last note', nP));
names = {{'learn_CP_surprise', 'learn_OB_surprise'}, {'learn_CP_normal', 'learn_OB_normal'}};
ticks = {{'after a shift (changepoint)', 'after a stray (oddball)'}, {'changepoint', 'oddball'}};
titles = {'After a shift or a stray', 'Ordinary rounds'};
positions = {[0.075 0.235 0.50 0.615], [0.665 0.235 0.32 0.615]};
allv = [];
for q = 1:2
    for s = 1:2
        allv = [allv, summary.(names{q}{s}), summary.([names{q}{s} '_lo']), summary.([names{q}{s} '_hi'])]; %#ok<AGROW>
    end
end
allv = allv(isfinite(allv)); if isempty(allv), allv = [0 1]; end
ylo = max(-0.6, min(-0.2, floor(min(allv) * 5) / 5)); yhi = min(1.8, max(1.2, ceil(max(allv) * 5) / 5));
for q = 1:2
    ax = axes('Parent', fig, 'Position', positions{q});
    hold(ax, 'on');
    plot(ax, [0.5 2.5], [0 0], '-', 'Color', [0.7 0.7 0.7], 'LineWidth', 1);
    plot(ax, [0.5 2.5], [1 1], '-', 'Color', [0.7 0.7 0.7], 'LineWidth', 1);
    text(2.48, 1, 'moved all the way', 'Parent', ax, 'FontSize', st.font - 3, 'Color', [0.4 0.4 0.4], 'HorizontalAlignment', 'right', 'VerticalAlignment', 'bottom');
    text(2.48, 0, 'not moved', 'Parent', ax, 'FontSize', st.font - 3, 'Color', [0.4 0.4 0.4], 'HorizontalAlignment', 'right', 'VerticalAlignment', 'top');
    v1 = [summary.(names{q}{1})]; v2 = [summary.(names{q}{2})];
    if q == 2 && ~isempty(opts.averagingReference)
        plot(ax, [0.62 1.38], [1 1] * opts.averagingReference, ':', 'Color', [0.35 0.35 0.35], 'LineWidth', 1.6);
        text(0.62, opts.averagingReference - 0.025 * (yhi - ylo), 'averaging the notes', 'Parent', ax, 'FontSize', st.font - 3, 'Color', [0.35 0.35 0.35], ...
            'HorizontalAlignment', 'left', 'VerticalAlignment', 'top');
    end
    for i = 1:nP
        if isfinite(v1(i)) && isfinite(v2(i))
            plot(ax, [1 2] + off(i), [v1(i) v2(i)], '-', 'Color', [0.75 0.75 0.75], 'LineWidth', 1.2);
        end
    end
    for i = 1:nP
        local_interval(ax, 1 + off(i), summary(i).([names{q}{1} '_lo']), summary(i).([names{q}{1} '_hi']), st.cp, ylo, yhi);
        local_interval(ax, 2 + off(i), summary(i).([names{q}{2} '_lo']), summary(i).([names{q}{2} '_hi']), st.ob, ylo, yhi);
    end
    for i = 1:nP
        local_mark(ax, 1 + off(i), min(max(v1(i), ylo), yhi), st.cp, st.styleMarkers{1}, limited(i), 9);
        local_mark(ax, 2 + off(i), min(max(v2(i), ylo), yhi), st.ob, st.styleMarkers{2}, limited(i), 9);
    end
    local_mean_tick(ax, 1, v1, 0.30, dark);
    local_mean_tick(ax, 2, v2, 0.30, dark);
    set(ax, 'XLim', [0.5 2.5], 'YLim', [ylo yhi], 'XTick', [1 2], 'XTickLabel', ticks{q}, 'FontSize', st.font, 'Box', 'off', 'TickDir', 'out', 'LineWidth', 1);
    if q == 1, ylabel(ax, 'Share of the gap followed (slope)', 'FontSize', st.font); end
    title(ax, titles{q}, 'FontSize', st.fontTitle, 'FontWeight', 'normal');
end
entries = [{{'dot', st.cp, 'changepoint'}, {'square', st.ob, 'oddball'}}, limitKey, meanKey];
pitch_legend_row(fig, [0.075 0.005 0.91 0.12], entries, ...
    [who ' Expected: near 1 after a shift, near 0 after a stray. Bars: 95% interval (rounds treated as independent).'], st.font - 1);
pitch_save_figure(fig, outDir, 'group_pitch_prediction_update', opts);
end


%% ------------------------------------------------------------------------
function local_mark(ax, x, y, col, shape, filled, sz)
% One participant's marker: filled = a limit on keys played, open = no limit.
if ~isfinite(y), return; end
face = 'w'; if filled, face = col; end
plot(ax, x, y, shape, 'MarkerSize', sz, 'MarkerFaceColor', face, 'MarkerEdgeColor', col, 'LineWidth', 1.6);
end

function local_interval(ax, x, lo, hi, col, ylo, yhi)
% 95% interval of one participant, in a lighter shade, cut at the panel edge.
if ~isfinite(lo) || ~isfinite(hi), return; end
light = col + 0.45 * (1 - col);
plot(ax, [x x], [max(lo, ylo), min(hi, yhi)], '-', 'Color', light, 'LineWidth', 1.6);
end

function local_mean_tick(ax, x, vals, halfWidth, col)
% Thick mark at the mean of all participants (only with 2 or more).
vals = vals(isfinite(vals));
if numel(vals) < 2, return; end
plot(ax, [x - halfWidth, x + halfWidth], [1 1] * mean(vals), '-', 'Color', col, 'LineWidth', 3);
end

function mu = local_colmean(M)
% Mean of every column, leaving out NaN (NaN if a column has no number).
mu = nan(1, size(M, 2));
for k = 1:size(M, 2)
    v = M(isfinite(M(:, k)), k);
    if ~isempty(v), mu(k) = mean(v); end
end
end

function m = local_mean(v)
v = v(isfinite(v));
if isempty(v), m = NaN; else, m = mean(v); end
end

function s = local_num(v)
% Mean of the participants' values as text; says so when it cannot be worked out.
v = v(isfinite(v));
if isempty(v), s = 'n/a'; else, s = local_f2(mean(v)); end
end

function s = local_f2(x)
% Two decimals, without a minus sign on a zero.
if abs(x) < 0.005, x = 0; end
s = sprintf('%.2f', x);
end

function s = local_range(v)
% 'lowest-highest' (or one number when they are the same)
v = v(isfinite(v));
if isempty(v), s = '0'; elseif min(v) == max(v), s = sprintf('%d', min(v)); else, s = sprintf('%d-%d', min(v), max(v)); end
end

function kind = local_kind(k)
kind = 'normal'; if k == 2, kind = 'surprise'; end
end

function local_write_table(summary, outDir)
% One row per participant: every single-number field of the summary. Printed short, saved in full.
names = fieldnames(summary);
isNum = false(1, numel(names));
for k = 1:numel(names)
    v = summary(1).(names{k});
    isNum(k) = isnumeric(v) && isscalar(v);
end
numNames = names(isNum);
file = fullfile(outDir, 'group_pitch_summary.csv');
fid = fopen(file, 'w');
if fid < 0, error('pitch_group_behavior: cannot write %s', file); end
fprintf(fid, 'label,source,condition,taskVersion,originalId');
fprintf(fid, ',%s', numNames{:});
fprintf(fid, '\n');
for i = 1:numel(summary)
    fprintf(fid, '%s,%s,%s,%s,%s', summary(i).label, summary(i).source, summary(i).condition, ...
        strrep(summary(i).taskVersion, ',', ';'), strrep(summary(i).originalId, ',', ';'));
    for k = 1:numel(numNames)
        fprintf(fid, ',%.6g', summary(i).(numNames{k}));
    end
    fprintf(fid, '\n');
end
fclose(fid);
save(fullfile(outDir, 'group_pitch_summary.mat'), 'summary', '-v7');
fprintf('  saved %s (and .mat)\n', file);

fprintf('\n  %-8s %-9s %-9s | practice | %-27s | %-27s | %-25s\n', '', '', '', 'error size, final answer', 'pull, ordinary rounds', 'prediction moved');
fprintf('  %-8s %-9s %-9s | %8s | %8s %8s %8s  | %13s %13s | %12s %12s\n', 'person', 'version', 'keys', 'err size', 'CP', 'OB', 'both', 'final answer', 'first key', 'after shift', 'after stray');
for i = 1:numel(summary)
    S = summary(i);
    fprintf('  %-8s %-9s %-9s | %8.2f | %8.2f %8.2f %8.2f  | %13.3f %13.3f | %12.2f %12.2f\n', S.label, S.source, S.condition, S.practiceAbsErr, ...
        S.absErr_CP, S.absErr_OB, S.absErr_ALL, S.biasFinal_ALL_normal, S.biasFirst_ALL_normal, S.learn_CP_surprise, S.learn_OB_surprise);
end

% the check: the first-key pull again with the note's position on the keyboard in the fit
fprintf('\n  First key played, pull toward the prediction: plain slope | slope with the note''s position in the fit\n');
fprintf('  %-8s %-9s | %-19s | %-19s | %-19s\n', 'person', 'keys', 'ordinary rounds', 'shift rounds (CP)', 'stray rounds (OB)');
for i = 1:numel(summary)
    S = summary(i);
    fprintf('  %-8s %-9s | %8.3f | %8.3f | %8.3f | %8.3f | %8.3f | %8.3f\n', S.label, S.condition, ...
        S.biasFirst_ALL_normal, S.biasFirstPos_ALL_normal, S.biasFirst_CP_surprise, S.biasFirstPos_CP_surprise, ...
        S.biasFirst_OB_surprise, S.biasFirstPos_OB_surprise);
end
fprintf('  (nan = too few rounds, or the prediction error and the note''s position move together too closely to tell them apart)\n');
end
