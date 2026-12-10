function sim_gaussianCurve(win, layout, prefs, mu, sigma, color, thickness, revealFrac)
% sim_gaussianCurve  Bell curve over the dot row: its base sits on layout.curveBaseY, its height at
% each semitone equals the normal density x layout.curveHeight, its peak over the passage centre
% (mu). Spans +/-3*sigma, clipped to the keyboard. revealFrac (0..1) sweeps it in from the left.
if nargin < 8 || isempty(revealFrac), revealFrac = 1; end

span = 3 * sigma;
lo = max(mu - span, prefs.pitch.keysSemi(1));
hi = min(mu + span, prefs.pitch.keysSemi(end));
semis = linspace(lo, hi, 120);
n = numel(semis);
X = sim_semiX(layout, prefs, semis);
dens = exp(-0.5 * ((semis - mu) / sigma) .^ 2);      % peak = 1 at mu
Y = layout.curveBaseY - dens * layout.curveHeight;

nShow = min(n, max(2, round(revealFrac * n)));
xy = zeros(2, 2 * (nShow - 1));
for k = 1:(nShow - 1)
    xy(:, 2 * k - 1) = [X(k); Y(k)];
    xy(:, 2 * k)     = [X(k + 1); Y(k + 1)];
end
Screen('DrawLines', win, xy, thickness, color, [], 1);
end
