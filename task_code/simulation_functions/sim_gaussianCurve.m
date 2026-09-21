function sim_gaussianCurve(win, layout, mu, sigma, color, curveBase, curveAmp, thickness, revealFrac)
% sim_gaussianCurve  Draw a bell-shaped bulge that rises OUTWARD from the arc,
% following the arc's curvature: its base sits on the arc, its height at each
% angle equals the normal density, and its peak sits over the hive (mu). Spans
% +/-3*sigma. revealFrac (0..1) sweeps the curve in from the left tail.
if nargin < 9 || isempty(revealFrac), revealFrac = 1; end

span    = 3 * sigma;                 % +/-3 sigma covers the spread
angles  = (mu - span):1:(mu + span);
n       = numel(angles);
if n < 2, return; end

X = zeros(1, n);
Y = zeros(1, n);
for k = 1:n
    a    = angles(k);
    dens = exp(-0.5 * ((a - mu) / sigma)^2);      % peak = 1 at mu
    rr   = layout.radius + curveBase + dens * curveAmp;
    [X(k), Y(k)] = sim_angleXY(layout, a, rr);
end

nShow = max(2, round(revealFrac * n));
nShow = min(nShow, n);
for k = 1:(nShow - 1)
    Screen('DrawLine', win, color, X(k), Y(k), X(k+1), Y(k+1), thickness);
end
end
