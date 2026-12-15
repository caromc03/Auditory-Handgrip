function [ux, uy, n] = pitch_count_points(x, y)
% PITCH_COUNT_POINTS  Unique (x, y) pairs and how many rounds fall on each. The answers of the
% pitch task sit on a grid of half semitones, so many rounds land on exactly the same spot; the
% figures draw one dot per spot with its area growing with the number of rounds.
x = double(x(:)); y = double(y(:));
good = isfinite(x) & isfinite(y);
x = x(good); y = y(good);
if isempty(x)
    ux = zeros(0, 1); uy = zeros(0, 1); n = zeros(0, 1);
    return;
end
[u, ~, j] = unique(round([x y] * 1000) / 1000, 'rows');
ux = u(:, 1); uy = u(:, 2);
n = accumarray(j(:), 1);
end
