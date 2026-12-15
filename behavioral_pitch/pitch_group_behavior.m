function G = pitch_group_behavior(paths, participants, opts)
% PITCH_GROUP_BEHAVIOR  Group figures and summary table of the pitch-task pilots.
%
%   G = pitch_group_behavior(paths)                       everyone found in data/pitch_pilot
%   G = pitch_group_behavior(paths, {'P001', 'P003'})     only these participants
%   G = pitch_group_behavior(paths, participants, opts)   opts: see pitch_options
%
% Every participant is loaded from their own files (pitch_load_participant) and summarized
% (pitch_participant_summary); nothing is read from the individual figures. People are grouped
% ONLY by the limit on keys played per answer ('no limit', '3 tries', ...), whether they did the
% online or the lab version. Each dot in the figures is one participant, the thick tick is the
% mean of the group; figures name no participant, only n.
%
% Saved in paths.pitch.groupResults:
%   group_pitch_accuracy.png             error size of the final answer, of the first key played
%                                        and of the predictions; % exact answers
%   group_pitch_perceptual_bias.png      pull of the answer toward the prediction (slopes)
%   group_pitch_prediction_update.png    how far predictions moved on ordinary and shift / stray rounds
%   group_pitch_bias_after_surprise.png  pull toward the prediction in the rounds after a shift / stray
%   group_pitch_summary.csv / .mat       one row per participant with every summary number
%                                        (practice errors included; these are in no figure)
% G: labels, summary (struct array, one per participant), condition (cell), conditions (list).

if nargin < 2 || isempty(participants), participants = pitch_list_participants(paths); end
if nargin < 3, opts = struct(); end
opts = pitch_options(opts);
st = pitch_style();
outDir = paths.pitch.groupResults;
if ~exist(outDir, 'dir'), mkdir(outDir); end

%% Load and summarize everyone
summary = []; labels = {};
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
end
nP = numel(labels);
if nP == 0
    error('pitch_group_behavior: no participant with main-session rounds.');
end

%% Groups of people: by the limit on keys played only
maxKeys = [summary.maxKeys];
levels = unique(maxKeys);                               % 0 (no limit) first
nC = numel(levels);
condIdx = zeros(1, nP); condNames = cell(1, nC); condN = zeros(1, nC);
for c = 1:nC
    members = find(maxKeys == levels(c));
    condIdx(members) = c;
    condNames{c} = summary(members(1)).condition;
    condN(c) = numel(members);
end
G = struct('labels', {labels}, 'summary', summary, 'condition', {{summary.condition}}, 'conditions', {condNames}, 'conditionN', condN);

fprintf('\n==== Pitch pilots, group: n = %d participants ====\n', nP);
for c = 1:nC, fprintf('  %s: n = %d\n', condNames{c}, condN(c)); end
local_write_table(summary, outDir);

styleKey = {{'dot', st.cp, 'changepoint (CP)'}, {'dot', st.ob, 'oddball (OB)'}, {'dot', st.both, 'both styles'}, {'tick', [0.2 0.2 0.2], 'mean of the group'}};
who = sprintf('One dot = one participant (n = %d).', nP);

%% Figure 1: accuracy
fig = pitch_new_figure(1300, 900, opts);
pitch_figure_title(fig, sprintf('Pitch pilots (n = %d) | Accuracy of answers and predictions', nP));
area = [0.075 0.15 0.985 0.90]; gaps = [0.085 0.15];
fields = {'absErr', 'firstKeyAbsErr', 'predAbsErr', 'pctExact'};
titles = {'Reproduced note: final answer', 'Reproduced note: first key played', 'Prediction of the next note', 'Exact answers (final answer)'};
ylabs = {'Mean error size (semitones)', 'Mean error size (semitones)', 'Mean error size (semitones)', '% of rounds'};
for k = 1:4
    ax = axes('Parent', fig, 'Position', pitch_panel_position(2, 2, ceil(k / 2), 2 - mod(k, 2), area, gaps));
    local_dot_panel(ax, local_values(summary, fields{k}, '', st), condIdx, condNames, condN, st, ylabs{k}, titles{k}, 0, true);
end
pitch_legend_row(fig, [0.075 0.005 0.9 0.08], styleKey, [who ' Error size = mean distance from the true note.'], st.font - 1);
pitch_save_figure(fig, outDir, 'group_pitch_accuracy', opts);

%% Figure 2: pull toward the prediction
fig = pitch_new_figure(1300, 900, opts);
pitch_figure_title(fig, sprintf('Pitch pilots (n = %d) | Pull of the answer toward the prediction', nP));
fields = {'biasFinal', 'biasFinal', 'biasFirst', 'biasFirst'};
kinds = {'_normal', '_surprise', '_normal', '_surprise'};
titles = {'Final answer: ordinary rounds', 'Final answer: shift / stray rounds', 'First key played: ordinary rounds', 'First key played: shift / stray rounds'};
V = cell(1, 4); lo = 0; hi = 0.3;
for k = 1:4
    V{k} = local_values(summary, fields{k}, kinds{k}, st);
    v = V{k}(isfinite(V{k}));
    if ~isempty(v), lo = min(lo, min(v)); hi = max(hi, max(v)); end
end
for k = 1:4
    ax = axes('Parent', fig, 'Position', pitch_panel_position(2, 2, ceil(k / 2), 2 - mod(k, 2), area, gaps));
    ylab = ''; if mod(k, 2) == 1, ylab = 'Pull toward the prediction (slope)'; end
    local_dot_panel(ax, V{k}, condIdx, condNames, condN, st, ylab, titles{k}, 0, false, [lo hi]);
end
pitch_legend_row(fig, [0.075 0.005 0.9 0.08], styleKey, [who ' Slope 0 = no pull, 1 = answer sits on the prediction.'], st.font - 1);
pitch_save_figure(fig, outDir, 'group_pitch_perceptual_bias', opts);

%% Figure 3: how far predictions moved
fig = pitch_new_figure(1300, 560, opts);
pitch_figure_title(fig, sprintf('Pitch pilots (n = %d) | How far the prediction moved toward the last note', nP));
area1 = [0.075 0.245 0.985 0.835];
kinds = {'_normal', '_surprise'};
titles = {'Ordinary rounds', 'Shift (CP) / stray (OB) rounds'};
V = cell(1, 2); lo = 0; hi = 1.1;
for k = 1:2
    V{k} = local_values(summary, 'learn', kinds{k}, st);
    v = V{k}(isfinite(V{k}));
    if ~isempty(v), lo = min(lo, min(v)); hi = max(hi, max(v)); end
end
for k = 1:2
    ax = axes('Parent', fig, 'Position', pitch_panel_position(1, 2, 1, k, area1, [0.085 0]));
    ylab = ''; if k == 1, ylab = 'Share of the gap followed (slope)'; end
    local_dot_panel(ax, V{k}, condIdx, condNames, condN, st, ylab, titles{k}, [0 1], false, [lo hi]);
end
pitch_legend_row(fig, [0.075 0.005 0.9 0.13], styleKey, ...
    [who ' 0 = not moved, 1 = moved all the way to the note. Expected: near 1 after a shift (CP), near 0 after a stray (OB).'], st.font - 1);
pitch_save_figure(fig, outDir, 'group_pitch_prediction_update', opts);

%% Figure 4: pull toward the prediction in the rounds after a shift / stray
lags = summary(1).lags;
fig = pitch_new_figure(1400, 900, opts);
pitch_figure_title(fig, sprintf('Pitch pilots (n = %d) | Pull toward the prediction in the rounds after a shift / stray', nP));
area = [0.07 0.15 0.985 0.90]; gaps = [0.05 0.13];
names = {'lagFinal', 'lagFirst'};
rowLab = {'Final answer: pull (slope)', 'First key played: pull (slope)'};
allv = [];
for r = 1:2
    for i = 1:nP, allv = [allv; summary(i).(names{r})(:)]; end %#ok<AGROW>
end
allv = allv(isfinite(allv));
if isempty(allv), allv = [0; 0.5]; end
ylo = max(-1.5, min(-0.2, floor(min(allv) * 5) / 5)); yhi = min(2, max(0.6, ceil(max(allv) * 5) / 5));
for r = 1:2
    for s = 1:3
        ax = axes('Parent', fig, 'Position', pitch_panel_position(2, 3, r, s, area, gaps));
        hold(ax, 'on');
        plot(ax, [lags(1) - 0.5, lags(end) + 0.5], [0 0], '-', 'Color', [0.7 0.7 0.7], 'LineWidth', 1);
        for c = 1:nC
            col = st.condColors{min(c, numel(st.condColors))};
            light = col + 0.6 * (1 - col);
            members = find(condIdx == c);
            M = nan(numel(members), numel(lags));
            for j = 1:numel(members)
                M(j, :) = summary(members(j)).(names{r})(s, :);
                good = isfinite(M(j, :));
                plot(ax, lags(good), min(max(M(j, good), ylo), yhi), '-', 'Color', light, 'LineWidth', 1.2);
            end
            mu = nan(1, numel(lags));
            for k = 1:numel(lags)
                v = M(isfinite(M(:, k)), k);
                if ~isempty(v), mu(k) = mean(v); end
            end
            good = isfinite(mu);
            dx = 0.06 * (c - (nC + 1) / 2);
            plot(ax, lags(good) + dx, mu(good), '-o', 'Color', col, 'LineWidth', 2.2, 'MarkerSize', 8, 'MarkerFaceColor', col, 'MarkerEdgeColor', 'w');
        end
        set(ax, 'XLim', [lags(1) - 0.5, lags(end) + 0.5], 'YLim', [ylo yhi], 'XTick', lags, 'FontSize', st.font, 'Box', 'off', 'TickDir', 'out', 'LineWidth', 1);
        if r == 2
            xlabel(ax, sprintf('Rounds since the last %s', strrep(strrep(st.surpriseNames{s}, ' rounds', ''), ' / ', ' or ')), 'FontSize', st.font);
        end
        if s == 1, ylabel(ax, rowLab{r}, 'FontSize', st.font); end
        if r == 1, title(ax, st.styleNames{s}, 'FontSize', st.fontTitle, 'FontWeight', 'normal', 'Color', st.styleColors{s}); end
    end
end
entries = cell(1, nC);
for c = 1:nC
    entries{c} = {'dot', st.condColors{min(c, numel(st.condColors))}, sprintf('%s: mean of n = %d', condNames{c}, condN(c))};
end
entries{end + 1} = {'line', [0.75 0.75 0.75], 'thin lines: single participants (lighter shade of their group)'};
pitch_legend_row(fig, [0.07 0.005 0.92 0.08], entries, ...
    '0 = the shift / stray round itself. Slope 0 = no pull, 1 = answer on the prediction. Lines are cut at the edge of the panel.', st.font - 1);
pitch_save_figure(fig, outDir, 'group_pitch_bias_after_surprise', opts);
end


%% ------------------------------------------------------------------------
function V = local_values(summary, field, kind, st)
% nParticipants x 3 (changepoint, oddball, both) values of e.g. absErr_CP or biasFinal_CP_normal
nP = numel(summary);
V = nan(nP, 3);
for i = 1:nP
    for s = 1:3
        V(i, s) = summary(i).([field '_' st.styleShort{s} kind]);
    end
end
end

function local_dot_panel(ax, V, condIdx, condNames, condN, st, ylab, ttl, refs, fromZero, limits)
% One panel: for each group of people, three columns (CP, OB, both) of one dot per participant.
hold(ax, 'on');
nC = numel(condNames);
v = V(isfinite(V));
if nargin >= 11 && ~isempty(limits)
    lo = limits(1); hi = limits(2);
elseif isempty(v)
    lo = 0; hi = 1;
else
    lo = min(v); hi = max(v);
end
if fromZero, lo = 0; end
span = max(hi - lo, 1e-6);
ylo = lo - 0.08 * span; yhi = hi + 0.22 * span;         % head room for the group names
if fromZero, ylo = 0; end
xmax = 4 * nC;
for k = 1:numel(refs)
    plot(ax, [0.2, xmax - 0.2], [refs(k) refs(k)], '-', 'Color', [0.7 0.7 0.7], 'LineWidth', 1);
end
ticks = []; tickLabels = {};
for c = 1:nC
    members = find(condIdx == c);
    off = 0;
    if numel(members) > 1, off = linspace(-0.24, 0.24, numel(members)); end
    for s = 1:3
        x0 = (c - 1) * 4 + s;
        vals = V(members, s)';
        good = isfinite(vals);
        offs = off; if numel(offs) == 1, offs = zeros(1, numel(members)); end
        plot(ax, x0 + offs(good), vals(good), 'o', 'MarkerSize', 9, 'MarkerFaceColor', st.styleColors{s}, 'MarkerEdgeColor', 'w', 'LineWidth', 1);
        if sum(good) >= 2
            plot(ax, [x0 - 0.36, x0 + 0.36], [1 1] * mean(vals(good)), '-', 'Color', [0.2 0.2 0.2], 'LineWidth', 3);
        end
        ticks(end + 1) = x0; tickLabels{end + 1} = st.styleShort{s}; %#ok<AGROW>
    end
    text((c - 1) * 4 + 2, yhi, sprintf('%s (n = %d)', condNames{c}, condN(c)), 'Parent', ax, 'FontSize', st.font - 1, ...
        'HorizontalAlignment', 'center', 'VerticalAlignment', 'top', 'Interpreter', 'none');
    if c > 1
        plot(ax, [1 1] * ((c - 1) * 4), [ylo yhi], ':', 'Color', [0.75 0.75 0.75], 'LineWidth', 1);
    end
end
tickLabels = strrep(tickLabels, 'ALL', 'Both');
set(ax, 'XLim', [0.2, xmax - 0.2], 'YLim', [ylo yhi], 'XTick', ticks, 'XTickLabel', tickLabels, 'FontSize', st.font, 'Box', 'off', 'TickDir', 'out', 'LineWidth', 1);
if ~isempty(ylab), ylabel(ax, ylab, 'FontSize', st.font); end
title(ax, ttl, 'FontSize', st.fontTitle, 'FontWeight', 'normal');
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
end
