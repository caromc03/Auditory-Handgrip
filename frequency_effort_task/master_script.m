% Master script -- pitch (frequency) + effort task: the pianist-duet version of the merged auditory + effort task

% Run order for every subject:
%   sessionNum = 0   TRAINING run: handgrip calibration, instructions, two practice blocks (reproduce only, the last 5
%                    trials of block 2 also predict), then (automatically, right after) the explainer of the two
%                    passage styles (simulation_auditoryTask).
%   sessionNum = 1   first main session : short reminder of this session's style, then the block
%   sessionNum = 2   second main session: short reminder of the other style, then the block
% No sound files and no HRTF calibration: every note is synthesized at start-up (mergedTask_buildToneBank).



whichComp  = 1;         % 1 = Mac test, 2 = lab Windows computer

if whichComp == 2
addpath(genpath('C:\Users\mattLab\Documents\CarolinePupil\frequency_effort_task'))
elseif whichComp == 1 
 addpath(genpath('/Users/caro/Brown Dropbox/Caroline Mclaughlin/Caro_tasks/handgrip_pupil_integrated/frequency_effort_task'))   
end

%% 1. Edit subjectID and sessionNum before each run 
subjectID  = 'sub002';  % e.g. 'sub001'
sessionNum = 2;         % 0 = training, 1 = first main session, 2 = second main session

% Set paths and prefs for this subject & run 
paths = auditory_paths(whichComp, subjectID, sessionNum);
prefs = auditoryTaskprefs(paths);

% change for lab computer 
prefs.useHandgrip  = false;  
prefs.useEyeLink  = false;
prefs.useParallelPort = false;
% prefs.training.nSoundTrials is derived in auditoryTaskprefs.m (stratifiedSlices x perSlice = 20 per practice block).
prefs.main.nSoundTrialsPerSubblock    = 55;   % 55 real task, per main subblock (2 per session)
prefs.main.nFeedbackTrialsPerSubblock = 5;    % feedback trials per main subblock


%% 2. Print and verify information for this run 
if sessionNum == 0
    fprintf('Subject: %s | TRAINING run | Order %d | Practice effort order: %s\n', ...
        subjectID, paths.subject.orderIndex, strjoin(paths.subject.effortSubblockOrder, '->'));
else
    fprintf('Subject: %s | Session: %d | Order %d | This session block: %s | Effort order: %s\n', ...
        subjectID, sessionNum, paths.subject.orderIndex, ...
        paths.subject.mainBlockOrder{min(max(sessionNum,1),numel(paths.subject.mainBlockOrder))}, ...
        strjoin(paths.subject.effortSubblockOrder, '->'));
end

%% 3. Set up biopac 
%  SetupBiopac(1,20);
%  StartAcquisitionNoDaemon();
% biopac settings: gain= 1,000Hz, 10HzLP on , LP 300 HZ(not usually needed for handgrip), DC 
channel= 1; 
sampleRateMs = 10; 
SetupBiopacGripTask50Hz(channel, sampleRateMs)

%% 4. Run Task 
% run both lines together for enviornment explanation after training
data = run_auditoryTask(paths, prefs);
if sessionNum == 0 && ~(isfield(data, 'aborted') && data.aborted)
        simulation_auditoryTask(prefs, paths);
end
