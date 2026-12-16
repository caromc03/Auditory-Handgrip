function S = pitch_analyze_perceptual_bias(paths, B, opts)
% PITCH_ANALYZE_PERCEPTUAL_BIAS  Is the reproduced note pulled toward what the participant had
% predicted? (pitch-task version of analyze_auditory_perceptual_bias). Main sessions only.
%
%   S = pitch_analyze_perceptual_bias(paths)              loads the participant itself
%   S = pitch_analyze_perceptual_bias(paths, B)           B from pitch_load_participant
%   S = pitch_analyze_perceptual_bias(paths, B, opts)     opts: see pitch_options
%
% For every round that has a prediction from the round before (pitch_pair_trials):
%   x = prediction error = prediction minus the note that was played
%   y = perceptual error = reproduced note minus the note that was played
% Both are "minus the true note", so a line that tilts UPWARD means the answer is pulled toward the
% prediction: slope 0 = no pull, slope 1 = the answer sits on the prediction, negative = pushed
% away. Ordinary rounds and shift / stray ("surprise") rounds are fitted separately, for
% changepoint, oddball and both styles together, and for two answers: the FINAL answer and the
% FIRST KEY that was played while searching for the note.
%
% CAUTION when reading a slope: both errors are measured from the same note. A person whose answers
% are far off for another reason (guessing, or answering near the middle of the keyboard whatever
% the note) therefore also gets a positive slope, with no real pull: a test file made by clicking
% random keys gives about 0.3 on ordinary rounds. For accurate answers this plays no role (in the
% first two pilots the ordinary-round slopes stay the same when the position of the note on the
% keyboard is taken into account). Check the accuracy figure before reading this one. The slopes
% figure also shows, as an open diamond, the slope with the note's position on the keyboard in the
% fit (pitch_fit_slope_adjusted): where the diamond sits close to the dot, the pull is not explained
% by answers that are off for another reason.
%
% Figure 1  <label>_pitch_perceptual_bias.png          the rounds and the fitted lines
% Figure 2  <label>_pitch_perceptual_bias_slopes.png   the slopes with their 95% intervals
% S = pitch_participant_summary (fields biasFinal_* and biasFirst_*).

if nargin < 2 || isempty(B), B = pitch_load_participant(paths); end
if nargin < 3, opts = struct(); end
opts = pitch_options(opts);
st = pitch_style();
S = pitch_participant_summary(B, opts);
P = pitch_pair_trials(B);
if P.n == 0
    fprintf('pitch_analyze_perceptual_bias: %s has no rounds with a prediction from the round before; no figure.\n', B.label);
    return;
end

%% Figure 1: rounds and fitted lines
fig = pitch_new_figure(1400, 900, opts);
pitch_figure_title(fig, sprintf('%s (%s) | Perceptual bias: is the answer pulled toward the prediction?', B.label, B.condition));
area = [0.065 0.155 0.985 0.905];
gaps = [0.055 0.135];
xlimAll = max(4, 2 * ceil((max(abs(P.predictionError)) + 0.5) / 2));
ys = {P.perceptualError, P.firstKeyError};
rowNames = {'Final answer minus note (st)', 'First key minus note (st)'};
for r = 1:2
    yAbs = abs(ys{r}(isfinite(ys{r})));
    ylimRow = 2;
    if ~isempty(yAbs), ylimRow = max(2, ceil(max(yAbs) + 0.5)); end
    for s = 1:3
        pm = true(P.n, 1);
        if s < 3, pm = strcmp(P.style, st.styles{s}); end
        ax = axes('Parent', fig, 'Position', pitch_panel_position(2, 3, r, s, area, gaps));
        hold(ax, 'on');
        plot(ax, [-xlimAll xlimAll], [0 0], ':', 'Color', [0.55 0.55 0.55], 'LineWidth', 1);
        plot(ax, [0 0], [-ylimRow ylimRow], ':', 'Color', [0.55 0.55 0.55], 'LineWidth', 1);
        sels = {pm & ~P.isSurprise, pm & P.isSurprise};
        cols = {st.normal, st.surpriseColors{s}};
        names = {'ordinary rounds', st.surpriseNames{s}};
        for k = 1:2
            x = P.predictionError(sels{k}); y = ys{r}(sels{k});
            [ux, uy, n] = pitch_count_points(x, y);
            if ~isempty(ux), scatter(ax, ux, uy, 14 + 16 * (n - 1), cols{k}, 'filled'); end
            [b, ci, nFit, a, ok] = pitch_fit_slope(x, y, opts.minTrialsRegress);
            if ok
                good = isfinite(x) & isfinite(y);
                xr = [min(x(good)), max(x(good))];
                plot(ax, xr, a + b * xr, '-', 'Color', cols{k}, 'LineWidth', 2.2);
                msg = sprintf('%s: slope %.2f [%.2f, %.2f], n = %d', names{k}, b, ci(1), ci(2), nFit);
            else
                msg = sprintf('%s: too few rounds for a line (n = %d)', names{k}, nFit);
            end
            text(0.03, 1.0 - 0.075 * (k - 1), msg, 'Parent', ax, 'Units', 'normalized', 'VerticalAlignment', 'top', ...
                'FontSize', st.font - 2, 'Color', cols{k});
        end
        set(ax, 'XLim', [-xlimAll xlimAll], 'YLim', [-ylimRow, ylimRow * 1.35], 'FontSize', st.font, 'Box', 'off', 'TickDir', 'out', 'LineWidth', 1);
        if r == 2, xlabel(ax, 'Prediction minus note (semitones)', 'FontSize', st.font); end
        if s == 1, ylabel(ax, rowNames{r}, 'FontSize', st.font); end
        if r == 1, title(ax, st.styleNames{s}, 'FontSize', st.fontTitle, 'FontWeight', 'normal', 'Color', st.styleColors{s}); end
    end
end
entries = {{'dot', st.normal, 'ordinary rounds'}, {'dot', st.cp, 'shift rounds'}, {'dot', st.ob, 'stray rounds'}, ...
           {'dot', st.surprise, 'shift / stray rounds, both styles'}, {'line', st.both, 'fitted line'}};
pitch_legend_row(fig, [0.065 0.005 0.92 0.075], entries, ...
    'Line tilting upward = answer pulled toward the prediction (slope 0 = no pull, 1 = answer on the prediction). Brackets: 95% interval. Bigger dot = more rounds.', st.font - 1);
pitch_save_figure(fig, paths.pitch.results, [B.label '_pitch_perceptual_bias'], opts);

%% Figure 2: the slopes
fig = pitch_new_figure(1150, 560, opts);
pitch_figure_title(fig, sprintf('%s (%s) | Pull of the answer toward the prediction', B.label, B.condition));
area = [0.085 0.225 0.985 0.835];
which = {'biasFinal', 'biasFirst'};
whichPos = {'biasFinalPos', 'biasFirstPos'};
panelNames = {'Final answer', 'First key played'};
vals = [];
for r = 1:2
    for s = 1:3
        for k = 1:2
            kind = 'normal'; if k == 2, kind = 'surprise'; end
            f = sprintf('%s_%s_%s', which{r}, st.styleShort{s}, kind);
            vals = [vals, S.([f '_lo']), S.([f '_hi']), S.(f)]; %#ok<AGROW>
        end
    end
end
vals = vals(isfinite(vals));
if isempty(vals), vals = [0 0.5]; end
ylo = min(-0.1, floor(min(vals) * 10 - 0.5) / 10); yhi = max(0.3, ceil(max(vals) * 10 + 0.5) / 10);
for r = 1:2
    ax = axes('Parent', fig, 'Position', pitch_panel_position(1, 2, 1, r, area, [0.075 0]));
    hold(ax, 'on');
    plot(ax, [0.4 3.6], [0 0], '-', 'Color', [0.6 0.6 0.6], 'LineWidth', 1);
    for s = 1:3
        for k = 1:2
            kind = 'normal'; col = st.normal; dx = -0.17;
            if k == 2, kind = 'surprise'; col = st.surpriseColors{s}; dx = 0.13; end
            f = sprintf('%s_%s_%s', which{r}, st.styleShort{s}, kind);
            if isfinite(S.(f))
                plot(ax, [s s] + dx, [S.([f '_lo']), S.([f '_hi'])], '-', 'Color', col, 'LineWidth', 2);
                plot(ax, s + dx, S.(f), 'o', 'MarkerSize', 9, 'MarkerFaceColor', col, 'MarkerEdgeColor', 'w', 'LineWidth', 1);
            end
            g = sprintf('%s_%s_%s', whichPos{r}, st.styleShort{s}, kind);     % with the note's position in the fit
            if isfinite(S.(g))
                plot(ax, s + dx + 0.10, min(max(S.(g), ylo), yhi), 'd', 'MarkerSize', 8, 'MarkerFaceColor', 'w', 'MarkerEdgeColor', col, 'LineWidth', 1.4);
            end
        end
    end
    set(ax, 'XLim', [0.4 3.6], 'YLim', [ylo yhi], 'XTick', 1:3, 'XTickLabel', st.styleNames, 'FontSize', st.font, 'Box', 'off', 'TickDir', 'out', 'LineWidth', 1);
    if r == 1, ylabel(ax, 'Pull toward the prediction (slope)', 'FontSize', st.font); end
    title(ax, panelNames{r}, 'FontSize', st.fontTitle, 'FontWeight', 'normal');
end
entries = {{'dot', st.normal, 'ordinary rounds'}, {'dot', st.cp, 'shift rounds'}, {'dot', st.ob, 'stray rounds'}, ...
           {'dot', st.surprise, 'shift / stray, both styles'}, {'diamond', st.both, 'with the note''s position in the fit'}};
pitch_legend_row(fig, [0.085 0.005 0.9 0.13], entries, ...
    'Slope 0 = no pull, 1 = answer sits on the prediction. Bars: 95% interval (rounds treated as independent). n = 1 participant.', st.font - 1);
pitch_save_figure(fig, paths.pitch.results, [B.label '_pitch_perceptual_bias_slopes'], opts);
end
