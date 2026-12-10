function test_melody_demo(varargin)
% test_melody_demo
% Listen to the two FIXED demonstration melodies (simulation_functions/sim_melody.m): one tune per
% passage style, the same notes every time, written to sound like music while following the task's
% rules. Stand-alone try-out: no EyeLink, BIOPAC, parallel port or subject files, nothing is saved.
% (test_passage_demo plays RANDOM passages from the real generator instead; those do not sound like
% tunes because the notes fall on any key, half semitones included.)
%
%   test_melody_demo                              both melodies, changepoint then oddball
%   test_melody_demo('which', 'ODDBALL')          one of them ('CHANGEPOINT' | 'ODDBALL' | 'both')
%   test_melody_demo('beatSec', 0.36)             slower (default 0.30 s per short note)
%   test_melody_demo('envelope', 'flat')          the task's own steady tone instead of the piano-like 'pluck'
%   test_melody_demo('showLabels', false)         no "passage shifts" / "stray note" words
%   test_melody_demo('showCenter', true)          pointer at the hidden center
%   test_melody_demo('windowed', true)            in a window fitted to the display
%
% After each melody: SPACE = go on, R = hear it again. TAB aborts.
% To change the notes themselves, edit simulation_functions/sim_melody.m (or set prefs.sim.melody).

opt = struct('which', 'both', 'beatSec', [], 'sustainFrac', [], 'envelope', '', 'decaySec', [], ...
    'showLabels', [], 'showCenter', [], 'windowed', false, 'volumeScale', 1.0);
for i = 1:2:numel(varargin)
    if ~isfield(opt, varargin{i})
        error('test_melody_demo: unknown option ''%s''.', char(varargin{i}));
    end
    opt.(varargin{i}) = varargin{i + 1};
end
switch upper(char(opt.which))
    case 'BOTH'
        styles = {'CHANGEPOINT', 'ODDBALL'};
    case {'CHANGEPOINT', 'ODDBALL'}
        styles = {upper(char(opt.which))};
    otherwise
        error('test_melody_demo: ''which'' must be ''both'', ''CHANGEPOINT'' or ''ODDBALL''.');
end
% Only the options that were given are passed on; sim_playMelody keeps its own defaults for the rest.
playOpts = struct();
passOn = {'beatSec', 'sustainFrac', 'envelope', 'decaySec', 'showLabels', 'showCenter'};
for i = 1:numel(passOn)
    if ~isempty(opt.(passOn{i}))
        playOpts.(passOn{i}) = opt.(passOn{i});
    end
end

thisDir = fileparts(mfilename('fullpath'));
addpath(genpath(thisDir));

%% prefs from a minimal paths struct (no subject folder, no images)
paths = local_fake_paths(thisDir);
prefs = auditoryTaskprefs(paths);
prefs.useHandgrip = false;
prefs.useEyeLink = false;
prefs.useParallelPort = false;
prefs.task.debug = false;
prefs.task.fullScreen = ~opt.windowed;
prefs.audio.debugListDevices = false;
prefs.audio.volumeScale = opt.volumeScale;
if opt.windowed
    try
        sb = Screen('Rect', max(Screen('Screens')));
    catch
        sb = [0 0 1440 900];
    end
    w = min(1600, sb(3) - sb(1) - 40);
    h = min(900, sb(4) - sb(2) - 80);
    prefs.task.debugRect = round(CenterRect([0 0 w h], sb));
end

window = [];
devices = struct('pah', []);
try
    window = mergedTask_openWindow(prefs);
    abortKey = KbName(prefs.task.abortKeyName);
    keyReplay = KbName('r');
    keySpace = unique([KbName('SPACE') KbName('space')]);

    % Audio: plain open (the full task does this in mergedTask_initDevices). No tone bank is needed.
    InitializePsychSound(0);
    devices.pah = PsychPortAudio('Open', [], 1, prefs.audio.latencyClass, prefs.audio.sampleRate, prefs.audio.channels);
    stA = PsychPortAudio('GetStatus', devices.pah);
    prefs.audio.sampleRate = stA.SampleRate;
    layout = mergedTask_getKeyboardLayout(window, prefs);

    for s = 1:numel(styles)
        m = sim_melody(styles{s}, prefs);
        local_print(m);
        local_text_screen(window, prefs, sprintf('%s\n\nPress SPACE to listen.', m.title));
        mergedTask_waitForSpace(prefs, abortKey, 0.3);
        while true
            thisOpts = playOpts;
            if strcmp(m.style, 'ODDBALL')
                thisOpts.eventColor = prefs.fdbk.incorrectArc;   % stray keys in red, as in the explainer
            end
            sim_playMelody(window, devices, prefs, layout, m, abortKey, thisOpts);
            local_text_screen(window, prefs, sprintf('%s\n\nSPACE = continue\nR = hear it again', m.title));
            if strcmp(local_wait_choice(abortKey, keySpace, keyReplay), 'next')
                break;
            end
        end
    end
catch ME
    if strcmp(ME.identifier, 'User:Abort')
        fprintf('Aborted.\n');
    else
        local_close(devices, window);
        rethrow(ME);
    end
end
local_close(devices, window);
end


%% ======================================================================
function local_print(m)
% The melody in the Command Window: note, hidden center, length, event.
n = numel(m.semi);
fprintf('\n%s (%s): %d notes, %d events\n', m.title, m.style, n, sum(m.isEvent));
fprintf('  %-5s %-10s %-9s %-11s %-6s %s\n', 'note', 'pitch(st)', 'Hz', 'center(st)', 'beats', 'event');
for i = 1:n
    lbl = '';
    if m.isEvent(i)
        lbl = upper(m.eventLabel);
    end
    fprintf('  %-5d %-10g %-9.1f %-11g %-6g %s\n', i, m.semi(i), m.hz(i), m.centerSemi(i), m.beats(i), lbl);
end
end

function local_text_screen(window, prefs, txt)
Screen('FillRect', window.onScreen, prefs.bgColor);
Screen('TextStyle', window.onScreen, 0);
Screen('TextFont', window.onScreen, prefs.instructions.textFont);
Screen('TextSize', window.onScreen, prefs.instructions.textSize);
DrawFormattedText(window.onScreen, txt, 'center', 'center', prefs.txtColor, 60, [], [], 1.5);
Screen('Flip', window.onScreen);
end

function choice = local_wait_choice(abortKey, keySpace, keyReplay)
% Wait for all keys up, then for SPACE (next) or R (replay); TAB aborts.
while KbCheck(-1)
    WaitSecs('YieldSecs', 0.01);
end
choice = '';
while isempty(choice)
    [kd, ~, kc] = KbCheck(-1);
    if kd
        if kc(abortKey)
            error('User:Abort', 'Aborted by user.');
        elseif any(kc(keySpace))
            choice = 'next';
        elseif kc(keyReplay)
            choice = 'replay';
        end
    end
    WaitSecs('YieldSecs', 0.005);
end
while KbCheck(-1)
    WaitSecs('YieldSecs', 0.01);
end
end

function local_close(devices, window)
try
    if ~isempty(devices.pah)
        PsychPortAudio('Stop', devices.pah, 0, 0);
        PsychPortAudio('Close', devices.pah);
    end
catch
end
try
    if ~isempty(window)
        ShowCursor();
    end
catch
end
try
    sca;
catch
end
end

function paths = local_fake_paths(thisDir)
% The fields auditoryTaskprefs reads; nothing is loaded from them here.
paths = struct();
paths.mainDir = thisDir;
paths.subject = struct('id', 'test', 'sessionNum', 0, 'isTraining', true, ...
    'runTag', 'training', 'orderIndex', 1, 'mainBlockOrder', {{'CHANGEPOINT', 'ODDBALL'}}, ...
    'effortSubblockOrder', {{'LOW_EFFORT', 'HIGH_EFFORT'}}, ...
    'effortOrderBothSessions', {{{'LOW_EFFORT', 'HIGH_EFFORT'}, {'LOW_EFFORT', 'HIGH_EFFORT'}}}, ...
    'calibrationFile', '', 'results', struct('dir', '', 'sessionFile', '', 'logFile', ''));
imgs = {'dir', 'effortCueLow', 'effortCueHigh'};
for i = 1:numel(imgs)
    paths.task.images.(imgs{i}) = '';
end
end
