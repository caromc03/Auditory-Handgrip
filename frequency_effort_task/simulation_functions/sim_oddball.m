function sim_oddball(window, prefs, layout, sim, abortKey, devices)
% sim_oddball  "Wandering passage with stray notes" animation, on the keyboard.
%   - the notes wander in small steps: each step shows an unlabelled arrow, the pointer moves,
%     and a note plays at the new position (its dot replaces the previous one). One stable
%     narration line ("The notes wander step by step.").
%   - then ONE note strays far away: a one-off slip (the pointer does NOT move)
%   - then the notes RESUME wandering from where they were, showing the stray was a one-off --
%     NOT a changepoint-style cluster and NOT a bell-shaped spread.
% No SPACE pacing inside.

if nargin < 6, devices = []; end

steps    = local_takeN(sim.obSteps,          sim.nStepsOB);
revSteps = local_takeN(sim.obReversionSteps,  sim.nReversionOB);
dots     = [];

% ---- the wandering passage ---------------------------------------------
[finalCentre, dots] = local_driftSteps(window, prefs, layout, sim, abortKey, devices, ...
                                       sim.txt.obN1, sim.obStart, steps, dots);
mergedTask_waitOrAbort(sim.phasePauseSec, abortKey);

% ---- the lone stray note (pointer stays put) ---------------------------
stray = min(max(sim.obOddball, prefs.pitch.stimRangeSemi(1)), prefs.pitch.stimRangeSemi(2));
strayColor = prefs.fdbk.incorrectArc;        % the stray's key and dot are shown in red (photometer-matched), sim.strayColor to change
if isfield(sim, 'strayColor') && numel(sim.strayColor) == 3
    strayColor = sim.strayColor(:)';
end
strayLook = struct('litColor', strayColor, 'lastDotColor', strayColor);
dots = sim_revealNotes(window, prefs, layout, sim, sim.txt.obN3, finalCentre, stray, dots, 'accumulate', abortKey, devices, strayLook);
mergedTask_waitOrAbort(sim.phasePauseSec * 1.4, abortKey);

% ---- back to normal: the passage resumes wandering ---------------------
local_driftSteps(window, prefs, layout, sim, abortKey, devices, sim.txt.obN4, finalCentre, revSteps, dots, strayColor);
mergedTask_waitOrAbort(sim.phasePauseSec * 1.5, abortKey);
end


% ======================================================================
function [cur, dots] = local_driftSteps(window, prefs, layout, sim, abortKey, devices, narr, cur, stepList, dots, firstDotColor)
% One drift sweep: per step, grow a (numberless) arrow, move the pointer, and a note plays right at
% the passage's new centre (only its dot stays: dotMode 'last').
% firstDotColor (optional): colour of the dot that is still up when the sweep starts (the stray's dot
% stays red until the next note replaces it).
if nargin < 11, firstDotColor = []; end
lo = prefs.task.latentRangeSemi(1);          % the wandering centre stays inside the task's latent range
hi = prefs.task.latentRangeSemi(2);
for i = 1:numel(stepList)
    nxt = min(max(cur + stepList(i), lo), hi);
    keepColor = (i == 1) && numel(firstDotColor) == 3;

    % arrow grows (pointer at cur; the lingering dot stays visible)
    for f = 1:sim.arrowFrames
        local_checkAbort(abortKey);
        p = local_emptyP(); p.narr = narr; p.centerSemi = cur;
        if ~isempty(dots), p.dots = dots(end); p.dotAlphas = 1; end
        if keepColor, p.lastDotColor = firstDotColor; end
        p.arrow = struct('from', cur, 'to', nxt, 'label', '', 'grow', f / sim.arrowFrames);
        sim_renderScene(window, prefs, layout, sim, p);
    end
    % pointer jumps to the new centre, arrow full
    p = local_emptyP(); p.narr = narr; p.centerSemi = nxt;
    if ~isempty(dots), p.dots = dots(end); p.dotAlphas = 1; end
    if keepColor, p.lastDotColor = firstDotColor; end
    p.arrow = struct('from', cur, 'to', nxt, 'label', '', 'grow', 1);
    sim_renderScene(window, prefs, layout, sim, p);
    mergedTask_waitOrAbort(sim.holdSec, abortKey);

    % a note right at the centre (no scatter -- the oddball pattern); its dot replaces the old one
    dots = sim_revealNotes(window, prefs, layout, sim, narr, nxt, nxt, dots, 'last', abortKey, devices);
    mergedTask_waitOrAbort(sim.stepPauseSec, abortKey);

    cur = nxt;
end
end

function out = local_takeN(vec, n)
% Return n values from vec, cycling if vec is shorter (so nStepsOB / nReversionOB
% can exceed the listed step counts).
vec = vec(:)';
if n <= 0, out = []; return; end
if isempty(vec), out = zeros(1, n); return; end
if numel(vec) >= n, out = vec(1:n); return; end
out = repmat(vec, 1, ceil(n / numel(vec)));
out = out(1:n);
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
