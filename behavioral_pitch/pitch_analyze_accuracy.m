function S = pitch_analyze_accuracy(paths, B, opts)
% PITCH_ANALYZE_ACCURACY  Perceptual accuracy of one participant: how well the note that was played
% is reproduced (pitch-task version of analyze_auditory_accuracy). Main sessions only.
%
%   S = pitch_analyze_accuracy(paths)              loads the participant itself
%   S = pitch_analyze_accuracy(paths, B)           B from pitch_load_participant
%   S = pitch_analyze_accuracy(paths, B, opts)     opts: see pitch_options
%
% Figure (columns: changepoint, oddball, both styles together):
%   top row     note reproduced against note played; dots on the diagonal are exact answers, and a
%               bigger dot means more rounds on that spot
%   bottom row  how the errors are spread (reproduced minus played, in half-semitone steps): bars
%               = final answer, stepped line = the first key that was played
% Saves <label>_pitch_perceptual_accuracy.png in paths.pitch.results. S = pitch_participant_summary.

if nargin < 2 || isempty(B), B = pitch_load_participant(paths); end
if nargin < 3, opts = struct(); end
opts = pitch_options(opts);
st = pitch_style();
S = pitch_participant_summary(B, opts);
if S.nMain == 0
    fprintf('pitch_analyze_accuracy: %s has no main-session rounds; no figure.\n', B.label);
    return;
end

fig = pitch_new_figure(1400, 900, opts);
pitch_figure_title(fig, sprintf('%s (%s) | Perceptual accuracy: reproducing the note that was played', B.label, B.condition));
area = [0.065 0.155 0.985 0.905];
gaps = [0.055 0.135];
edge = 6;                                         % histogram shows errors from -6 to +6 semitones
centers = -edge:0.5:edge;
histAx = cell(1, 3); histMax = 0;

for s = 1:3
    m = B.isMain;
    if s < 3, m = m & strcmp(B.style, st.styles{s}); end
    col = st.styleColors{s};
    tag = st.styleShort{s};

    %% top: reproduced against played
    ax = axes('Parent', fig, 'Position', pitch_panel_position(2, 3, 1, s, area, gaps));
    hold(ax, 'on');
    plot(ax, [-3 27], [-3 27], '-', 'Color', [0.72 0.72 0.72], 'LineWidth', 1);
    if any(m)
        [ux, uy, n] = pitch_count_points(B.soundSemi(m), B.reportSemi(m));
        scatter(ax, ux, uy, 16 + 20 * (n - 1), col, 'filled');
        text(0.04, 0.97, {sprintf('error size %.2f st', S.(['absErr_' tag])), ...
            sprintf('exact %.0f%% | within 2 st %.0f%%', S.(['pctExact_' tag]), S.(['pctWithin2_' tag])), ...
            sprintf('n = %d rounds', sum(m))}, 'Parent', ax, 'Units', 'normalized', 'VerticalAlignment', 'top', 'FontSize', st.font - 1);
    else
        text(0.5, 0.5, 'no rounds', 'Parent', ax, 'Units', 'normalized', 'HorizontalAlignment', 'center', 'FontSize', st.font);
    end
    set(ax, 'XLim', [-3 27], 'YLim', [-3 27], 'XTick', 0:6:24, 'YTick', 0:6:24, 'FontSize', st.font, 'Box', 'off', 'TickDir', 'out', 'LineWidth', 1);
    xlabel(ax, 'Note played (semitones)', 'FontSize', st.font);
    if s == 1, ylabel(ax, 'Note reproduced (semitones)', 'FontSize', st.font); end
    title(ax, st.styleNames{s}, 'FontSize', st.fontTitle, 'FontWeight', 'normal', 'Color', col);

    %% bottom: spread of the errors
    ax = axes('Parent', fig, 'Position', pitch_panel_position(2, 3, 2, s, area, gaps));
    hold(ax, 'on');
    histAx{s} = ax;
    if any(m)
        e = B.perceptualError(m); f = B.firstKeyError(m);
        pctFinal = local_percent(e, centers); pctFirst = local_percent(f, centers);
        histMax = max([histMax, pctFinal, pctFirst]);
        bar(ax, centers, pctFinal, 1, 'FaceColor', col, 'EdgeColor', 'w');
        xs = [centers - 0.25; centers + 0.25]; ys = [pctFirst; pctFirst];
        plot(ax, xs(:), ys(:), '-', 'Color', st.firstKey, 'LineWidth', 1.8);
        notes = {sprintf('mean error %+.2f st', S.(['meanErr_' tag])), sprintf('spread (SD) %.2f st', S.(['sdErr_' tag])), ...
                 sprintf('first key: error size %.2f st', S.(['firstKeyAbsErr_' tag]))};
        nOut = sum(abs(e) > edge + 0.25); nOutFirst = sum(abs(f) > edge + 0.25);
        if nOut > 0 || nOutFirst > 0
            notes{end + 1} = sprintf('beyond %d st (not shown): %d final, %d first key', edge, nOut, nOutFirst); %#ok<AGROW>
        end
        text(0.03, 0.97, notes, 'Parent', ax, 'Units', 'normalized', 'VerticalAlignment', 'top', 'FontSize', st.font - 2);
    end
    set(ax, 'XLim', [-edge - 0.5, edge + 0.5], 'XTick', -edge:2:edge, 'FontSize', st.font, 'Box', 'off', 'TickDir', 'out', 'LineWidth', 1);
    xlabel(ax, 'Error: reproduced minus played (semitones)', 'FontSize', st.font);
    if s == 1, ylabel(ax, '% of rounds', 'FontSize', st.font); end
end
top = max(10, 10 * ceil(histMax * 1.75 / 10));
for s = 1:3
    set(histAx{s}, 'YLim', [0 top]);
    plot(histAx{s}, [0 0], [0 top], ':', 'Color', [0.5 0.5 0.5], 'LineWidth', 1);
end

entries = {{'dot', st.both, 'one spot on the keyboard grid (bigger = more rounds)'}, {'line', [0.72 0.72 0.72], 'exact answer'}, ...
           {'tick', st.both, 'final answer (bars, in the color of the style)'}, {'line', st.firstKey, 'first key played'}};
pitch_legend_row(fig, [0.065 0.005 0.92 0.075], entries, ...
    'Errors are the answer minus the true note, in semitones (st): positive = reproduced too high. Main sessions only.', st.font - 1);
pitch_save_figure(fig, paths.pitch.results, [B.label '_pitch_perceptual_accuracy'], opts);
end


function pct = local_percent(e, centers)
% Percent of rounds whose error falls on each half-semitone step.
e = e(isfinite(e));
pct = zeros(1, numel(centers));
for i = 1:numel(centers)
    pct(i) = sum(abs(e - centers(i)) < 0.25);
end
pct = 100 * pct / max(numel(e), 1);
end
