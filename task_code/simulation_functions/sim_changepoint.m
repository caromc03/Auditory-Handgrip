function sim_changepoint(window, prefs, layout, tex, sim, abortKey, devices)
% sim_changepoint  Environment 1 animation.
%   (1) hive appears at mu1
%   (2) bees appear around mu1, one at a time (cross-fade by default)
%   (3) bees clear; the bell-shaped spread is revealed over the hive
%   (4) the WHOLE hive relocates (labelled arrow old->new) to mu2
%   (5) new bees appear around mu2, one at a time
% No SPACE pacing inside; pacing is set by sim.holdSec / sim.phasePauseSec.

mu1 = sim.cpMu1;
mu2 = sim.cpMu2;
bees1 = mu1 + local_beeOffsets(sim.cpBeeOff1, sim.nBeesCP, sim.sigma);
bees2 = mu2 + local_beeOffsets(sim.cpBeeOff2, sim.nBeesCP, sim.sigma);
if nargin < 7, devices = []; end

% ---- (1) hive at mu1 ----------------------------------------------------
p = local_emptyP(); p.narr = sim.txt.cpN1; p.hiveAngle = mu1;
sim_renderScene(window, prefs, layout, sim, tex, p);
mergedTask_waitOrAbort(sim.phasePauseSec, abortKey);

% ---- (2) bees one at a time around mu1 ---------------------------------
sim_revealBees(window, prefs, layout, sim, tex, sim.txt.cpN2, mu1, bees1, [], abortKey, devices);
mergedTask_waitOrAbort(sim.phasePauseSec, abortKey);

% ---- (3) clear bees; sweep the bell curve over the hive ----------------
for f = 1:sim.curveFrames
    local_checkAbort(abortKey);
    p = local_emptyP(); p.narr = sim.txt.cpN3; p.hiveAngle = mu1;
    p.curveMu = mu1; p.curveFrac = f / sim.curveFrames;
    sim_renderScene(window, prefs, layout, sim, tex, p);
end
p = local_emptyP(); p.narr = sim.txt.cpN3; p.hiveAngle = mu1; p.curveMu = mu1; p.curveFrac = 1;
sim_renderScene(window, prefs, layout, sim, tex, p);
mergedTask_waitOrAbort(sim.phasePauseSec * 1.4, abortKey);

% ---- (4) hive relocates mu1 -> mu2 (arrow grows, then hive jumps) ------
lbl = sprintf('hive moves %+d%c', round(mu2 - mu1), char(176));
for f = 1:sim.arrowFrames
    local_checkAbort(abortKey);
    p = local_emptyP(); p.narr = sim.txt.cpN4; p.hiveAngle = mu1;
    p.arrow = struct('from', mu1, 'to', mu2, 'label', lbl, 'grow', f / sim.arrowFrames);
    sim_renderScene(window, prefs, layout, sim, tex, p);
end
p = local_emptyP(); p.narr = sim.txt.cpN4; p.hiveAngle = mu2;
p.arrow = struct('from', mu1, 'to', mu2, 'label', lbl, 'grow', 1);
sim_renderScene(window, prefs, layout, sim, tex, p);
mergedTask_waitOrAbort(sim.phasePauseSec * 1.3, abortKey);

% ---- (5) new bees one at a time around mu2 -----------------------------
sim_revealBees(window, prefs, layout, sim, tex, sim.txt.cpN5, mu2, bees2, [], abortKey, devices);
mergedTask_waitOrAbort(sim.phasePauseSec * 1.5, abortKey);
end


% ======================================================================
function offs = local_beeOffsets(provided, n, sigma)
% Return n bee offsets. Use the provided list where available; if n exceeds it,
% extend deterministically (same every run) with a fixed sigma-scaled spread so
% nBeesCP can be increased without editing the offset list.
provided = provided(:)';
if n <= numel(provided)
    offs = provided(1:max(0, n));
    return;
end
pool = [-1.3 0.5 -0.4 1.1 -0.8 0.2 0.9 -1.0 0.6 -0.2 1.25 -0.65];
offs = provided;
i = 1;
while numel(offs) < n
    offs(end+1) = round(sigma * pool(mod(i-1, numel(pool)) + 1)); %#ok<AGROW>
    i = i + 1;
end
offs = offs(1:n);
end

function p = local_emptyP()
p = struct('narr', '', 'hiveAngle', [], 'bees', [], 'beeAlphas', [], ...
           'fadeBee', [], 'fadeAlpha', 1, 'curveMu', [], 'curveFrac', 1, 'arrow', []);
end

function local_checkAbort(abortKey)
[kd, ~, kc] = KbCheck(-1);
if kd && kc(abortKey)
    error('User:Abort', 'Aborted by user.');
end
end
