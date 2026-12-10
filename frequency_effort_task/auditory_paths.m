function [paths] = auditory_paths(whichComp, subjectID, sessionNum)
% auditory_paths
% Returns all file-system paths used by the pitch (frequency) + effort task.
% The HRTF / sound-bank paths of the localization task are gone: every note is synthesized at
% start-up (mergedTask_buildToneBank), so no sound files and no HRTF calibration are needed.

if nargin < 1, whichComp = 1; end
if nargin < 2, subjectID = ''; end
if nargin < 3, sessionNum = 1; end

%% Machine-specific base paths
if whichComp == 1
    paths.mainDir         = '/Users/caro/Brown Dropbox/Caroline Mclaughlin/Caro_tasks/handgrip_pupil_integrated/frequency_effort_task';
    paths.matlabUtilities = fullfile(paths.mainDir, 'sharedMatlabUtilities');
else
    % ===== Fill these in on the lab Windows computer =====
    paths.mainDir         = 'C:\Users\mattLab\Documents\CarolinePupil\frequency_effort_task';
    paths.matlabUtilities = fullfile(paths.mainDir, 'sharedMatlabUtilities');
end

%% Task assets
paths.task.subjectData           = fullfile(paths.mainDir, 'behavior_results');
% Dedicated destination for received EyeLink EDF files (one shared folder; the
% EDF filename itself, prefs.edfFullName, encodes subject + session so there are
% no collisions). Created on demand in mergedTask_cleanup.
paths.eyelinkDataDir             = fullfile(paths.mainDir, 'eyelinkData');
paths.task.images.dir            = fullfile(paths.mainDir, 'Images');
% The two full-screen effort-cue images are the only pictures the task uses.
paths.task.images.effortCueLow  = fullfile(paths.task.images.dir, 'low.png');
paths.task.images.effortCueHigh = fullfile(paths.task.images.dir, 'high.png');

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

    paths.subject.id                  = char(subjectID);
    paths.subject.sessionNum          = sessionNum;      % 0 = training run, 1 / 2 = main sessions
    paths.subject.isTraining          = isTraining;
    paths.subject.orderIndex          = orderIdx;
    paths.subject.mainBlockOrder      = local_mainOrders{orderIdx};
    paths.subject.effortSubblockOrder = local_effortOrdersBySession{orderIdx}{sessionForOrder};
    % Provenance: full per-session effort plan for this subject (both sessions).
    paths.subject.effortOrderBothSessions = local_effortOrdersBySession{orderIdx};

    resultsDir = fullfile(paths.task.subjectData, paths.subject.id);
    paths.subject.results.dir = resultsDir;
    % Each run saves to its own file: <id>_grip_training.mat for the training run and
    % <id>_grip_session<N>.mat for the main sessions (same names as the localization task, so the
    % existing loading scripts keep working; the folder is different). The handgrip calibration is
    % done in the training run, so calibrationFile always points to the training file.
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
    paths.subject = struct('id', '', 'sessionNum', 1, ...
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
