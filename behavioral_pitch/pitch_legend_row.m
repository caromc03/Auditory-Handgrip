function ax = pitch_legend_row(fig, pos, entries, note, fontSize)
% PITCH_LEGEND_ROW  One row of key entries (and an optional line of small text under it), drawn in
% its own invisible axes so that it never changes the size of the data panels.
%
%   pitch_legend_row(fig, [left bottom width height], entries, note, fontSize)
%
% entries: cell array of {kind, color, label}; kind = 'line', 'dashed', 'dash' (short thick bar),
%          'dot', 'circle' (open), 'square', 'opensquare', 'diamond' (open), 'triangle',
%          'tick' (thick horizontal mark)
% note:    text shown under the row ('' = none)
% If the entries would not fit in the width of the row, their text is made smaller until they do
% (never below 9); a note that is too long for one line is split into two.
if nargin < 4, note = ''; end
if nargin < 5 || isempty(fontSize), fontSize = 13; end
ax = axes('Parent', fig, 'Position', pos, 'Visible', 'off');
hold(ax, 'on');
set(ax, 'XLim', [0 1], 'YLim', [0 1]);
n = numel(entries);
paper = get(fig, 'PaperSize');                         % inches; pitch_new_figure uses 100 pixels per inch
availPx = pos(3) * paper(1) * 100;
charPx = @(fs) 0.56 * fs;                              % rough width of one character
nChar = zeros(1, n);
for i = 1:n, nChar(i) = numel(entries{i}{3}); end
markFrac = 0.056;                                      % room for the mark of one entry and the gap after its text
while fontSize > 9 && n * markFrac + sum(nChar) * charPx(fontSize) / availPx > 1
    fontSize = fontSize - 0.5;
end
w = nChar + 7;
w = w / sum(w);
if any(w < markFrac + nChar * charPx(fontSize) / availPx)   % the usual split would make a text run into the next mark
    w = markFrac + nChar * charPx(fontSize) / availPx;
    w = w + (1 - sum(w)) / n;
end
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
        case 'square'
            plot(ax, xm, yRow, 's', 'MarkerSize', 8, 'MarkerFaceColor', col, 'MarkerEdgeColor', col);
        case 'opensquare'
            plot(ax, xm, yRow, 's', 'MarkerSize', 8, 'MarkerFaceColor', 'none', 'MarkerEdgeColor', col, 'LineWidth', 1.4);
        case 'diamond'
            plot(ax, xm, yRow, 'd', 'MarkerSize', 8, 'MarkerFaceColor', 'none', 'MarkerEdgeColor', col, 'LineWidth', 1.4);
        case 'triangle'
            plot(ax, xm, yRow, 'v', 'MarkerSize', 8, 'MarkerFaceColor', col, 'MarkerEdgeColor', col);
    end
    text(xb + 0.008, yRow, lab, 'Parent', ax, 'FontSize', fontSize, 'VerticalAlignment', 'middle', ...
        'HorizontalAlignment', 'left', 'Interpreter', 'none');
    x0 = x0 + w(i);
end
if ~isempty(note)
    if numel(note) * charPx(fontSize - 1) > 0.985 * availPx      % too long for one line: split at the space nearest the middle
        sp = find(note == ' ');
        if ~isempty(sp)
            [~, k] = min(abs(sp - numel(note) / 2));
            note = {note(1:sp(k) - 1), note(sp(k) + 1:end)};
        end
    end
    text(0.010, 0.20, note, 'Parent', ax, 'FontSize', fontSize - 1, 'Color', [0.35 0.35 0.35], ...
        'VerticalAlignment', 'middle', 'HorizontalAlignment', 'left', 'Interpreter', 'none');
end
end
