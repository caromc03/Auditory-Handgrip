function out = test_pitch_screens(varargin)
% test_pitch_screens
% Stand-alone try-out of the new pitch screens, without EyeLink, BIOPAC, parallel port or subject
% files: opens the task window and the audio device, builds the tone bank, plays the scale, then runs
% a few listen -> reproduce -> feedback -> predict trials on a CHANGEPOINT sequence drawn with the
% real generator. The keyboard is the response keyboard (-2..26 semitones, 57 keys); notes are only
% ever drawn from the presented range (0..24). Use it to judge the key size, the durations and the key step before the full task.
%
%   test_pitch_screens                      6 trials, full screen like the task, feedback on
%   test_pitch_screens('nTrials', 10, 'windowed', true)   in a window instead (fitted to the display)
%   test_pitch_screens('stepSemi', 1)       try whole-semitone keys (25 presented + 2 x 2 outer = 29 keys)
%   test_pitch_screens('keyClickSec', 0.30, 'noteSec', 0.40)
%   test_pitch_screens('subblockType', 'ODDBALL')
%
% TAB aborts. Results print in the Command Window and are returned in `out` (nothing is saved).
% Every option is a prefs value: change it in auditoryTaskprefs.m once you have chosen.

opt = struct('nTrials', 6, 'windowed', false, 'feedback', true, 'predict', true, 'subblockType', 'CHANGEPOINT', ...
    'stepSemi', [], 'noteSec', [], 'keyClickSec', [], 'playScale', true, 'volumeScale', 1.0);
for i = 1:2:numel(varargin)
    opt.(varargin{i}) = varargin{i + 1};
end

thisDir = fileparts(mfilename('fullpath'));
addpath(genpath(thisDir));

%% prefs from a minimal paths struct (no subject folder, no HRTF, no images)
paths = local_fake_paths(thisDir);
prefs = auditoryTaskprefs(paths);
prefs.useHandgrip = false;
prefs.useEyeLink = false;
prefs.useParallelPort = false;
prefs.task.debug = false;
prefs.task.fullScreen = ~opt.windowed;
prefs.audio.debugListDevices = false;
prefs.audio.volumeScale = opt.volumeScale;
if ~isempty(opt.stepSemi)
    prefs.pitch.stepSemi = opt.stepSemi;
    prefs.pitch.stimRangeSemi = [0, round(12 * log2(prefs.pitch.fHiHz / prefs.pitch.fLoHz) / prefs.pitch.stepSemi) * prefs.pitch.stepSemi];
    prefs.pitch.keysSemi = (prefs.pitch.stimRangeSemi(1) - prefs.pitch.responseMarginSemi) : prefs.pitch.stepSemi : (prefs.pitch.stimRangeSemi(2) + prefs.pitch.responseMarginSemi);
    prefs.pitch.nKeys = numel(prefs.pitch.keysSemi);
    prefs.pitch.keysHz = prefs.pitch.fLoHz * 2 .^ (prefs.pitch.keysSemi / 12);
    prefs.pitch.stimKeyIdx = find(prefs.pitch.keysSemi >= prefs.pitch.stimRangeSemi(1) - 1e-9 & prefs.pitch.keysSemi <= prefs.pitch.stimRangeSemi(2) + 1e-9);
end
if opt.windowed
    % A window that fits the display and sits in its centre (the full task uses the whole screen).
    try
        sb = Screen('Rect', max(Screen('Screens')));
    catch
        sb = [0 0 1440 900];
    end
    w = min(1600, sb(3) - sb(1) - 40);
    h = min(900, sb(4) - sb(2) - 80);
    prefs.task.debugRect = round(CenterRect([0 0 w h], sb));
end
if ~isempty(opt.noteSec), prefs.pitch.noteSec = opt.noteSec; end
if ~isempty(opt.keyClickSec), prefs.pitch.keyClickSec = opt.keyClickSec; end

out = struct('trials', table(), 'aborted', false);
window = [];
devices = struct('pah', [], 'toneBank', []);

try
    window = mergedTask_openWindow(prefs);
    abortKey = KbName(prefs.task.abortKeyName);

    % Audio: plain open (the full task does this in mergedTask_initDevices)
    InitializePsychSound(0);
    devices.pah = PsychPortAudio('Open', [], 1, prefs.audio.latencyClass, prefs.audio.sampleRate, prefs.audio.channels);
    st = PsychPortAudio('GetStatus', devices.pah);
    prefs.audio.sampleRate = st.SampleRate;
    devices.toneBank = mergedTask_buildToneBank(prefs);

    % Notes from the real generator
    seq = mergedTask_generateSequence(opt.subblockType, opt.nTrials, prefs, []);

    spec = struct('effortType', 'LOW_EFFORT', 'subblockType', upper(opt.subblockType), 'doFeedback', logical(opt.feedback));

    if opt.playScale
        mergedTask_playScale(window, devices, prefs, abortKey);
    end

    rows = [];
    for t = 1:opt.nTrials
        trialLabel = sprintf('Trial %d of %d', t, opt.nTrials);
        noteKey = seq.soundKeyIdx(t);

        % pre-note fixation (stands in for the cue + squeeze), then the note, then the post-note fixation
        Screen('FillRect', window.onScreen, prefs.task.preCueBaselineBgColor);
        mergedTask_drawFixation(window, window.centerX, window.centerY, prefs.task.fixationSize, prefs.txtColor);
        Screen('Flip', window.onScreen);
        mergedTask_waitOrAbort(1.0, abortKey);
        noteOnset = mergedTask_playKeySound(devices, prefs, noteKey, 'note');
        Screen('FillRect', window.onScreen, prefs.task.baselineBgColor);
        mergedTask_drawFixation(window, window.centerX, window.centerY, prefs.task.fixationSize, prefs.txtColor);
        Screen('Flip', window.onScreen);
        mergedTask_waitOrAbort(prefs.task.postSoundFixationSec, abortKey);

        rep = mergedTask_collectKeyResponse(window, devices, prefs, 'REPRODUCE', spec, trialLabel, abortKey);
        [correctFlag, errSemi] = mergedTask_showKeyFeedback(window, devices, prefs, spec, noteKey, rep.keyIdx, abortKey);

        pred = struct('keyIdx', NaN, 'semi', NaN, 'rt', NaN, 'nKeysPlayed', NaN);
        predErr = NaN;
        if opt.predict && t < opt.nTrials
            pred = mergedTask_collectKeyResponse(window, devices, prefs, 'PREDICT', spec, trialLabel, abortKey);
            predErr = pred.semi - seq.soundSemi(t + 1);
        end

        r = struct('trial', t, 'noteSemi', seq.soundSemi(t), 'noteHz', seq.soundHz(t), 'latentMeanSemi', seq.latentMeanSemi(t), ...
            'event', seq.hazardTrue(t), 'reportSemi', rep.semi, 'errorSemi', errSemi, 'correct', correctFlag, ...
            'rt', rep.rt, 'nKeysPlayed', rep.nKeysPlayed, 'keysPlayed', string(mat2str(rep.keysPlayed)), ...
            'predictSemi', pred.semi, 'predErrorSemi', predErr, 'predRt', pred.rt, 'noteOnset', noteOnset);
        rows = [rows; r]; %#ok<AGROW>

        Screen('FillRect', window.onScreen, prefs.bgColor);
        Screen('Flip', window.onScreen);
        mergedTask_waitOrAbort(0.8, abortKey);
    end
    out.trials = struct2table(rows);
catch ME
    if strcmp(ME.identifier, 'User:Abort')
        out.aborted = true;
        if exist('rows', 'var') && ~isempty(rows)
            out.trials = struct2table(rows);
        end
        fprintf('Aborted.\n');
    else
        local_close(devices, window);
        rethrow(ME);
    end
end
local_close(devices, window);

if ~isempty(out.trials)
    T = out.trials;
    fprintf('\n%-6s %-9s %-9s %-7s %-6s %-6s %-5s %-13s %-9s %-7s\n', 'trial', 'note(st)', 'report', 'error', 'rt(s)', 'keys', 'event', 'predict(st)', 'predErr', 'predRt');
    for i = 1:height(T)
        fprintf('%-6d %-9.1f %-9.1f %-+7.1f %-6.1f %-6d %-5d %-13.1f %-+9.1f %-7.1f\n', T.trial(i), T.noteSemi(i), T.reportSemi(i), ...
            T.errorSemi(i), T.rt(i), T.nKeysPlayed(i), T.event(i), T.predictSemi(i), T.predErrorSemi(i), T.predRt(i));
    end
    ok = isfinite(T.errorSemi);
    if any(ok)
        fprintf('\nmean |error| %.2f semitones, within %g semitone(s) on %d of %d, median rt %.1f s, median keys played %g\n', ...
            mean(abs(T.errorSemi(ok))), prefs.fdbk.semiThresh, sum(T.correct(ok)), sum(ok), median(T.rt(ok)), median(T.nKeysPlayed(ok)));
    end
end
if nargout == 0
    clear out;      % nothing printed as "ans" when called without an output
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
