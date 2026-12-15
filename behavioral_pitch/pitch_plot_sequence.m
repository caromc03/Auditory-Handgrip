function pitch_plot_sequence(paths, B, opts)
% PITCH_PLOT_SEQUENCE  The whole run of one participant, round by round (replaces plot_task_sequence
% for the pitch task): one panel per main session with the notes that were played, the hidden
% center of the passage, the note the participant reproduced, and the prediction they had made the
% round before.
%
%   pitch_plot_sequence(paths)                 loads the participant itself
%   pitch_plot_sequence(paths, B)              B from pitch_load_participant
%   pitch_plot_sequence(paths, B, opts)        opts: see pitch_options
%
% Nothing is averaged or left out. Saves <label>_pitch_sequence.png in paths.pitch.results.

if nargin < 2 || isempty(B), B = pitch_load_participant(paths); end
if nargin < 3, opts = struct(); end
opts = pitch_options(opts);
st = pitch_style();

sessions = unique(B.sessionNum(B.isMain))';
if isempty(sessions)
    fprintf('pitch_plot_sequence: %s has no main-session rounds; no figure.\n', B.label);
    return;
end
nS = numel(sessions);
fig = pitch_new_figure(1400, 150 + 360 * nS, opts);
legendH = 0.09 * 2 / (nS + 0.42);                      % room for the key row at the bottom
top = 0.955; gap = 0.14;
panelH = (top - legendH - 0.085 - gap * (nS - 1)) / nS;

for k = 1:nS
    sn = sessions(k);
    bottom = top - k * panelH - (k - 1) * gap;
    ax = axes('Parent', fig, 'Position', [0.075 bottom 0.905 panelH]);
    hold(ax, 'on');
    m = find(B.isMain & B.sessionNum == sn);
    blocks = unique(B.subblock(m));
    offset = 0;
    stylesHere = {};
    for b = 1:numel(blocks)
        idx = m(B.subblock(m) == blocks(b));
        x = B.trialIndex(idx) + offset;
        sty = B.style{idx(1)};
        stylesHere{end + 1} = sty; %#ok<AGROW>

        % hidden center of the passage: steps for changepoint, a wandering line for oddball
        c = B.latentMeanSemi(idx);
        if strcmp(sty, 'CHANGEPOINT')
            xs = [x' - 0.5; x' + 0.5]; ys = [c'; c'];
            plot(ax, xs(:), ys(:), '-', 'Color', st.center, 'LineWidth', 1.3);
        else
            plot(ax, x, c, '-', 'Color', st.center, 'LineWidth', 1.3);
        end

        % the prediction made on the round before, drawn at the round it was about
        pred = nan(numel(idx), 1);
        for j = 2:numel(idx)
            if B.trialIndex(idx(j)) == B.trialIndex(idx(j - 1)) + 1 && B.predAsked(idx(j - 1))
                pred(j) = B.predSemi(idx(j - 1));
            end
        end
        has = isfinite(pred);
        if any(has)
            xs = [x(has)' - 0.38; x(has)' + 0.38; nan(1, sum(has))];
            ys = [pred(has)'; pred(has)'; nan(1, sum(has))];
            plot(ax, xs(:), ys(:), '-', 'Color', st.pred, 'LineWidth', 2);
        end

        plot(ax, x, B.soundSemi(idx), 'o', 'MarkerSize', 4, 'MarkerFaceColor', st.note, 'MarkerEdgeColor', st.note);
        plot(ax, x, B.reportSemi(idx), 'o', 'MarkerSize', 7.5, 'MarkerFaceColor', 'none', 'MarkerEdgeColor', st.report, 'LineWidth', 1.2);
        ev = logical(B.isEvent(idx));
        if any(ev)
            plot(ax, x(ev), 29.3 * ones(sum(ev), 1), 'v', 'MarkerSize', 6, 'MarkerFaceColor', st.surprise, 'MarkerEdgeColor', st.surprise);
        end

        if b > 1
            plot(ax, [offset offset] + 0.5, [-6 31], '-', 'Color', [0.8 0.8 0.8], 'LineWidth', 1);
        end
        text(offset + 1, -4.9, sprintf('subblock %d', b), 'Parent', ax, 'FontSize', st.font - 2, 'Color', [0.4 0.4 0.4], ...
            'VerticalAlignment', 'middle', 'HorizontalAlignment', 'left');
        offset = offset + max(B.trialIndex(idx));
    end
    set(ax, 'XLim', [-0.5, offset + 1.5], 'YLim', [-6 31], 'YTick', 0:6:24, 'XTick', unique([1, 10:10:offset]), ...
        'FontSize', st.font, 'Box', 'off', 'TickDir', 'out', 'LineWidth', 1);
    ylabel(ax, 'Note (semitones above 220 Hz)', 'FontSize', st.font);
    stylesHere = unique(stylesHere);
    desc = cell(1, numel(stylesHere));
    for i = 1:numel(stylesHere), desc{i} = local_describe(stylesHere{i}); end
    title(ax, sprintf('%s (%s) | Session %d: %s', B.label, B.condition, sn, strjoin(desc, ' + ')), 'FontSize', st.fontTitle, ...
        'FontWeight', 'normal', 'Interpreter', 'none');
    if k == nS
        xlabel(ax, 'Round within the session (n = 1 participant)', 'FontSize', st.font);
    end
end

entries = {{'line', st.center, 'hidden center of the passage'}, {'dash', st.pred, 'predicted the round before'}, ...
           {'dot', st.note, 'note played'}, {'circle', st.report, 'note reproduced'}, {'triangle', st.surprise, 'shift / stray round'}};
pitch_legend_row(fig, [0.075 0.005 0.905 legendH], entries, '', st.font - 1);
pitch_save_figure(fig, paths.pitch.results, [B.label '_pitch_sequence'], opts);
end


function d = local_describe(sty)
switch sty
    case 'CHANGEPOINT'
        d = 'changepoint (notes stay around a center that sometimes shifts)';
    case 'ODDBALL'
        d = 'oddball (notes wander step by step, with stray notes)';
    otherwise
        d = lower(sty);
end
end
