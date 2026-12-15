function pitch_figure_title(fig, str, fontSize)
% PITCH_FIGURE_TITLE  One line of text centered at the top of the figure.
if nargin < 3, fontSize = 17; end
paper = get(fig, 'PaperSize');                     % inches (set by pitch_new_figure)
h = min(0.12, 0.42 / paper(2));
ax = axes('Parent', fig, 'Position', [0, 1 - h, 1, h], 'Visible', 'off');
set(ax, 'XLim', [0 1], 'YLim', [0 1]);
text(0.5, 0.5, str, 'Parent', ax, 'FontSize', fontSize, 'HorizontalAlignment', 'center', ...
    'VerticalAlignment', 'middle', 'Interpreter', 'none');
end
