function sim = sim_defaults(prefs, mode)
% sim_defaults  All tunables + wording for the keyboard explainer, in ONE place, shared by
%   simulation_auditoryTask  (mode 'full'     = the pre-task explainer, run once on its own)
%   simulation_blockReminder (mode 'reminder' = the short in-task reminder before a main block)
%
% Everything is in SEMITONES on the response keyboard (0 = 220 Hz; presented notes 0..24).
% prefs.sim.<field>           overrides any default (both modes)
% prefs.sim.reminder.<field>  overrides on top of that, for the reminder only
%
% How a scene is drawn (sim_renderScene): the task's own keyboard; the key that sounds lights up
% (fills) for the length of the note; a small dot appears above the key and LINGERS, so after a
% few notes the dots show the spread of the passage; a pointer above the keys marks the center
% of the passage (the hidden mean); the bell curve is drawn over the dots; arrows show shifts
% and drift steps. Only photometer-matched colours are used (grey for pointer / dots / arrows,
% mustard for the curve, the task's key colours for the keyboard).
if nargin < 2 || isempty(mode), mode = 'full'; end

d = struct();

% ---- statistics ---------------------------------------------------------
d.sigma          = prefs.task.sigmaNoiseSemi;   % semitones; SD of the bell spread (real task value)
d.nNotesCP       = 5;                  % notes before the shift, and after
d.nStepsOB       = 5;                  % drift steps in the oddball demo
d.nReversionOB   = 3;                  % drift steps after the stray note
d.dotModeCP      = 'accumulate';       % changepoint: dots pile up (that IS the spread)
d.dotModeOB      = 'last';             % oddball: only the last note's dot stays (the notes wander, no spread)

% ---- sound --------------------------------------------------------------
d.playSound      = true;               % play each note through the tone bank (needs devices)
d.leadSec        = 0.08;               % each note is scheduled this far ahead, with the lit key flipped for the same moment

% ---- illustrative notes (semitones) --------------------------------------
d.cpMu1          = 8;                  % Changepoint: passage center before the shift
d.cpMu2          = 16;                 % Changepoint: passage center after the shift
d.cpNoteOff1     = [-2, -0.5, 1, 2, -1];
d.cpNoteOff2     = [1.5, -1, 2, -2, 0.5];

d.obStart        = 12;                 % Oddball: wandering passage start
d.obSteps        = [2, 1.5, -3, -1, 2.5];   % drift steps
d.obOddball      = 3;                  % the stray note (absolute semitone)
d.obReversionSteps = [-1.5, 1, -0.5];  % drift steps AFTER the stray (back to normal)

% ---- geometry (px, designed for 1920 x 1080; scaled with the keyboard layout) ----
d.dotSize        = 16;                 % lingering dot diameter
d.pointerWidth   = 34;                 % passage pointer (downward triangle) width
d.pointerHeight  = 20;
d.curveThickness = 4;
d.arrowThickness = 4;
d.arrowHead      = 18;                 % arrow head length (px)

% ---- colours (photometer-matched; see colorLumCheck.m) -------------------
d.dotColor       = prefs.responseMarkerColor;   % [128 128 128]
d.pointerColor   = prefs.responseMarkerColor;
d.arrowColor     = [128 128 128];
d.curveColor     = [143 129  29];      % palette mustard, same brightness as the key colour
d.strayColor     = prefs.fdbk.incorrectArc;     % [183 108 94] photometer-matched red: the stray note in the oddball animation and melody

% ---- timing -------------------------------------------------------------
d.curveFrames    = 80;
d.arrowFrames    = 45;
d.holdSec        = 1.00;               % pause after each note (after it has sounded)
d.stepPauseSec   = 1.40;               % pause between drift steps
d.phasePauseSec  = 3.50;               % holds each narration line between sub-phases
d.endAnimPause   = 0.40;

% ---- text sizes ---------------------------------------------------------
d.titleSize      = 46;
d.subtitleSize   = 30;                 % the (Changepoint)/(Oddball) line under the title
d.bodySize       = 30;
d.promptSize     = 24;
d.narrSize       = 30;
d.wrapChars      = 60;

% ---- wording ------------------------------------------------------------
t.s1title = 'Now the Rehearsal';
t.s1body  = ['Well done with the practice! From now on your partner plays from a PASSAGE: a range of ' ...
             'notes centered somewhere on the keyboard. Their notes fall near the center of that range, so ' ...
             'keeping track of where the passage sits tells you which note is likely to come next.'];

t.s2title = 'Two Kinds of Passages';
t.s2body  = ['Your partner will play in two different styles -- one style in each of your two sessions. ' ...
             'Let''s walk through both so you know what to expect.'];

% Condition-keyed (presented in the participant's real session order)
t.cpDesc = 'Steady Passage with Sudden Shifts';
t.cpSub  = '(Changepoint)';
t.cpBody = ['Here the passage stays in one place, and the notes fall near its center. ' ...
            'Every so often the WHOLE passage shifts to a new part of the keyboard -- and from ' ...
            'then on, the notes come from around the new center.'];

t.obDesc = 'Wandering Passage with Stray Notes';
t.obSub  = '(Oddball)';
t.obBody = ['Here your partner''s notes wander gradually, a small step at a time. ' ...
            'Once in a while your partner plays a single stray note far away -- a one-off slip (shown here in red). ' ...
            'The music then goes back to the wandering notes, as if the stray had never happened.'];

t.s7title = 'You''re Ready';
t.s7body  = ['That''s both styles. Remember, in one the passage occasionally shifts to a new place. ' ...
             'In the other the notes wander slowly, and once in a while one note strays as a one-off slip. ' ...
             'Before each session you will get a short reminder of the style you are about to play.' char(10) char(10) ...
             'Press SPACE to continue.'];

% narration shown along the top during the animations
t.cpN1 = 'The passage sits in one part of the keyboard...';
t.cpN2 = 'Your partner''s notes fall near its center.';
t.cpN3 = 'They spread out in a bell shape around the center.';
t.cpN4 = 'Every so often the whole passage shifts...';
t.cpN5 = '...and now the notes come from around the new center.';
t.cpArrowLabel = 'passage shifts';

% one stable line for the WHOLE drift (no per-note repetition)
t.obN1 = 'The notes wander step by step.';
t.obN3 = 'Sometimes one note strays far away -- a one-off slip (shown in red).';
t.obN4 = 'BUT it was a one-off: the notes go back to wandering, as before.';

% wording used only by the short in-task reminder (simulation_blockReminder)
t.remTitle  = 'Reminder: %s';          % %s = cpDesc / obDesc
t.cpRemBody = ['In this session the passage stays in one place, and the notes fall near its center. ' ...
               'Every so often the WHOLE passage shifts to a new part of the keyboard -- from then on ' ...
               'the notes come from around the new center.'];
t.obRemBody = ['In this session your partner''s notes wander in small steps. Once in a while a single ' ...
               'note strays far away -- a one-off slip (shown in red in the example) -- and then the notes go back to wandering as before.'];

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
if ~(hasSim && isfield(prefs.sim, 'nNotesCP'))
    d.nNotesCP = numel(d.cpNoteOff1);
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
    r.nNotesCP      = 3;       % notes before the shift, and after
    r.nStepsOB      = 3;       % drift steps before the stray note
    r.nReversionOB  = 2;       % drift steps after the stray note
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
        if isfield(R, 'cpNoteOff1') && ~isfield(R, 'nNotesCP'),            d.nNotesCP     = numel(d.cpNoteOff1);       end
        if isfield(R, 'obSteps') && ~isfield(R, 'nStepsOB'),              d.nStepsOB     = numel(d.obSteps);          end
        if isfield(R, 'obReversionSteps') && ~isfield(R, 'nReversionOB'), d.nReversionOB = numel(d.obReversionSteps); end
    end
end

sim = d;
end
