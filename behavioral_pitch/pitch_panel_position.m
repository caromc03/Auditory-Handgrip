function pos = pitch_panel_position(nRows, nCols, r, c, area, gaps)
% PITCH_PANEL_POSITION  Position [left bottom width height] of panel (row r, column c) in a grid of
% panels that fills area = [left bottom right top] (fractions of the figure), with gaps =
% [horizontal vertical] between panels. Row 1 is the top row.
if nargin < 6, gaps = [0.06 0.12]; end
w = (area(3) - area(1) - gaps(1) * (nCols - 1)) / nCols;
h = (area(4) - area(2) - gaps(2) * (nRows - 1)) / nRows;
left = area(1) + (c - 1) * (w + gaps(1));
bottom = area(4) - r * h - (r - 1) * gaps(2);
pos = [left bottom w h];
end
