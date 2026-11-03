function shown = sim_revealBees(window, prefs, layout, sim, tex, narr, hiveAngle, newBees, shown, abortKey, devices)
% sim_revealBees  Reveal a group of bees one at a time, at a fixed hive angle.
%
%   beeMode = 'crossfade' (default): only one bee is visible at a time -- the
%       previously shown bee fades OUT as the next fades IN.
%   beeMode = 'accumulate': bees pile up on screen (the old behaviour).
%
% `shown` carries the currently-visible bee(s) in and out so successive groups
% chain smoothly (pass the value returned by the previous call). Returns the
% updated `shown`: a single bee in crossfade mode, the full list in accumulate.
%
% If `devices` is a non-empty audio struct and sim.playSound is true, the
% participant's spatialised stimulus is triggered at each bee's angle.
if nargin < 11, devices = []; end

mode = 'crossfade';
if isfield(sim, 'beeMode') && ~isempty(sim.beeMode), mode = sim.beeMode; end
crossfade = strcmpi(mode, 'crossfade');

for k = 1:numel(newBees)
    cur = newBees(k);
    sim_playBeeSound(devices, prefs, sim, cur);   % spatialised stimulus at the bee's angle
    for f = 1:sim.fadeFrames
        local_abort(abortKey);
        p = local_p(narr, hiveAngle);
        frac = f / sim.fadeFrames;
        if crossfade
            ang = []; alp = [];
            if ~isempty(shown)
                ang = shown(end); alp = 1 - frac;   % fade the lingering bee out
            end
            ang = [ang, cur]; alp = [alp, frac];     %#ok<AGROW> % fade the new bee in
            p.bees = ang; p.beeAlphas = alp;
        else
            p.bees = shown; p.fadeBee = cur; p.fadeAlpha = frac;
        end
        sim_renderScene(window, prefs, layout, sim, tex, p);
    end

    if crossfade
        shown = cur;
    else
        shown = [shown, cur]; %#ok<AGROW>
    end
    p = local_p(narr, hiveAngle);
    p.bees = shown; p.beeAlphas = ones(1, numel(shown));
    sim_renderScene(window, prefs, layout, sim, tex, p);
    mergedTask_waitOrAbort(sim.holdSec, abortKey);
end
end


% ======================================================================
function p = local_p(narr, hiveAngle)
p = struct('narr', narr, 'hiveAngle', hiveAngle, 'bees', [], 'beeAlphas', [], ...
           'fadeBee', [], 'fadeAlpha', 1, 'curveMu', [], 'curveFrac', 1, 'arrow', []);
end

function local_abort(abortKey)
[kd, ~, kc] = KbCheck(-1);
if kd && kc(abortKey)
    error('User:Abort', 'Aborted by user.');
end
end
