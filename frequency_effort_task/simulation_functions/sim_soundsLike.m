function played = sim_soundsLike(window, devices, prefs, layout, sim, style, abortKey, headline)
% sim_soundsLike  The last step of a style's explanation: after its animation, one line
% ("This is what it sounds like.") and then the FIXED demonstration melody of that style (sim_melody),
% played on the same keyboard with every key lighting up as its note sounds, and the words
% "passage shifts" / "stray note" under the line at each event (sim_playMelody).
%
%   sim_soundsLike(window, devices, prefs, layout, sim, 'CHANGEPOINT', abortKey)
%   sim_soundsLike(window, devices, prefs, layout, sim, 'ODDBALL', abortKey)
%   sim_soundsLike(..., abortKey, headline)     another line at the top instead of "This is what it sounds like."
%
% Called by simulation_auditoryTask (after sim_changepoint / sim_oddball) and by simulation_blockReminder
% (the reminder before a session, which plays the melody in place of the animation). The animations
% themselves are not changed.
%
% Settings (all optional; set them as prefs.sim.<name> in auditoryTaskprefs.m, and as
% prefs.sim.reminder.<name> for the reminder only):
%   melodyAfter     true (default) = play the melody after the animation; false = animation only
%   melodyPreSec    how long the line is up before the first note (default 2.5 s, 2.0 s in the reminder)
%   melodyPostSec   pause after the last note (default 1.5 s)
%   melodyBeatSec   length of one short note (default 0.30 s; larger = slower tune)
%   strayColor      colour of the stray keys in the oddball melody (default prefs.fdbk.incorrectArc, the
%                   photometer-matched red of the feedback screen; [128 128 128] = grey like the other keys)
% Wording (prefs.sim.txt.<name>):
%   cpSoundsLike, obSoundsLike    default 'This is what it sounds like.'
% The notes of the two melodies are in simulation_functions/sim_melody.m.
%
% Nothing is played (played = false) when the setting is off, when the animation runs without sound
% (sim.playSound = false) or when there is no audio device. A problem while playing never stops the
% explainer: it is turned into a warning. TAB aborts as everywhere (error 'User:Abort').

played = false;
if ~local_get(sim, 'melodyAfter', true) || ~local_get(sim, 'playSound', true)
    return;
end
if isempty(devices) || ~isstruct(devices) || ~isfield(devices, 'pah') || isempty(devices.pah)
    return;
end
style = upper(char(style));
if ~ismember(style, {'CHANGEPOINT', 'ODDBALL'})
    return;
end

line = 'This is what it sounds like.';
if isfield(sim, 'txt') && isstruct(sim.txt)
    if strcmp(style, 'CHANGEPOINT') && isfield(sim.txt, 'cpSoundsLike') && ~isempty(sim.txt.cpSoundsLike)
        line = char(sim.txt.cpSoundsLike);
    elseif strcmp(style, 'ODDBALL') && isfield(sim.txt, 'obSoundsLike') && ~isempty(sim.txt.obSoundsLike)
        line = char(sim.txt.obSoundsLike);
    end
end

if nargin >= 8 && ~isempty(headline)
    line = char(headline);
end

o = struct();
o.headline = line;
o.narrSize = local_get(sim, 'narrSize', 30);         % same text size and place as the animation's narration
o.wrapChars = local_get(sim, 'wrapChars', 60);
o.preSec = local_get(sim, 'melodyPreSec', min(2.5, local_get(sim, 'phasePauseSec', 2.5)));
o.postSec = local_get(sim, 'melodyPostSec', 1.5);
o.beatSec = local_get(sim, 'melodyBeatSec', 0.30);
if strcmp(style, 'ODDBALL')
    o.eventColor = local_get(sim, 'strayColor', prefs.fdbk.incorrectArc);   % stray keys and the words "stray note" in red
end

win = window.onScreen;
oldSize = Screen('TextSize', win);
oldStyle = Screen('TextStyle', win);
try
    m = sim_melody(style, prefs);
    info = sim_playMelody(window, devices, prefs, layout, m, abortKey, o);
    played = info.played;
catch ME
    Screen('TextSize', win, oldSize);
    Screen('TextStyle', win, oldStyle);
    if strcmp(ME.identifier, 'User:Abort')
        rethrow(ME);
    end
    warning('sim_soundsLike:failed', 'The %s melody could not be played (%s). Continuing without it.', style, ME.message);
    return;
end
Screen('TextSize', win, oldSize);
Screen('TextStyle', win, oldStyle);
end

function v = local_get(s, name, defaultValue)
if isstruct(s) && isfield(s, name) && ~isempty(s.(name))
    v = s.(name);
else
    v = defaultValue;
end
end
