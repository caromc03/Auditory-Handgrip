function ax = pitch_legend_row(fig, pos, entries, note, fontSize)
% PITCH_LEGEND_ROW  One row of key entries (and an optional line of small text under it), drawn in
% its own invisible axes so that it never changes the size of the data panels.
%
%   pitch_legend_row(fig, [left bottom width height], entries, note, fontSize)
%
% entries: cell array of {kind, color, label}; kind = 'line', 'dashed', 'dash' (short thick bar),
%          'dot', 'circle' (open), 'triangle', 'tick' (thick horizontal mark)
% note:    text shown under the row ('' = none)
if nargin < 4, note = ''; end
if nargin < 5 || isempty(fontSize), fontSize = 13; end
ax = axes('Parent', fig, 'Position', pos, 'Visible', 'off');
hold(ax, 'on');
set(ax, 'XLim', [0 1], 'YLim', [0 1]);
n = numel(entries);
w = zeros(1, n);
for i = 1:n, w(i) = numel(entries{i}{3}) + 7; end
w = w / sum(w);
x0 = 0;
yRow = 0.72;
if isempty(note), yRow = 0.5; end
for i = 1:n
    kind = entries{i}{1}; col = entries{i}{2}; lab = entries{i}{3};
    xa = x0 + 0.010; xb = x0 + 0.040; xm = (xa + xb) / 2;
    switch kind
        case 'line'
            plot(ax, [xa xb], [yRow yRow], '-', 'Color', col, 'LineWidth', 1.6);
        case 'dashed'
            plot(ax, [xa xb], [yRow yRow], '--', 'Color', col, 'LineWidth', 1.6);
        case 'dash'
            plot(ax, [xm - 0.008, xm + 0.008], [yRow yRow], '-', 'Color', col, 'LineWidth', 2.5);
        case 'tick'
            plot(ax, [xa xb], [yRow yRow], '-', 'Color', col, 'LineWidth', 3.5);
        case 'dot'
            plot(ax, xm, yRow, 'o', 'MarkerSize', 7, 'MarkerFaceColor', col, 'MarkerEdgeColor', col);
        case 'circle'
            plot(ax, xm, yRow, 'o', 'MarkerSize', 8, 'MarkerFaceColor', 'none', 'MarkerEdgeColor', col, 'LineWidth', 1.4);
        case 'triangle'
            plot(ax, xm, yRow, 'v', 'MarkerSize', 8, 'MarkerFaceColor', col, 'MarkerEdgeColor', col);
    end
    text(xb + 0.008, yRow, lab, 'Parent', ax, 'FontSize', fontSize, 'VerticalAlignment', 'middle', ...
        'HorizontalAlignment', 'left', 'Interpreter', 'none');
    x0 = x0 + w(i);
end
if ~isempty(note)
    text(0.010, 0.18, note, 'Parent', ax, 'FontSize', fontSize - 1, 'Color', [0.35 0.35 0.35], ...
        'VerticalAlignment', 'middle', 'HorizontalAlignment', 'left', 'Interpreter', 'none');
end
end
