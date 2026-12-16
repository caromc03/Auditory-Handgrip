function [slope, ci, n, ok] = pitch_fit_slope_adjusted(x, z, y, minN)
% PITCH_FIT_SLOPE_ADJUSTED  Slope of y on x with a second variable z in the fit:
%       y = intercept + slope * x + c * z
% with a 95% confidence interval for the slope.
%
%   [slope, ci, n, ok] = pitch_fit_slope_adjusted(x, z, y, minN)
%
% Used for the "pull toward the prediction" with the NOTE'S POSITION ON THE KEYBOARD in the fit
% (x = prediction error, z = the note that was played, y = perceptual error). Perceptual error and
% prediction error are both measured from the same note, so answers that are off for another reason
% (guessing, answering toward the middle of the keyboard, falling short of a far note) give a
% positive plain slope with no real pull. Part of that goes with where the note is on the keyboard;
% with the note in the fit, that part is taken out of the slope. If the two slopes agree, the plain
% one can be trusted; if the adjusted one is much smaller, or its interval is very wide, it cannot.
%
% Rows with a NaN are left out. ok = false (slope and ci = NaN) with fewer than max(minN, 6) rows,
% when x has no spread, or when x and z move together so closely (|r| > 0.995) that the two cannot
% be told apart. When z has no spread the plain fit (pitch_fit_slope) is returned. Rounds are
% treated as independent. Same numbers as regress(y, [ones x z]) without the Statistics Toolbox.

if nargin < 4 || isempty(minN), minN = 5; end
x = double(x(:)); z = double(z(:)); y = double(y(:));
good = isfinite(x) & isfinite(z) & isfinite(y);
x = x(good); z = z(good); y = y(good);
n = numel(x);
slope = NaN; ci = [NaN NaN]; ok = false;
if n < max(minN, 6) || std(x) < 1e-9
    return;
end
if std(z) < 1e-9
    [slope, ci, n, ~, ok] = pitch_fit_slope(x, y, minN);
    return;
end
xc = x - mean(x); zc = z - mean(z); yc = y - mean(y);
sxx = sum(xc .^ 2); szz = sum(zc .^ 2); sxz = sum(xc .* zc);
r = sxz / sqrt(sxx * szz);
if abs(r) > 0.995
    return;
end
det2 = sxx * szz - sxz ^ 2;
sxy = sum(xc .* yc); szy = sum(zc .* yc);
slope = (szz * sxy - sxz * szy) / det2;
cz    = (sxx * szy - sxz * sxy) / det2;
res = yc - slope * xc - cz * zc;
df = n - 3;
se = sqrt(sum(res .^ 2) / df * szz / det2);
% two-sided 95% point of Student's t (as in pitch_fit_slope)
xb = betaincinv(0.05, df / 2, 0.5);
tcrit = sqrt(df * (1 - xb) / xb);
ci = [slope - tcrit * se, slope + tcrit * se];
ok = true;
end
