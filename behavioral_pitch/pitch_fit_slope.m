function [slope, ci, n, intercept, ok] = pitch_fit_slope(x, y, minN)
% PITCH_FIT_SLOPE  Straight-line fit y = intercept + slope * x with a 95% confidence interval.
%
%   [slope, ci, n, intercept, ok] = pitch_fit_slope(x, y, minN)
%
% Rows with a NaN in x or y are left out. ok = false (slope and ci = NaN) when fewer than minN rows
% remain (default 5) or x has no spread. ci = [lower upper] for the slope; rounds are treated as
% independent. Same numbers as regress(y, [ones x]) without needing the Statistics Toolbox.

if nargin < 3 || isempty(minN), minN = 5; end
x = double(x(:)); y = double(y(:));
good = isfinite(x) & isfinite(y);
x = x(good); y = y(good);
n = numel(x);
slope = NaN; ci = [NaN NaN]; intercept = NaN; ok = false;
if n < max(minN, 3) || std(x) < 1e-9
    return;
end
mx = mean(x); my = mean(y);
sxx = sum((x - mx) .^ 2);
slope = sum((x - mx) .* (y - my)) / sxx;
intercept = my - slope * mx;
res = y - (intercept + slope * x);
df = n - 2;
se = sqrt(sum(res .^ 2) / df / sxx);
% two-sided 95% point of Student's t:  P(|T| > t) = betainc(df / (df + t^2), df / 2, 1 / 2) = 0.05
xb = betaincinv(0.05, df / 2, 0.5);
tcrit = sqrt(df * (1 - xb) / xb);
ci = [slope - tcrit * se, slope + tcrit * se];
ok = true;
end
