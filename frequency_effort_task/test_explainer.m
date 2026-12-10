function test_explainer(varargin)
% test_explainer
% Watch the explanation of the two passage styles without doing the practice first. Stand-alone
% try-out: no EyeLink, BIOPAC, parallel port or subject files, nothing is saved.
%
%   test_explainer                           the whole explainer shown after the practice. For each style:
%                                            its text page, its animation, then "This is what it sounds like."
%                                            and its demonstration melody (simulation_auditoryTask)
%   test_explainer('part', 'reminder')       the short reminders shown before each session (simulation_blockReminder)
%   test_explainer('which', 'ODDBALL')       one style only ('CHANGEPOINT' | 'ODDBALL' | 'both')
%   test_explainer('melody', false)          the animations alone, as before
%   test_explainer('windowed', true)         in a window fitted to the display
%
% SPACE moves on from the text pages, TAB aborts.
% The melodies' notes are in simulation_functions/sim_melody.m; the line shown before them and the
% pauses are described in simulation_functions/sim_soundsLike.m.

opt = struct('part', 'full', 'which', 'both', 'melody', true, 'windowed', false, 'volumeScale', 1.0);
if mod(numel(varargin), 2) ~= 0
    error('test_explainer: options come in pairs, e.g. test_explainer(''part'', ''reminder'').');
end
for i = 1:2:numel(varargin)
    if ~isfield(opt, varargin{i})
        error('test_explainer: unknown option ''%s''.', char(varargin{i}));
    end
    opt.(varargin{i}) = varargin{i + 1};
end
switch upper(char(opt.which))
    case 'BOTH'
        styles = {'CHANGEPOINT', 'ODDBALL'};
    case {'CHANGEPOINT', 'ODDBALL'}
        styles = {upper(char(opt.which))};
    otherwise
        error('test_explainer: ''which'' must be ''both'', ''CHANGEPOINT'' or ''ODDBALL''.');
end
part = lower(char(opt.part));
if ~ismember(part, {'full', 'reminder'})
    error('test_explainer: ''part'' must be ''full'' or ''reminder''.');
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
prefs.main.mainBlockOrder = styles;                 % which styles, and in which order
prefs.sim.melodyAfter = logical(opt.melody);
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

if strcmp(part, 'full')
    simulation_auditoryTask(prefs, paths);          % opens and closes its own window and sound
    return;
end

%% the reminders: they draw into an open window and play through an open device, like inside the task
window = [];
devices = struct('pah', [], 'toneBank', []);
try
    window = mergedTask_openWindow(prefs);
    abortKey = KbName(prefs.task.abortKeyName);
    InitializePsychSound(0);
    devices.pah = PsychPortAudio('Open', [], 1, prefs.audio.latencyClass, prefs.audio.sampleRate, prefs.audio.channels);
    st = PsychPortAudio('GetStatus', devices.pah);
    prefs.audio.sampleRate = st.SampleRate;
    devices.toneBank = mergedTask_buildToneBank(prefs);
    for s = 1:numel(styles)
        info = simulation_blockReminder(window, prefs, devices, styles{s}, abortKey);
        fprintf('Reminder %s: %.1f s\n', styles{s}, info.durationSec);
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
