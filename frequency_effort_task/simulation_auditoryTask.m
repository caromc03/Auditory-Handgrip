function simulation_auditoryTask(prefs, paths)
% simulation_auditoryTask  Pre-task explainer for the two passage styles (Changepoint and Oddball),
% drawn on the task's own keyboard with the task's own notes. Run once, right after the practice
% blocks of the training run (master_script), in its own window.
% Each style: its text page, its animation (sim_changepoint / sim_oddball), then "This is what it sounds
% like." with the fixed demonstration melody of that style (sim_soundsLike; prefs.sim.melodyAfter = false
% leaves the melody out).

if nargin < 1 || isempty(prefs)
    error('simulation_auditoryTask:prefs', 'Pass the prefs struct built by auditoryTaskprefs.');
end
if nargin < 2, paths = []; end

sim = sim_defaults(prefs, 'full');   % shared with simulation_blockReminder (simulation_functions/sim_defaults.m)

% Psychtoolbox must be on the path
if ~exist('Screen', 'file')
    error('simulation_auditoryTask:noPTB', ['Psychtoolbox is not on the MATLAB path ' ...
        '(the function Screen was not found). Add Psychtoolbox to the path -- e.g. run ' ...
        'SetupPsychtoolbox, or addpath(genpath(PsychtoolboxRoot)) -- or run this from the ' ...
        'same session in which run_auditoryTask works, then call simulation_auditoryTask again.']);
end

Screen('Preference', 'VisualDebugLevel', 1);
window  = [];
devices = [];
try
    window = mergedTask_openWindow(prefs);
    HideCursor(window.onScreen);
    ListenChar(2);   % keep keystrokes (incl. the final SPACE) out of the MATLAB editor

    layout   = mergedTask_getKeyboardLayout(window, prefs);
    abortKey = KbName(prefs.task.abortKeyName);

    % --- audio (optional; reuses the task's device + tone bank) -------------
    if sim.playSound
        local_loadingScreen(window, prefs, sim, 'Preparing the keyboard...');
        [devices, prefs] = local_initAudio(paths, prefs, window);
    end

    % ===== Screen 1 : the rehearsal ==========================================
    sim_textScreen(window, prefs, sim, sim.txt.s1title, sim.txt.s1body, [], abortKey, '');

    % ===== Screen 2 : two styles -> two main sessions =========================
    sim_textScreen(window, prefs, sim, sim.txt.s2title, sim.txt.s2body, [], abortKey, '');

    % ===== Styles, in the participant's real session order ====================
    order = {'CHANGEPOINT', 'ODDBALL'};
    if isfield(prefs, 'main') && isfield(prefs.main, 'mainBlockOrder') && ~isempty(prefs.main.mainBlockOrder)
        order = cellstr(upper(string(prefs.main.mainBlockOrder)));
    end

    for k = 1:numel(order)
        switch order{k}
            case 'CHANGEPOINT'
                ttl = sprintf('Style %d: %s', k, sim.txt.cpDesc);
                sim_textScreen(window, prefs, sim, ttl, sim.txt.cpBody, [], abortKey, sim.txt.cpSub);
                sim_changepoint(window, prefs, layout, sim, abortKey, devices);
                sim_soundsLike(window, devices, prefs, layout, sim, 'CHANGEPOINT', abortKey);   % "This is what it sounds like." + the fixed melody
            case 'ODDBALL'
                ttl = sprintf('Style %d: %s', k, sim.txt.obDesc);
                sim_textScreen(window, prefs, sim, ttl, sim.txt.obBody, [], abortKey, sim.txt.obSub);
                sim_oddball(window, prefs, layout, sim, abortKey, devices);
                sim_soundsLike(window, devices, prefs, layout, sim, 'ODDBALL', abortKey);
            otherwise
                warning('simulation_auditoryTask:order', 'Unknown block type "%s" in mainBlockOrder; skipping.', order{k});
        end
    end

    % ===== Final screen =====================================================
    sim_textScreen(window, prefs, sim, sim.txt.s7title, sim.txt.s7body, [], abortKey, '');

    local_closeAudio(devices);
    ListenChar(0);
    ShowCursor;
    Screen('CloseAll');

catch ME
    local_closeAudio(devices);
    try, ListenChar(0); catch, end %#ok<CTCH>
    try, ShowCursor; catch, end %#ok<CTCH>
    sca;
    if strcmp(ME.identifier, 'User:Abort')
        fprintf('[simulation] Aborted by user.\n');
        return;
    end
    rethrow(ME);
end
end


% ========================================================================
function [devices, prefs] = local_initAudio(paths, prefs, window)
% Initialise ONLY audio + tone bank by reusing mergedTask_initDevices with the parallel-port /
% EyeLink / BIOPAC flags forced off. Fails soft: on any error the explainer just runs without sound.
devices = [];
try
    pa = prefs;
    pa.useParallelPort = false;
    pa.useEyeLink      = false;
    pa.useHandgrip     = false;
    pa.doEyelinkCal    = false;
    [devices, pa] = mergedTask_initDevices(paths, pa, window);
    if isfield(pa, 'audio'), prefs.audio = pa.audio; end   % carry resolved audio settings
catch ME
    warning('simulation_auditoryTask:audioInit', 'Could not start audio (%s). Running the explainer silently.', ME.message);
    devices = [];
end
end

function local_closeAudio(devices)
if ~isempty(devices) && isstruct(devices) && isfield(devices, 'pah') && ~isempty(devices.pah)
    try, PsychPortAudio('Stop', devices.pah); catch, end %#ok<CTCH>
    try, PsychPortAudio('Close', devices.pah); catch, end %#ok<CTCH>
end
end

function local_loadingScreen(window, prefs, sim, msg)
win = window.onScreen;
Screen('FillRect', win, prefs.bgColor);
oldSz = Screen('TextSize', win, sim.bodySize);
DrawFormattedText(win, msg, 'center', 'center', prefs.txtColor);
Screen('TextSize', win, oldSz);
Screen('Flip', win);
end
