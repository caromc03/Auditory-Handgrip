function m = sim_melody(style, prefs)
% sim_melody  The FIXED demonstration melody of one passage style: the same notes for everyone, every
% time. Written by hand so that it sounds like a tune (every note is in the A major scale, on whole
% semitones) while following the task's own rules, so the two styles can be heard as two kinds of
% melody. It is never one of the tested sequences: those are drawn at random when the task runs.
%
%   m = sim_melody('CHANGEPOINT', prefs)   "Steady Passage with Sudden Shifts"
%   m = sim_melody('ODDBALL', prefs)       "Wandering Passage with Stray Notes"
%
% Semitones: 0 = 220 Hz (A3), 12 = A4, 24 = A5, as everywhere in the task.
%
% CHANGEPOINT  four phrases of 7 notes. Inside a phrase the notes circle one center (within 3
%              semitones of it, SD 1.7; the task's noise SD is 2); between phrases the center jumps
%              (7 -> 16 -> 4 -> 12: jumps of 9, 12 and 8 semitones; the task's minimum is 4).
%              The last note of each phrase is held; the tune ends on A.
%                phrase 1 (center  7)   7  9  5  7  4  9  7      E  F# D  E  C# F# E
%                phrase 2 (center 16)  16 17 14 16 19 14 16      C# D  B  C# E  B  C#
%                phrase 3 (center  4)   4  2  5  4  7  2  4      C# B  D  C# E  B  C#
%                phrase 4 (center 12)  12 14 11 12  9 14 12      A  B  G# A  F# B  A
% ODDBALL      27 notes. The line moves by the smallest steps of the scale (1 or 2 semitones; the task's
%              walk has SD 2, so these are its typical small steps), and three times one note strays
%              15 or 16 semitones away, to the top or the bottom of the keyboard (the task's minimum
%              is 6). Each stray is HELD for two beats, so the tune slows down on it, and after it the
%              line carries on from where it was. Ends on A, held.
%                7 9 11 9 7 5 7 [23] 9 11 12 14 12 14 16 17 16 [0] 14 12 11 9 7 9 [24] 11 12
%              In the explainer the stray keys light up in red (sim_soundsLike / sim.strayColor).
%              (History, 2026-12-10: version 1 had steps of up to 4 and strays of 9 to 12 semitones, hard
%              to tell apart by ear; version 2 had steps of 1-2 and strays of 14; this is version 3.)
%
% m fields
%   style, title          the style and its name (as in the explainer)
%   semi                  1 x n semitone of every note
%   keyIdx                1 x n key index of every note on the response keyboard
%   hz                    1 x n frequency
%   beats                 1 x n length of every note in beats (1 = one short note; sim_playMelody sets the beat)
%   isEvent               1 x n true on the first note after a shift (CHANGEPOINT) / on a stray (ODDBALL)
%   centerSemi            1 x n hidden center when the note plays (ODDBALL: the stray leaves it where it was)
%   eventLabel            words shown at an event ("passage shifts" / "stray note")
%
% To try other notes without editing this file, set in auditoryTaskprefs.m, for example,
%   prefs.sim.melody.ODDBALL.semi = [...]; prefs.sim.melody.ODDBALL.isEvent = [...]; prefs.sim.melody.ODDBALL.beats = [...];
% (semi is required, the other two are filled in when left out: no events, one beat per note).

style = upper(char(style));
m = struct();
m.style = style;

switch style
    case 'CHANGEPOINT'
        centers = [7 16 4 12];
        offsets = {[0 2 -2 0 -3 2 0], [0 1 -2 0 3 -2 0], [0 -2 1 0 3 -2 0], [0 2 -1 0 -3 2 0]};
        phraseBeats = [1 1 1 1 1 1 2];
        semi = [];
        beats = [];
        isEvent = false(1, 0);
        centerSemi = [];
        for p = 1:numel(centers)
            semi = [semi, centers(p) + offsets{p}]; %#ok<AGROW>
            beats = [beats, phraseBeats]; %#ok<AGROW>
            ev = false(1, numel(offsets{p}));
            ev(1) = p > 1;                       % the first note of a new phrase is the shift
            isEvent = [isEvent, ev]; %#ok<AGROW>
            centerSemi = [centerSemi, repmat(centers(p), 1, numel(offsets{p}))]; %#ok<AGROW>
        end
        m.title = 'Steady Passage with Sudden Shifts';
        m.eventLabel = 'passage shifts';

    case 'ODDBALL'
        % wandering line in steps of 1-2 semitones; the three strays are 15-16 semitones from where the line is
        semi = [7 9 11 9 7 5 7, 23, 9 11 12 14 12 14 16 17 16, 0, 14 12 11 9 7 9, 24, 11 12];
        isEvent = false(1, numel(semi));
        isEvent([8 18 25]) = true;               % the three stray notes (23, 0 and 24)
        beats = ones(1, numel(semi));
        beats(isEvent) = 2;                      % each stray is held twice as long: the tune slows down on it
        beats(end) = 2;
        centerSemi = local_centers(style, semi, isEvent);
        m.title = 'Wandering Passage with Stray Notes';
        m.eventLabel = 'stray note';

    otherwise
        error('sim_melody: style must be CHANGEPOINT or ODDBALL (got %s).', style);
end

% Optional replacement from prefs.sim.melody.<STYLE>
if isfield(prefs, 'sim') && isfield(prefs.sim, 'melody') && isstruct(prefs.sim.melody) && isfield(prefs.sim.melody, style)
    u = prefs.sim.melody.(style);
    changed = false;
    if isfield(u, 'semi') && ~isempty(u.semi)
        semi = double(u.semi(:)');
        isEvent = false(1, numel(semi));
        beats = ones(1, numel(semi));
        changed = true;
    end
    if isfield(u, 'isEvent') && numel(u.isEvent) == numel(semi)
        isEvent = logical(u.isEvent(:)');
        changed = true;
    end
    if changed
        centerSemi = local_centers(style, semi, isEvent);
    end
    if isfield(u, 'beats') && numel(u.beats) == numel(semi)
        beats = double(u.beats(:)');
    end
    if isfield(u, 'title') && ~isempty(u.title)
        m.title = char(u.title);
    end
end

% Every note must be a key of the response keyboard
n = numel(semi);
keysSemi = prefs.pitch.keysSemi(:)';
keyIdx = nan(1, n);
for i = 1:n
    [d, k] = min(abs(keysSemi - semi(i)));
    if d > 1e-6
        error('sim_melody: note %d (%g semitones) is not a key of the keyboard (key step %g).', i, semi(i), prefs.pitch.stepSemi);
    end
    keyIdx(i) = k;
end

m.semi = semi;
m.keyIdx = keyIdx;
m.hz = prefs.pitch.fLoHz * 2 .^ (semi / 12);
m.beats = beats;
m.isEvent = isEvent;
m.centerSemi = centerSemi;
end


function centerSemi = local_centers(style, semi, isEvent)
% Hidden center when each note plays, for notes given by hand.
% CHANGEPOINT: every run of notes between two shifts gets the middle (rounded mean) of its notes.
% ODDBALL: the note itself, except on a stray, which leaves the center where it was.
n = numel(semi);
centerSemi = nan(1, n);
if strcmp(style, 'CHANGEPOINT')
    starts = unique([1, find(isEvent)]);
    stops = [starts(2:end) - 1, n];
    for k = 1:numel(starts)
        idx = starts(k):stops(k);
        centerSemi(idx) = round(mean(semi(idx)));
    end
else
    for i = 1:n
        if isEvent(i) && i > 1
            centerSemi(i) = centerSemi(i - 1);
        else
            centerSemi(i) = semi(i);
        end
    end
end
end
