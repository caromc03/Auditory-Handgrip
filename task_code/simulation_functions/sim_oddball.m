function sim_oddball(window, prefs, layout, tex, sim, abortKey, devices)
% sim_oddball  Environment 2 animation (current "lone-bee" framing).
%   - the hive drifts in small steps; each step shows an arrow (no number) and
%     a bee that comes from DIRECTLY at the hive. One stable narration line.
%   - then ONE bee strays far away on its own (the hive does NOT move)
%   - then the hive RESUMES drifting (same pattern: drift + bee from the hive),
%     showing the stray was a one-off -- NOT a changepoint-style cluster and NOT
%     a Gaussian spread.
% Bees appear one at a time and cross-fade; if `devices` is supplied each bee
% also plays the spatialised stimulus at its angle. No SPACE pacing inside.

if nargin < 7, devices = []; end

steps    = local_takeN(sim.obSteps,          sim.nStepsOB);
revSteps = local_takeN(sim.obReversionSteps,  sim.nReversionOB);
shown    = [];

% ---- drifting random walk ----------------------------------------------
[finalHive, shown] = local_driftSteps(window, prefs, layout, sim, tex, abortKey, ...
                                      devices, sim.txt.obN1, sim.obStart, steps, shown);
mergedTask_waitOrAbort(sim.phasePauseSec, abortKey);

% ---- the lone stray bee (hive stays put) -------------------------------
shown = sim_revealBees(window, prefs, layout, sim, tex, sim.txt.obN3, finalHive, ...
                       sim.obOddball, shown, abortKey, devices);
mergedTask_waitOrAbort(sim.phasePauseSec * 1.4, abortKey);

% ---- back to normal: the hive resumes drifting -------------------------
local_driftSteps(window, prefs, layout, sim, tex, abortKey, ...
                 devices, sim.txt.obN4, finalHive, revSteps, shown);
mergedTask_waitOrAbort(sim.phasePauseSec * 1.5, abortKey);
end


% ======================================================================
function [cur, shown] = local_driftSteps(window, prefs, layout, sim, tex, abortKey, devices, narr, cur, stepList, shown)
% One drift sweep: per step, grow a (numberless) arrow, move the hive, and a bee
% comes from directly at the hive's new spot.
for i = 1:numel(stepList)
    nxt = cur + stepList(i);

    % arrow grows (hive at cur; the lingering bee stays visible)
    for f = 1:sim.arrowFrames
        local_checkAbort(abortKey);
        p = local_emptyP(); p.narr = narr; p.hiveAngle = cur;
        if ~isempty(shown), p.bees = shown(end); p.beeAlphas = 1; end
        p.arrow = struct('from', cur, 'to', nxt, 'label', '', 'grow', f / sim.arrowFrames, 'side', 'above');
        sim_renderScene(window, prefs, layout, sim, tex, p);
    end
    % hive jumps to the new spot, arrow full
    p = local_emptyP(); p.narr = narr; p.hiveAngle = nxt;
    if ~isempty(shown), p.bees = shown(end); p.beeAlphas = 1; end
    p.arrow = struct('from', cur, 'to', nxt, 'label', '', 'grow', 1, 'side', 'above');
    sim_renderScene(window, prefs, layout, sim, tex, p);
    mergedTask_waitOrAbort(sim.holdSec, abortKey);

    % a bee comes from directly at the hive (no scatter -- the oddball pattern)
    shown = sim_revealBees(window, prefs, layout, sim, tex, narr, nxt, nxt, shown, abortKey, devices);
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
p = struct('narr', '', 'hiveAngle', [], 'bees', [], 'beeAlphas', [], ...
           'fadeBee', [], 'fadeAlpha', 1, 'curveMu', [], 'curveFrac', 1, 'arrow', []);
end

function local_checkAbort(abortKey)
[kd, ~, kc] = KbCheck(-1);
if kd && kc(abortKey)
    error('User:Abort', 'Aborted by user.');
end
end
