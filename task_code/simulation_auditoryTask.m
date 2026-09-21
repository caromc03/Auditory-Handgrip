function simulation_auditoryTask(prefs, paths)
% simulation_auditoryTask  Pre-task explainer for the two statistical
% environments (Changepoint and Oddball) the listener will face.
%
% Standalone teaching animation. Run ONCE, on its own, before the main task.
% It opens its own window and does NO recording / triggers / eyelink. If `paths`
% is supplied it also plays the participant's spatialised stimulus at each bee's
% angle (reusing the task's audio path); without `paths`, or if audio can't
% start, it runs silently.
%
%   USAGE (from master_script, after prefs + paths are built):
%       simulation_auditoryTask(prefs, paths);
%
% The two environments are shown in the SAME order the participant will meet
% them in the main task (prefs.main.mainBlockOrder), and each is labelled with
% its technical name -- (Changepoint) / (Oddball) -- under the title.
%
% Tunables + wording live in simulation_functions/sim_defaults.m; override any via prefs.sim.
% (The short in-task reminder, simulation_blockReminder, uses the same file.)
% NOTE: matches the task's PTB patterns but is NOT run on a display here.

if nargin < 1 || isempty(prefs)
    error('simulation_auditoryTask:prefs', 'Pass the prefs struct built by auditoryTaskprefs.');
end
if nargin < 2, paths = []; end

sim = sim_defaults(prefs, 'full');   % shared with simulation_blockReminder (simulation_functions/sim_defaults.m)

% Psychtoolbox must be on the path (Screen is PTB's core MEX function).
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
    Screen('BlendFunction', window.onScreen, 'GL_SRC_ALPHA', 'GL_ONE_MINUS_SRC_ALPHA');

    layout   = mergedTask_getArcLayout(window, prefs, 'LOCALIZE');
    abortKey = KbName(prefs.task.abortKeyName);

    % --- sprites (RGBA; same look as the task) ------------------------------
    tex.hive   = Screen('MakeTexture', window.onScreen, sim_loadSpriteRGBA(prefs.images.hive,   prefs.anim.alphaKeyThresh));
    tex.bee    = Screen('MakeTexture', window.onScreen, sim_loadSpriteRGBA(prefs.images.bee,    prefs.anim.alphaKeyThresh));
    tex.picnic = Screen('MakeTexture', window.onScreen, sim_loadSpriteRGBA(prefs.images.picnic, prefs.anim.alphaKeyThresh));

    % --- audio (optional; reuses the task's device + sound bank) ------------
    if sim.playSound
        if isempty(paths)
            warning('simulation_auditoryTask:noPaths', ['playSound is on but `paths` was not ' ...
                'passed, so there is no sound bank to play. Call simulation_auditoryTask(prefs, paths). ' ...
                'Running silently.']);
        else
            local_loadingScreen(window, prefs, sim, 'Loading sounds...');
            [devices, prefs] = local_initAudio(paths, prefs, window);
        end
    end

    % ===== Screen 1 : picnic context (+ hive image) =========================
    sim_textScreen(window, prefs, sim, sim.txt.s1title, sim.txt.s1body, tex.hive, abortKey, '', sim.introHiveSize);

    % ===== Screen 2 : two behaviours -> two main sessions (+ bee image) =====
    sim_textScreen(window, prefs, sim, sim.txt.s2title, sim.txt.s2body, tex.bee, abortKey, '', sim.introBeeSize);

    % ===== Environments, in the participant's real session order ============
    order = {'CHANGEPOINT', 'ODDBALL'};
    if isfield(prefs, 'main') && isfield(prefs.main, 'mainBlockOrder') && ~isempty(prefs.main.mainBlockOrder)
        order = cellstr(upper(string(prefs.main.mainBlockOrder)));
    end

    for k = 1:numel(order)
        switch order{k}
            case 'CHANGEPOINT'
                ttl = sprintf('Environment %d: %s', k, sim.txt.cpDesc);
                sim_textScreen(window, prefs, sim, ttl, sim.txt.cpBody, [], abortKey, sim.txt.cpSub);
                sim_changepoint(window, prefs, layout, tex, sim, abortKey, devices);
            case 'ODDBALL'
                ttl = sprintf('Environment %d: %s', k, sim.txt.obDesc);
                sim_textScreen(window, prefs, sim, ttl, sim.txt.obBody, [], abortKey, sim.txt.obSub);
                sim_oddball(window, prefs, layout, tex, sim, abortKey, devices);
            otherwise
                warning('simulation_auditoryTask:order', 'Unknown block type "%s" in mainBlockOrder; skipping.', order{k});
        end
    end

    % ===== Final screen =====================================================
    sim_textScreen(window, prefs, sim, sim.txt.s7title, sim.txt.s7body, [], abortKey, '');

    local_closeAudio(devices);
    ListenChar(0);
    Screen('Close', [tex.hive tex.bee tex.picnic]);
    ShowCursor;
    Screen('CloseAll');

catch ME
    local_closeAudio(devices);
    try, ListenChar(0); end %#ok<TRYNC>
    try, ShowCursor; end %#ok<TRYNC>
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
% Initialise ONLY audio + sound bank by reusing mergedTask_initDevices with the
% parallel-port / EyeLink / BIOPAC flags forced off. Fails soft: on any error
% the explainer just runs without sound.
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
    warning('simulation_auditoryTask:audioInit', ['Could not start audio (%s). ' ...
        'Running the explainer silently. (Has the participant''s HRTF been assigned, so ' ...
        'paths.subject.sounds points at a folder of wavs?)'], ME.message);
    devices = [];
end
end

function local_closeAudio(devices)
if ~isempty(devices) && isstruct(devices) && isfield(devices, 'pah') && ~isempty(devices.pah)
    try, PsychPortAudio('Stop', devices.pah); end %#ok<TRYNC>
    try, PsychPortAudio('Close', devices.pah); end %#ok<TRYNC>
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


