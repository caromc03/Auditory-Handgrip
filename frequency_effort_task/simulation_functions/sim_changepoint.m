function sim_changepoint(window, prefs, layout, sim, abortKey, devices)
% sim_changepoint  "Steady passage with sudden shifts" animation, on the keyboard.
%   (1) the passage pointer appears at mu1
%   (2) notes play one at a time near mu1 (key lights, dot lingers above it)
%   (3) the bell-shaped spread is swept in over the dots
%   (4) the WHOLE passage shifts (labelled arrow mu1 -> mu2); dots and curve clear, pointer jumps
%   (5) new notes play near mu2
% No SPACE pacing inside; pacing is set by sim.holdSec / sim.phasePauseSec.

if nargin < 6, devices = []; end
mu1 = sim.cpMu1;
mu2 = sim.cpMu2;
notes1 = mu1 + local_noteOffsets(sim.cpNoteOff1, sim.nNotesCP, sim.sigma);
notes2 = mu2 + local_noteOffsets(sim.cpNoteOff2, sim.nNotesCP, sim.sigma);
notes1 = local_clamp(notes1, prefs);
notes2 = local_clamp(notes2, prefs);

% ---- (1) pointer at mu1 -------------------------------------------------
p = local_emptyP(); p.narr = sim.txt.cpN1; p.centerSemi = mu1;
sim_renderScene(window, prefs, layout, sim, p);
mergedTask_waitOrAbort(sim.phasePauseSec, abortKey);

% ---- (2) notes one at a time near mu1 ----------------------------------
dots = sim_revealNotes(window, prefs, layout, sim, sim.txt.cpN2, mu1, notes1, [], sim.dotModeCP, abortKey, devices);
mergedTask_waitOrAbort(sim.phasePauseSec, abortKey);

% ---- (3) sweep the bell curve over the dots ----------------------------
for f = 1:sim.curveFrames
    local_checkAbort(abortKey);
    p = local_emptyP(); p.narr = sim.txt.cpN3; p.centerSemi = mu1;
    p.dots = dots; p.dotAlphas = ones(1, numel(dots));
    p.curveMu = mu1; p.curveFrac = f / sim.curveFrames;
    sim_renderScene(window, prefs, layout, sim, p);
end
p = local_emptyP(); p.narr = sim.txt.cpN3; p.centerSemi = mu1;
p.dots = dots; p.dotAlphas = ones(1, numel(dots)); p.curveMu = mu1; p.curveFrac = 1;
sim_renderScene(window, prefs, layout, sim, p);
mergedTask_waitOrAbort(sim.phasePauseSec * 1.4, abortKey);

% ---- (4) the passage shifts mu1 -> mu2 (arrow grows, then pointer jumps, dots clear) -----
lbl = sim.txt.cpArrowLabel;
for f = 1:sim.arrowFrames
    local_checkAbort(abortKey);
    p = local_emptyP(); p.narr = sim.txt.cpN4; p.centerSemi = mu1;
    p.dots = dots; p.dotAlphas = ones(1, numel(dots)); p.curveMu = mu1;
    p.arrow = struct('from', mu1, 'to', mu2, 'label', lbl, 'grow', f / sim.arrowFrames);
    sim_renderScene(window, prefs, layout, sim, p);
end
p = local_emptyP(); p.narr = sim.txt.cpN4; p.centerSemi = mu2;
p.arrow = struct('from', mu1, 'to', mu2, 'label', lbl, 'grow', 1);
sim_renderScene(window, prefs, layout, sim, p);
mergedTask_waitOrAbort(sim.phasePauseSec * 1.3, abortKey);

% ---- (5) new notes one at a time near mu2 ------------------------------
sim_revealNotes(window, prefs, layout, sim, sim.txt.cpN5, mu2, notes2, [], sim.dotModeCP, abortKey, devices);
mergedTask_waitOrAbort(sim.phasePauseSec * 1.5, abortKey);
end


% ======================================================================
function offs = local_noteOffsets(provided, n, sigma)
provided = provided(:)';
if n <= numel(provided)
    offs = provided(1:max(0, n));
    return;
end
pool = [-1.3 0.5 -0.4 1.1 -0.8 0.2 0.9 -1.0 0.6 -0.2 1.25 -0.65];
offs = provided;
i = 1;
while numel(offs) < n
    offs(end+1) = round(2 * sigma * pool(mod(i-1, numel(pool)) + 1)) / 2; %#ok<AGROW>  (snapped to half semitones)
    i = i + 1;
end
offs = offs(1:n);
end

function v = local_clamp(v, prefs)
% keep the illustrative notes on the presented keys
lo = prefs.pitch.stimRangeSemi(1);
hi = prefs.pitch.stimRangeSemi(2);
v = min(max(v, lo), hi);
end

function p = local_emptyP()
p = struct('narr', '', 'centerSemi', [], 'litKey', [], 'dots', [], 'dotAlphas', [], ...
           'curveMu', [], 'curveFrac', 1, 'arrow', []);
end

function local_checkAbort(abortKey)
[kd, ~, kc] = KbCheck(-1);
if kd && kc(abortKey)
    error('User:Abort', 'Aborted by user.');
end
end
