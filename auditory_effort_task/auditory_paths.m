function [paths] = auditory_paths(whichComp, subjectID, sessionNum)
% auditory_paths
% Returns all file-system paths used by the merged auditory + effort task.

if nargin < 1, whichComp = 1; end
if nargin < 2, subjectID = ''; end
if nargin < 3, sessionNum = 1; end

%% Machine-specific base paths
if whichComp == 1
    paths.mainDir         = '/Users/caro/Brown Dropbox/Caroline Mclaughlin/Caro_tasks/handgrip_pupil_integrated/auditory_effort_task';
    paths.matlabUtilities = fullfile(paths.mainDir, 'sharedMatlabUtilities');
    paths.hrtfCalibrationDir        = fullfile(paths.mainDir, 'sound calibration'); 
    paths.sounds.calibrationDataDir = fullfile(paths.hrtfCalibrationDir, 'calibration_results'); 
    paths.sounds.sonicomFrontRoot   = fullfile(paths.hrtfCalibrationDir, 'HRTF files'); 
else
    % ===== Fill these in on the lab Windows computer =====
    paths.mainDir         = 'C:\Users\mattLab\Documents\CarolinePupil\auditory_effort_task';
    paths.matlabUtilities = fullfile(paths.mainDir, 'sharedMatlabUtilities');
    paths.hrtfCalibrationDir        = fullfile(paths.mainDir, 'sound calibration'); 
    paths.sounds.calibrationDataDir = fullfile(paths.hrtfCalibrationDir, 'calibration_results'); 
    paths.sounds.sonicomFrontRoot   = fullfile(paths.hrtfCalibrationDir, 'HRTF files'); 
end

%% Task assets
paths.task.subjectData           = fullfile(paths.mainDir, 'behavior_results');
% Dedicated destination for received EyeLink EDF files (one shared folder; the
% EDF filename itself, prefs.edfFullName, encodes subject + session so there are
% no collisions). Created on demand in mergedTask_cleanup.
paths.eyelinkDataDir             = fullfile(paths.mainDir, 'eyelinkData');
paths.task.images.dir            = fullfile(paths.mainDir, 'Images');
paths.task.images.head           = fullfile(paths.task.images.dir, 'head.png');
paths.task.images.restImg        = fullfile(paths.task.images.dir, 'rest.png');
paths.task.images.squeezeImglow  = fullfile(paths.task.images.dir, 'squeezeLow.png');
paths.task.images.squeezeImghigh = fullfile(paths.task.images.dir, 'squeezeHigh.png');
% Dedicated full-screen effort-cue images. Edit filenames here if your files differ.
paths.task.images.effortCueLow  = fullfile(paths.task.images.dir, 'low.png');
paths.task.images.effortCueHigh = fullfile(paths.task.images.dir, 'high.png');
% Animated/gamified theme sprites (bee & picnic variant). Hive is reserved for the
% later changepoint/oddball simulation and is not drawn in the task itself.
paths.task.images.picnic  = fullfile(paths.task.images.dir, 'picnic.png');
paths.task.images.bee     = fullfile(paths.task.images.dir, 'bee.png');
paths.task.images.swatter = fullfile(paths.task.images.dir, 'swatter.png');
paths.task.images.hive    = fullfile(paths.task.images.dir, 'hive.png');

%% Counterbalancing table (8 orders = 2 block-orders x 2 session-1 effort x 2 session-2 effort)
% local_mainOrders{orderIdx}             = {session1Block, session2Block}
% local_effortOrdersBySession{orderIdx}  = {session1EffortOrder, session2EffortOrder}
% Each effort order is itself a 2-cell {firstSubblock, secondSubblock}.
local_LH = {'LOW_EFFORT','HIGH_EFFORT'};
local_HL = {'HIGH_EFFORT','LOW_EFFORT'};
local_mainOrders = {
    {'CHANGEPOINT','ODDBALL'}, ...   % 1
    {'CHANGEPOINT','ODDBALL'}, ...   % 2
    {'CHANGEPOINT','ODDBALL'}, ...   % 3
    {'CHANGEPOINT','ODDBALL'}, ...   % 4
    {'ODDBALL','CHANGEPOINT'}, ...   % 5
    {'ODDBALL','CHANGEPOINT'}, ...   % 6
    {'ODDBALL','CHANGEPOINT'}, ...   % 7
    {'ODDBALL','CHANGEPOINT'}  ...   % 8
};
local_effortOrdersBySession = {
    {local_LH, local_LH}, ...   % 1
    {local_LH, local_HL}, ...   % 2
    {local_HL, local_LH}, ...   % 3
    {local_HL, local_HL}, ...   % 4
    {local_LH, local_LH}, ...   % 5
    {local_LH, local_HL}, ...   % 6
    {local_HL, local_LH}, ...   % 7
    {local_HL, local_HL}  ...   % 8
};

%% Subject-specific paths
if ~isempty(subjectID)
    % Fail early with a clear message if the machine's sound paths were never filled in
    % (e.g. running whichComp==2 on the lab Windows box before editing the paths above).
    if isempty(paths.sounds.calibrationDataDir) || isempty(paths.sounds.sonicomFrontRoot)
        error(['auditory_paths: sound paths are empty for whichComp=%d. ' ...
               'Fill in paths.sounds.calibrationDataDir and paths.sounds.sonicomFrontRoot ' ...
               'for this machine before requesting a subject.'], whichComp);
    end
    % Parse subject number for counterbalancing (e.g. 'sub003' -> 3)
    numStr = regexprep(char(subjectID), '\D', '');
    if isempty(numStr)
        subNum = 1;
        warning('auditory_paths: could not parse subject number from "%s"; using order 1.', subjectID);
    else
        subNum = str2double(numStr);
    end
    orderIdx = mod(subNum - 1, 8) + 1;

    % sessionNum 0 = the TRAINING run (calibration + practice blocks, no main block). Its
    % practice effort order follows the session-1 effort order. Otherwise clamp to the
    % two-session design for indexing the per-session effort order.
    isTraining = (sessionNum == 0);
    sessionForOrder = sessionNum;
    if isTraining
        sessionForOrder = 1;
    elseif sessionForOrder < 1 || sessionForOrder > 2
        warning('auditory_paths: sessionNum %g out of range (expected 1 or 2); clamping for counterbalancing.', sessionNum);
        sessionForOrder = min(max(round(sessionForOrder), 1), 2);
    end

    % Auto-load selectedHRTF from HRTF calibration result. Missing/incomplete
    % calibration data only warns (not errors) so callers that don't need sound
    % playback (e.g. just reading subject/session bookkeeping) can still proceed.
    calibResultFile = fullfile(paths.sounds.calibrationDataDir, ...
        sprintf('%s_sonicom_calibration_result.mat', subjectID));
    selectedHRTF = '';
    if exist(calibResultFile, 'file') ~= 2
        warning('auditory_paths:missingCalibration', ...
            ['HRTF calibration result not found: %s\n' ...
             'Run HRTF calibration first. Continuing without selectedHRTF/sounds.'], calibResultFile);
    else
        S = load(calibResultFile, 'result');
        if ~isfield(S, 'result') || ~isfield(S.result, 'selectedHRTF') || isempty(S.result.selectedHRTF)
            warning('auditory_paths:missingSelectedHRTF', ...
                'No selectedHRTF in calibration result: %s. Continuing without selectedHRTF/sounds.', calibResultFile);
        else
            selectedHRTF = char(S.result.selectedHRTF);
        end
    end

    paths.subject.id                  = char(subjectID);
    paths.subject.selectedHRTF        = selectedHRTF;
    paths.subject.sessionNum          = sessionNum;      % 0 = training run, 1 / 2 = main sessions
    paths.subject.isTraining          = isTraining;
    paths.subject.orderIndex          = orderIdx;
    paths.subject.mainBlockOrder      = local_mainOrders{orderIdx};
    paths.subject.effortSubblockOrder = local_effortOrdersBySession{orderIdx}{sessionForOrder};
    % Provenance: full per-session effort plan for this subject (both sessions).
    paths.subject.effortOrderBothSessions = local_effortOrdersBySession{orderIdx};

    % Resolve WAV folder for this subject's selected HRTF (only if calibration succeeded).
    paths.subject.sounds = '';
    if ~isempty(selectedHRTF)
        candidate = fullfile(paths.sounds.sonicomFrontRoot, selectedHRTF, 'pulses_5x50ms');
        if exist(candidate, 'dir') && ~isempty(dir(fullfile(candidate, '*.wav')))
            paths.subject.sounds = candidate;
        else
            warning('auditory_paths:missingHRTFWavs', ...
                'Could not find HRTF wav files for selectedHRTF=%s.\nExpected: %s', selectedHRTF, candidate);
        end
    end

    resultsDir = fullfile(paths.task.subjectData, paths.subject.id);
    paths.subject.results.dir = resultsDir;
    % Each run saves to its own file: <id>_grip_training.mat for the training run and
    % <id>_grip_session<N>.mat for the main sessions. The handgrip calibration is done in
    % the training run, so calibrationFile always points to the training file.
    if isTraining
        runTag = 'training';
    else
        runTag = sprintf('session%d', sessionNum);
    end
    paths.subject.runTag = runTag;
    paths.subject.results.sessionFile = fullfile(resultsDir, ...
        sprintf('%s_grip_%s.mat', paths.subject.id, runTag));
    paths.subject.results.logFile     = fullfile(resultsDir, ...
        sprintf('%s_grip_%s.log', paths.subject.id, runTag));
    paths.subject.calibrationFile     = fullfile(resultsDir, ...
        sprintf('%s_grip_training.mat', paths.subject.id));
else
    paths.subject = struct('id', '', 'selectedHRTF', '', 'sounds', '', 'sessionNum', 1, ...
        'isTraining', false, 'runTag', 'session1', 'orderIndex', 1, ...
        'mainBlockOrder',      {{'CHANGEPOINT','ODDBALL'}}, ...
        'effortSubblockOrder', {{'LOW_EFFORT','HIGH_EFFORT'}}, ...
        'effortOrderBothSessions', {{{'LOW_EFFORT','HIGH_EFFORT'}, {'LOW_EFFORT','HIGH_EFFORT'}}}, ...
        'calibrationFile', '', ...
        'results', struct('dir', '', 'sessionFile', '', 'logFile', ''));
end

if ~isempty(paths.mainDir) && exist(paths.mainDir, 'dir')
    addpath(genpath(paths.mainDir));
end
if ~isempty(paths.matlabUtilities) && exist(paths.matlabUtilities, 'dir')
    addpath(genpath(paths.matlabUtilities));
end
end
