function S = pitch_analyze_bias_after_surprise(paths, B, opts)
% PITCH_ANALYZE_BIAS_AFTER_SURPRISE  How the pull toward the prediction changes in the rounds after
% a shift (changepoint) or a stray (oddball); pitch-task version of
% analyze_auditory_bias_after_surprise. Main sessions only.
%
%   S = pitch_analyze_bias_after_surprise(paths)              loads the participant itself
%   S = pitch_analyze_bias_after_surprise(paths, B)           B from pitch_load_participant
%   S = pitch_analyze_bias_after_surprise(paths, B, opts)     opts: see pitch_options (opts.lags)
%
% The rounds are sorted by how many rounds ago the last shift / stray happened in the same subblock
% (0 = the shift / stray round itself, 1 = the round after, ...). For each of these groups the
% slope of perceptual error on prediction error is fitted (as in pitch_analyze_perceptual_bias),
% for the final answer and for the first key played. One participant has few rounds per group
% (the number is printed under each point), so single-person intervals are wide; the group figure
% is the one to read.
% Saves <label>_pitch_bias_after_surprise.png in paths.pitch.results. S = pitch_participant_summary
% (fields lags, lagFinal, lagFirst, lagN: rows = changepoint, oddball, both).

if nargin < 2 || isempty(B), B = pitch_load_participant(paths); end
if nargin < 3, opts = struct(); end
opts = pitch_options(opts);
st = pitch_style();
S = pitch_participant_summary(B, opts);
if S.nPairs == 0
    fprintf('pitch_analyze_bias_after_surprise: %s has no rounds with a prediction from the round before; no figure.\n', B.label);
    return;
end
lags = S.lags;

fig = pitch_new_figure(1400, 560, opts);
pitch_figure_title(fig, sprintf('%s (%s) | Pull toward the prediction in the rounds after a shift / stray', B.label, B.condition));
area = [0.065 0.255 0.985 0.835];
vals = [S.lagFinalLo(:); S.lagFinalHi(:); S.lagFirstLo(:); S.lagFirstHi(:); S.lagFinal(:); S.lagFirst(:)];
vals = vals(isfinite(vals));
if isempty(vals), vals = [0; 0.5]; end
ylo = max(-2, min(-0.2, floor(min(vals) * 5) / 5)); yhi = min(2.5, max(0.6, ceil(max(vals) * 5) / 5));
colFirst = [0.55 0.55 0.55];
for s = 1:3
    ax = axes('Parent', fig, 'Position', pitch_panel_position(1, 3, 1, s, area, [0.05 0]));
    hold(ax, 'on');
    col = st.styleColors{s};
    plot(ax, [lags(1) - 0.5, lags(end) + 0.5], [0 0], '-', 'Color', [0.7 0.7 0.7], 'LineWidth', 1);
    % first key (grey, open) then final answer (style color, filled)
    local_series(ax, lags + 0.10, S.lagFirst(s, :), S.lagFirstLo(s, :), S.lagFirstHi(s, :), colFirst, false, ylo, yhi);
    local_series(ax, lags - 0.10, S.lagFinal(s, :), S.lagFinalLo(s, :), S.lagFinalHi(s, :), col, true, ylo, yhi);
    for k = 1:numel(lags)
        text(lags(k), ylo + 0.04 * (yhi - ylo), sprintf('n=%d', S.lagN(s, k)), 'Parent', ax, 'FontSize', st.font - 3, ...
            'Color', [0.4 0.4 0.4], 'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom');
    end
    set(ax, 'XLim', [lags(1) - 0.5, lags(end) + 0.5], 'YLim', [ylo yhi], 'XTick', lags, 'FontSize', st.font, 'Box', 'off', 'TickDir', 'out', 'LineWidth', 1);
    xlabel(ax, sprintf('Rounds since the last %s', strrep(strrep(st.surpriseNames{s}, ' rounds', ''), ' / ', ' or ')), 'FontSize', st.font);
    if s == 1, ylabel(ax, 'Pull toward the prediction (slope)', 'FontSize', st.font); end
    title(ax, st.styleNames{s}, 'FontSize', st.fontTitle, 'FontWeight', 'normal', 'Color', col);
end
entries = {{'dot', st.both, 'final answer (in the color of the style)'}, {'circle', colFirst, 'first key played'}};
pitch_legend_row(fig, [0.065 0.005 0.92 0.13], entries, ...
    '0 = the shift / stray round itself. Slope 0 = no pull, 1 = answer on the prediction. Bars: 95% interval (cut at the panel edge). n = rounds.', st.font - 1);
pitch_save_figure(fig, paths.pitch.results, [B.label '_pitch_bias_after_surprise'], opts);
end


function local_series(ax, x, y, lo, hi, col, filled, ylo, yhi)
good = isfinite(y);
if ~any(good), return; end
plot(ax, x(good), y(good), '-', 'Color', col, 'LineWidth', 1.6);
for k = find(good)
    plot(ax, [x(k) x(k)], [max(lo(k), ylo), min(hi(k), yhi)], '-', 'Color', col, 'LineWidth', 1.6);
end
if filled
    plot(ax, x(good), y(good), 'o', 'MarkerSize', 9, 'MarkerFaceColor', col, 'MarkerEdgeColor', 'w', 'LineWidth', 1);
else
    plot(ax, x(good), y(good), 'o', 'MarkerSize', 8, 'MarkerFaceColor', 'w', 'MarkerEdgeColor', col, 'LineWidth', 1.6);
end
end
