function info = simulation_blockReminder(window, prefs, devices, blockType, abortKey)
% simulation_blockReminder  Short in-task reminder of ONE passage style, shown right before its main
% block (run_auditoryTask calls it when prefs.simulationBlock = 1).
%
%   blockType = 'CHANGEPOINT' -> re-explains only the "steady passage with sudden shifts" style
%   blockType = 'ODDBALL'     -> re-explains only the "wandering passage with stray notes" style
%   anything else (e.g. 'RANDOM') -> does nothing
%
% What it shows (2026-12-10): one text page naming the style, then the style's demonstration melody
% with the keys lighting up ("This is what it sounds like."; sim_soundsLike). The animation with the
% pointer, dots and bell curve is NOT repeated here: it is shown once, in the full explainer after the
% practice (simulation_auditoryTask). Switches, in auditoryTaskprefs.m:
%   prefs.sim.reminder.showText      = true;   % false = no text page: the melody alone, under the line "Reminder: <style>"
%   prefs.sim.reminder.showAnimation = false;  % true  = also replay the short animation before the melody, as before
%   prefs.sim.reminder.melodyAfter   = true;   % false = no melody (then the animation is shown)
% If the melody cannot be played (no sound), the short animation is shown instead, so the reminder is
% never empty. The short animation's own settings are prefs.sim.reminder.* (sim_defaults(prefs,'reminder')).
%
% Unlike the full explainer it opens NOTHING: it draws into the task's already-open window and
% plays notes through the task's already-open audio device (devices.pah + devices.toneBank).
% TAB aborts exactly as in the task (error 'User:Abort', handled by run_auditoryTask).
%
% info = struct with what was shown and when (GetSecs), for the session record.

info = struct('shown', false, 'blockType', upper(char(blockType)), 'tStart', NaN, 'tEnd', NaN, 'durationSec', NaN);
if ~ismember(info.blockType, {'CHANGEPOINT', 'ODDBALL'})
    return;
end
if nargin < 5 || isempty(abortKey)
    abortKey = KbName(prefs.task.abortKeyName);
end

sim    = sim_defaults(prefs, 'reminder');
layout = mergedTask_getKeyboardLayout(window, prefs);
win    = window.onScreen;

% remember the task's text state; the sim screens change size/style/font
oldSize  = Screen('TextSize',  win);
oldStyle = Screen('TextStyle', win);
oldFont  = Screen('TextFont',  win);

info.tStart = GetSecs();
try
    showText = local_get(sim, 'showText', true);
    showAnim = local_get(sim, 'showAnimation', false);
    if strcmp(info.blockType, 'CHANGEPOINT')
        ttl = sprintf(sim.txt.remTitle, sim.txt.cpDesc);
        body = sim.txt.cpRemBody;
        sub = sim.txt.cpSub;
    else
        ttl = sprintf(sim.txt.remTitle, sim.txt.obDesc);
        body = sim.txt.obRemBody;
        sub = sim.txt.obSub;
    end
    if showText
        sim_textScreen(window, prefs, sim, ttl, body, [], abortKey, sub);
    end
    if showAnim
        local_animation(window, prefs, layout, sim, abortKey, devices, info.blockType);
    end
    headline = '';
    if ~showText && ~showAnim
        headline = ttl;                         % nothing came before the melody: name the style above the keys
    end
    played = sim_soundsLike(window, devices, prefs, layout, sim, info.blockType, abortKey, headline);
    if ~played && ~showAnim
        local_animation(window, prefs, layout, sim, abortKey, devices, info.blockType);   % no melody: the animation instead
    end

    Screen('FillRect', win, prefs.bgColor);
    Screen('Flip', win);
    local_cleanup(win, oldSize, oldStyle, oldFont);
catch ME
    local_cleanup(win, oldSize, oldStyle, oldFont);
    rethrow(ME);
end

info.tEnd        = GetSecs();
info.durationSec = info.tEnd - info.tStart;
info.shown       = true;
end


function local_animation(window, prefs, layout, sim, abortKey, devices, blockType)
% The short animation of one style (the reminder settings of sim_defaults).
if strcmp(blockType, 'CHANGEPOINT')
    sim_changepoint(window, prefs, layout, sim, abortKey, devices);
else
    sim_oddball(window, prefs, layout, sim, abortKey, devices);
end
end

function v = local_get(s, name, defaultValue)
if isstruct(s) && isfield(s, name) && ~isempty(s.(name))
    v = s.(name);
else
    v = defaultValue;
end
end

function local_cleanup(win, oldSize, oldStyle, oldFont)
try, Screen('TextSize',  win, oldSize);  catch, end %#ok<CTCH>
try, Screen('TextStyle', win, oldStyle); catch, end %#ok<CTCH>
try, Screen('TextFont',  win, oldFont);  catch, end %#ok<CTCH>
end
