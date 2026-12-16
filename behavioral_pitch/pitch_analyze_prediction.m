function S = pitch_analyze_prediction(paths, B, opts)
% PITCH_ANALYZE_PREDICTION  Predictions of one participant (pitch-task version of
% analyze_auditory_prediction_accuracy). Main sessions only.
%
%   S = pitch_analyze_prediction(paths)              loads the participant itself
%   S = pitch_analyze_prediction(paths, B)           B from pitch_load_participant
%   S = pitch_analyze_prediction(paths, B, opts)     opts: see pitch_options
%
% Figure (columns: changepoint, oddball, both styles together):
%   top row     predicted note against the note that came next (diagonal = perfect prediction)
%   bottom row  how the prediction was updated: how far the new prediction moved (new prediction
%               minus previous prediction) against how far the note had been from the previous
%               prediction (note minus previous prediction). The slope of the line is the share of
%               the gap that was followed: 0 = prediction not moved, 1 = moved all the way to the
%               note. Ordinary rounds and shift / stray rounds are fitted separately. A learner
%               who has picked up the two styles follows a shift (changepoint: slope near 1) and
%               ignores a stray (oddball: slope near 0).
% Saves <label>_pitch_prediction_accuracy.png in paths.pitch.results. S = pitch_participant_summary.

if nargin < 2 || isempty(B), B = pitch_load_participant(paths); end
if nargin < 3, opts = struct(); end
opts = pitch_options(opts);
st = pitch_style();
S = pitch_participant_summary(B, opts);
if S.nMain == 0
    fprintf('pitch_analyze_prediction: %s has no main-session rounds; no figure.\n', B.label);
    return;
end
P = pitch_pair_trials(B);

fig = pitch_new_figure(1400, 900, opts);
pitch_figure_title(fig, sprintf('%s (%s) | Predictions: guessing the next note', B.label, B.condition));
area = [0.065 0.155 0.985 0.905];
gaps = [0.055 0.135];
lim = max(abs([P.noteVsPrediction; P.predictionMove]));
if isempty(lim) || ~isfinite(lim), lim = 6; end
lim = max(6, 2 * ceil((lim + 0.5) / 2));

for s = 1:3
    m = B.isMain; pm = true(P.n, 1);
    if s < 3
        m = m & strcmp(B.style, st.styles{s});
        pm = strcmp(P.style, st.styles{s});
    end
    col = st.styleColors{s};
    tag = st.styleShort{s};

    %% top: predicted against the note that came next
    ax = axes('Parent', fig, 'Position', pitch_panel_position(2, 3, 1, s, area, gaps));
    hold(ax, 'on');
    plot(ax, [-3 27], [-3 27], '-', 'Color', [0.72 0.72 0.72], 'LineWidth', 1);
    mp = m & B.predAsked & isfinite(B.predictionError);
    if any(mp)
        [ux, uy, n] = pitch_count_points(B.predTargetSemi(mp), B.predSemi(mp));
        scatter(ax, ux, uy, 16 + 20 * (n - 1), col, 'filled');
        text(0.04, 0.97, {sprintf('error size %.2f st', S.(['predAbsErr_' tag])), sprintf('n = %d predictions', sum(mp))}, ...
            'Parent', ax, 'Units', 'normalized', 'VerticalAlignment', 'top', 'FontSize', st.font - 1);
    else
        text(0.5, 0.5, 'no predictions', 'Parent', ax, 'Units', 'normalized', 'HorizontalAlignment', 'center', 'FontSize', st.font);
    end
    set(ax, 'XLim', [-3 27], 'YLim', [-3 27], 'XTick', 0:6:24, 'YTick', 0:6:24, 'FontSize', st.font, 'Box', 'off', 'TickDir', 'out', 'LineWidth', 1);
    xlabel(ax, 'Note that came next (semitones)', 'FontSize', st.font);
    if s == 1, ylabel(ax, 'Predicted note (semitones)', 'FontSize', st.font); end
    title(ax, st.styleNames{s}, 'FontSize', st.fontTitle, 'FontWeight', 'normal', 'Color', col);

    %% bottom: how far the prediction moved
    ax = axes('Parent', fig, 'Position', pitch_panel_position(2, 3, 2, s, area, gaps));
    hold(ax, 'on');
    plot(ax, [-lim lim], [0 0], ':', 'Color', [0.55 0.55 0.55], 'LineWidth', 1);
    plot(ax, [-lim lim], [-lim lim], '--', 'Color', [0.55 0.55 0.55], 'LineWidth', 1);
    sels = {pm & ~P.isSurprise, pm & P.isSurprise};
    cols = {st.normal, st.surpriseColors{s}};
    names = {'ordinary rounds', st.surpriseNames{s}};
    for k = 1:2
        x = P.noteVsPrediction(sels{k}); y = P.predictionMove(sels{k});
        [ux, uy, n] = pitch_count_points(x, y);
        if ~isempty(ux), scatter(ax, ux, uy, 14 + 16 * (n - 1), cols{k}, 'filled'); end
        [b, ci, nFit, a, ok] = pitch_fit_slope(x, y, opts.minTrialsRegress);
        if ok
            xr = [min(x(isfinite(x) & isfinite(y))), max(x(isfinite(x) & isfinite(y)))];
            plot(ax, xr, a + b * xr, '-', 'Color', cols{k}, 'LineWidth', 2.2);
            msg = sprintf('%s: slope %.2f [%.2f, %.2f], n = %d', names{k}, b, ci(1), ci(2), nFit);
        else
            msg = sprintf('%s: too few rounds for a line (n = %d)', names{k}, nFit);
        end
        text(0.03, 1.0 - 0.075 * (k - 1), msg, 'Parent', ax, 'Units', 'normalized', 'VerticalAlignment', 'top', ...
            'FontSize', st.font - 2, 'Color', cols{k});
    end
    set(ax, 'XLim', [-lim lim], 'YLim', [-lim lim * 1.25], 'FontSize', st.font, 'Box', 'off', 'TickDir', 'out', 'LineWidth', 1);
    xlabel(ax, 'Note minus previous prediction (semitones)', 'FontSize', st.font);
    if s == 1, ylabel(ax, 'New prediction minus previous (semitones)', 'FontSize', st.font); end
end

entries = {{'dot', st.normal, 'ordinary rounds'}, {'dot', st.cp, 'shift rounds'}, {'dot', st.ob, 'stray rounds'}, ...
           {'dot', st.surprise, 'shift / stray, both styles'}, ...
           {'dashed', [0.55 0.55 0.55], 'moved all the way to the note'}, {'line', [0.72 0.72 0.72], 'perfect prediction'}};
pitch_legend_row(fig, [0.065 0.005 0.92 0.075], entries, ...
    'Bottom row: slope 0 = prediction not moved, 1 = moved all the way to the last note. Brackets: 95% interval. Bigger dot = more rounds.', st.font - 1);
pitch_save_figure(fig, paths.pitch.results, [B.label '_pitch_prediction_accuracy'], opts);
end
