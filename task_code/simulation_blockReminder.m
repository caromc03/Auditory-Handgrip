function info = simulation_blockReminder(window, prefs, devices, blockType, abortKey)
% simulation_blockReminder  Short in-task reminder of ONE statistical environment,
% shown right before its main block (run_auditoryTask calls it when prefs.simulationBlock = 1).
%
%   blockType = 'CHANGEPOINT' -> re-explains only the Changepoint environment
%   blockType = 'ODDBALL'     -> re-explains only the Oddball environment
%   anything else (e.g. 'RANDOM') -> does nothing
%
% It is the SAME text-screen + animation code as the full pre-task explainer
% (simulation_auditoryTask), just with the shorter settings from sim_defaults(prefs,'reminder')
% -- fewer bees, quicker fades, shorter pauses. Tune it via prefs.sim.reminder.* in auditoryTaskprefs.
%
% Unlike the full explainer it opens NOTHING: it draws into the task's already-open window and
% plays sounds through the task's already-open audio device (devices.pah + devices.soundBank).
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
layout = mergedTask_getArcLayout(window, prefs, 'LOCALIZE');
win    = window.onScreen;

% remember the task's text state; the sim screens change size/style/font
oldSize  = Screen('TextSize',  win);
oldStyle = Screen('TextStyle', win);
oldFont  = Screen('TextFont',  win);

tex = struct('hive', [], 'bee', [], 'picnic', []);
info.tStart = GetSecs();
try
    thr = prefs.anim.alphaKeyThresh;
    tex.hive   = Screen('MakeTexture', win, sim_loadSpriteRGBA(prefs.images.hive,   thr));
    tex.bee    = Screen('MakeTexture', win, sim_loadSpriteRGBA(prefs.images.bee,    thr));
    tex.picnic = Screen('MakeTexture', win, sim_loadSpriteRGBA(prefs.images.picnic, thr));

    switch info.blockType
        case 'CHANGEPOINT'
            ttl = sprintf(sim.txt.remTitle, sim.txt.cpDesc);
            sim_textScreen(window, prefs, sim, ttl, sim.txt.cpRemBody, [], abortKey, sim.txt.cpSub);
            sim_changepoint(window, prefs, layout, tex, sim, abortKey, devices);
        case 'ODDBALL'
            ttl = sprintf(sim.txt.remTitle, sim.txt.obDesc);
            sim_textScreen(window, prefs, sim, ttl, sim.txt.obRemBody, [], abortKey, sim.txt.obSub);
            sim_oddball(window, prefs, layout, tex, sim, abortKey, devices);
    end

    % leave a clean background for whatever the task draws next (the block banner)
    Screen('FillRect', win, prefs.bgColor);
    Screen('Flip', win);
    local_cleanup(win, tex, oldSize, oldStyle, oldFont);
catch ME
    local_cleanup(win, tex, oldSize, oldStyle, oldFont);
    rethrow(ME);
end

info.tEnd        = GetSecs();
info.durationSec = info.tEnd - info.tStart;
info.shown       = true;
end


function local_cleanup(win, tex, oldSize, oldStyle, oldFont)
t = [tex.hive, tex.bee, tex.picnic];
if ~isempty(t)
    try, Screen('Close', t); catch, end
end
try, Screen('TextSize',  win, oldSize);  catch, end
try, Screen('TextStyle', win, oldStyle); catch, end
try, Screen('TextFont',  win, oldFont);  catch, end
end
