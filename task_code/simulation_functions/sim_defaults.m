function sim = sim_defaults(prefs, mode)
% sim_defaults  All tunables + wording for the bee explainer, in ONE place, shared by
%   simulation_auditoryTask  (mode 'full'     = the pre-task explainer, run once on its own)
%   simulation_blockReminder (mode 'reminder' = the short in-task reminder before a main block)
%
% prefs.sim.<field>           overrides any default (both modes)
% prefs.sim.reminder.<field>  overrides on top of that, for the reminder only
if nargin < 2 || isempty(mode), mode = 'full'; end

d = struct();

% ---- statistics ---------------------------------------------------------
d.sigma          = prefs.task.sigma;   % degrees; SD of the bell spread (real task value)
d.nBeesCP        = 5;                  % bees before the changepoint, and after
d.nStepsOB       = 5;                  % random-walk steps in the oddball demo
d.nReversionOB   = 3;                  % bees back at the hive after the stray bee
d.beeMode        = 'crossfade';        % 'crossfade' = one bee visible at a time (the previous fades out as the next fades in); 'accumulate' = bees pile up

% ---- sound --------------------------------------------------------------
d.playSound      = true;               % play the participant's spatialised stimulus at each bee's angle (needs paths + an assigned HRTF)

% ---- illustrative angles (DISPLAY degrees: -90 = left, 0 = front, +90 = right)
d.cpMu1          = -30;                % Changepoint: hive before the jump
d.cpMu2          =  35;                % Changepoint: hive after the jump
d.cpBeeOff1      = [-20, -6, 7, 18, -11];
d.cpBeeOff2      = [ 14, -9, 22, -3, 6];

d.obStart        = 0;                  % Oddball: drifting hive start
d.obSteps        = [13, 6, -18, -8, 16];   % not strictly alternating: two right (2nd smaller), two left (2nd smaller), then right
d.obOddball      = -60;                % the lone stray bee
d.obReversionSteps = [-7, 5, -4];      % small drift steps AFTER the stray (back to normal drifting; bee comes from the hive each step)

% ---- geometry (px) ------------------------------------------------------
d.beeOffset      = 25;                 % bees sit just outside the arc
d.hiveOffset     = 120;                % hive sits further out (above the bees)
d.arrowOffset    = 62;                 % step-arrow radius offset BELOW the hive (clockwise steps)
d.curveBase      = 10;                 % gaussian baseline lift off the arc
d.curveAmp       = 95;                 % gaussian peak height
d.basketScale    = prefs.anim.basketScale;
d.beeSize        = round(prefs.anim.beeSize * 0.85);   % ARC bees -- slightly smaller than the task
d.hiveSize       = round(prefs.anim.beeSize * 1.6);
d.arrowAboveOffset = d.hiveOffset + round(d.hiveSize * 0.5) + 10;   % radius offset for arrows routed ABOVE the hive (counterclockwise steps); lower this if it clips off the top
d.introHiveSize  = 200;                % hive image on intro screen 1
d.introBeeSize   = 150;                % bee image on intro screen 2 (separate; smaller)
d.arcThickness   = 6;
d.curveThickness = 4;

% ---- colours ------------------------------------------------------------
d.arcColor       = prefs.localization.arc_color;
d.curveColor     = [143 129  29];   % palette mustard (photometer-matched, same brightness as the arcs)
d.arrowColor     = [128 128 128];   % palette gray    (photometer-matched, same brightness as the arcs)

% ---- timing -------------------------------------------------------------
d.fadeFrames     = 45;
d.curveFrames    = 80;
d.arrowFrames    = 45;
d.holdSec        = 1.00;
d.stepPauseSec   = 1.40;
d.phasePauseSec  = 3.50;               % holds each narration line between sub-phases (raise for more reading time)
d.endAnimPause   = 0.40;

% ---- text sizes ---------------------------------------------------------
d.titleSize      = 46;
d.subtitleSize   = 30;                 % the (Changepoint)/(Oddball) line under the title
d.bodySize       = 30;
d.promptSize     = 24;
d.narrSize       = 30;
d.wrapChars      = 60;

% ---- wording ------------------------------------------------------------
t.s1title = 'Now the Main Task';
t.s1body  = ['Well done with the practice! In the main task the bees come from a BEEHIVE ' ...
             'somewhere around you. Bees arrive from near the hive, so keeping track of ' ...
             'where the hive is tells you where the next bee is likely to come from.'];

t.s2title = 'Two Kinds of Bee Behavior';
t.s2body  = ['From now on the bees will behave in two different ways -- one way in each ' ...
             'of your two main sessions. Let''s walk through both so you know what to expect.'];

% Condition-keyed (presented in the participant's real session order)
t.cpDesc = 'Steady Beehive with Sudden Relocations';
t.cpSub  = '(Changepoint)';
t.cpBody = ['Here the beehive mostly stays put, and bees arrive from nearby locations. ' ...
            'Every so often the WHOLE hive relocates -- and from ' ...
            'then on, the bees come from around its new spot.'];

t.obDesc = 'Drifting Beehive with Wandering Bees';
t.obSub  = '(Oddball)';
t.obBody = ['Here the hive drifts gradually, taking small steps in different ' ...
            'directions, and bees arrive from directly in front of the hive. ' ...
            'Once in a while a single bee strays far off on its own -- but the ' ...
            'hive stays where it was, and the next bees then come from the hive again.'];

t.s7title = 'You''re Ready';
t.s7body  = ['That''s both environments. Remember, in one the hive occasionally jumps to ' ...
             'a new place. In the other, it drifts slowly while an occasional ' ...
             'bee strays. Before each main session you will get a short reminder of ' ...
             'the one you are about to do.' char(10) char(10) ...
             'Press SPACE to continue.'];

% narration shown along the top during the animations
t.cpN1 = 'The hive sits at one location...';
t.cpN2 = 'Bees arrive from directions near the hive.';
t.cpN3 = 'Their directions fall in a bell-shaped spread around the hive.';
t.cpN4 = 'Occasionally the whole hive relocates...';
t.cpN5 = '...and now the bees arrive from around its new location.';

% one stable line for the WHOLE drift (no per-bee repetition)
t.obN1 = 'The hive drifts step by step, and each bee comes from where the hive is now.';
t.obN3 = 'Sometimes one bee strays far away on its own.';
t.obN4 = 'BUT that single straying bee was an occasional one-off event -- next, bees reappear from the drifting hive, as before.';

% wording used only by the short in-task reminder (simulation_blockReminder)
t.remTitle  = 'Reminder: %s';          % %s = cpDesc / obDesc
t.cpRemBody = ['In this block the beehive mostly stays put, and bees arrive from nearby. ' ...
               'Every so often the WHOLE hive jumps to a new spot -- from then on the bees ' ...
               'come from around the new spot.'];
t.obRemBody = ['In this block the hive drifts in small steps, and bees arrive from directly in ' ...
               'front of it. Once in a while a single bee strays far off on its own -- but the ' ...
               'hive has NOT moved.'];

d.txt = t;

% ---- apply user overrides from prefs.sim --------------------------------
if isfield(prefs, 'sim') && isstruct(prefs.sim)
    fn = fieldnames(prefs.sim);
    for i = 1:numel(fn)
        if strcmp(fn{i}, 'reminder')
            continue;                       % applied below, in reminder mode only
        elseif strcmp(fn{i}, 'txt') && isstruct(prefs.sim.txt)
            tfn = fieldnames(prefs.sim.txt);
            for j = 1:numel(tfn)
                d.txt.(tfn{j}) = prefs.sim.txt.(tfn{j});
            end
        else
            d.(fn{i}) = prefs.sim.(fn{i});
        end
    end
end

% If a list was supplied but the matching count was NOT set explicitly, take the
% count from the list length -- so providing N offsets/steps shows N of them.
hasSim = isfield(prefs, 'sim') && isstruct(prefs.sim);
if ~(hasSim && isfield(prefs.sim, 'nBeesCP'))
    d.nBeesCP = numel(d.cpBeeOff1);
end
if ~(hasSim && isfield(prefs.sim, 'nStepsOB'))
    d.nStepsOB = numel(d.obSteps);
end
if ~(hasSim && isfield(prefs.sim, 'nReversionOB'))
    d.nReversionOB = numel(d.obReversionSteps);
end

% ---- reminder mode: same animation, shorter ------------------------------
if strcmpi(mode, 'reminder')
    r = struct();
    r.nBeesCP       = 3;       % bees before the jump, and after
    r.nStepsOB      = 3;       % drift steps before the stray bee
    r.nReversionOB  = 2;       % drift steps after the stray bee
    r.fadeFrames    = 20;
    r.curveFrames   = 1;       % 1 = the bell curve appears at once (no slow sweep)
    r.arrowFrames   = 25;
    r.holdSec       = 0.60;
    r.stepPauseSec  = 0.50;
    r.phasePauseSec = 2.00;
    rfn = fieldnames(r);
    for i = 1:numel(rfn), d.(rfn{i}) = r.(rfn{i}); end

    if hasSim && isfield(prefs.sim, 'reminder') && isstruct(prefs.sim.reminder)
        R = prefs.sim.reminder;
        ufn = fieldnames(R);
        for i = 1:numel(ufn)
            if strcmp(ufn{i}, 'txt') && isstruct(R.txt)
                tfn = fieldnames(R.txt);
                for j = 1:numel(tfn), d.txt.(tfn{j}) = R.txt.(tfn{j}); end
            else
                d.(ufn{i}) = R.(ufn{i});
            end
        end
        % a reminder-specific list without a matching count -> count = list length
        if isfield(R, 'cpBeeOff1') && ~isfield(R, 'nBeesCP'),             d.nBeesCP      = numel(d.cpBeeOff1);        end
        if isfield(R, 'obSteps') && ~isfield(R, 'nStepsOB'),              d.nStepsOB     = numel(d.obSteps);          end
        if isfield(R, 'obReversionSteps') && ~isfield(R, 'nReversionOB'), d.nReversionOB = numel(d.obReversionSteps); end
    end
end

sim = d;
end
