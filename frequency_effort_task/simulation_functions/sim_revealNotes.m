function dots = sim_revealNotes(window, prefs, layout, sim, narr, centerSemi, newNotes, dots, dotMode, abortKey, devices, extra)
% sim_revealNotes  Play a group of notes one at a time, at a fixed passage centre.
%   For every note: the tone is scheduled, the key lights up (fills) for the same instant and stays
%   lit for the length of the note while its dot fades in above the key; the key goes dark again
%   and the dot stays. Then a pause of sim.holdSec.
%
%   dotMode = 'accumulate' : dots pile up (changepoint: the spread becomes visible)
%   dotMode = 'last'       : only the newest dot stays (oddball: the note IS the centre)
%
% `dots` carries the lingering dots (semitones) in and out so successive groups chain; returns the
% updated list. `extra` (optional) is a struct of further scene params kept on every frame
% (e.g. curveMu for a curve that stays while notes play).
if nargin < 11, devices = []; end
if nargin < 12 || isempty(extra), extra = struct(); end
if isempty(dotMode), dotMode = 'accumulate'; end

noteSec = prefs.pitch.noteSec;
lead = sim.leadSec;

for k = 1:numel(newNotes)
    cur = newNotes(k);
    key = sim_keyOf(prefs, cur);
    if strcmpi(dotMode, 'last')
        base = [];
    else
        base = dots;
    end

    % schedule the tone and show the lit key for the same instant
    tNote = GetSecs() + lead;
    sim_playNote(devices, prefs, sim, cur, tNote);
    ifi = Screen('GetFlipInterval', window.onScreen);
    p = local_p(extra, narr, centerSemi);
    p.litKey = key;
    p.dots = [base, cur];
    p.dotAlphas = [ones(1, numel(base)), 0];
    sim_renderScene(window, prefs, layout, sim, p, tNote - 0.5 * ifi);

    % key lit for the length of the note; the dot fades in meanwhile
    while GetSecs() < tNote + noteSec
        local_abort(abortKey);
        frac = min(1, max(0, (GetSecs() - tNote) / noteSec));
        p = local_p(extra, narr, centerSemi);
        p.litKey = key;
        p.dots = [base, cur];
        p.dotAlphas = [ones(1, numel(base)), frac];
        sim_renderScene(window, prefs, layout, sim, p);
    end

    % key dark again, dot stays
    dots = [base, cur];
    p = local_p(extra, narr, centerSemi);
    p.dots = dots;
    p.dotAlphas = ones(1, numel(dots));
    sim_renderScene(window, prefs, layout, sim, p);
    mergedTask_waitOrAbort(sim.holdSec, abortKey);
end
end


% ======================================================================
function p = local_p(extra, narr, centerSemi)
p = struct('narr', narr, 'centerSemi', centerSemi, 'litKey', [], 'dots', [], 'dotAlphas', [], ...
           'curveMu', [], 'curveFrac', 1, 'arrow', []);
fn = fieldnames(extra);
for i = 1:numel(fn)
    p.(fn{i}) = extra.(fn{i});
end
end

function local_abort(abortKey)
[kd, ~, kc] = KbCheck(-1);
if kd && kc(abortKey)
    error('User:Abort', 'Aborted by user.');
end
end
