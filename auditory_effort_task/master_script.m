% Master script -- merged auditory + effort task

% Run order for every subject:
%   sessionNum = 0   TRAINING run: handgrip calibration, instructions, two practice blocks,
%                    then (automatically, right after) the explainer of the two bee environments (simulation_auditoryTask).
%   sessionNum = 1   first main session : short reminder of this session's environment, then the block
%   sessionNum = 2   second main session: short reminder of the other environment, then the block

whichComp  = 1;         % 1 = Mac test, 2 = lab Windows computer

if whichComp == 2
addpath(genpath('C:\Users\mattLab\Documents\CarolinePupil\auditory_effort_task'))
elseif whichComp == 1 
 addpath(genpath('/Users/caro/Brown Dropbox/Caroline Mclaughlin/Caro_tasks/handgrip_pupil_integrated/auditory_effort_task'))   
end

%% 1. Edit subjectID and sessionNum before each run 
subjectID  = 'sub003';  % e.g. 'sub001'
sessionNum = 1;         % 0 = training, 1 = first main session, 2 = second main session

% Set paths and prefs for this subject & run 
paths = auditory_paths(whichComp, subjectID, sessionNum);
prefs = auditoryTaskprefs(paths);

% change for lab computer 
prefs.useHandgrip  = true;  
prefs.useEyeLink  = true;
prefs.useParallelPort = true;
prefs.training.nSoundTrials  = 20;   
prefs.main.nSoundTrialsPerSubblock = 85;

%% 2. Verify calibrated sounds are okay from pre-session, if not repeat (ONLY run once before training)
if sessionNum == 0
playCalibratedHRTF(subjectID, whichComp);
end

%% 3. Print and verify information for this run 
if sessionNum == 0
    fprintf('Subject: %s | TRAINING run | Order %d | Practice effort order: %s\n', ...
        subjectID, paths.subject.orderIndex, strjoin(paths.subject.effortSubblockOrder, '->'));
else
    fprintf('Subject: %s | Session: %d | Order %d | This session block: %s | Effort order: %s\n', ...
        subjectID, sessionNum, paths.subject.orderIndex, ...
        paths.subject.mainBlockOrder{min(max(sessionNum,1),numel(paths.subject.mainBlockOrder))}, ...
        strjoin(paths.subject.effortSubblockOrder, '->'));
end

%% 4. Set up biopac 
%  SetupBiopac(1,20);
%  StartAcquisitionNoDaemon();
% biopac settings: gain= 1,000Hz, 10HzLP on , LP 300 HZ(not usually needed for handgrip), DC 
channel= 1; 
sampleRateMs = 10; 
SetupBiopacGripTask50Hz(channel, sampleRateMs)

%% 5. Run Task 
% run both lines together for enviornment explanation after training
data = run_auditoryTask(paths, prefs);
if sessionNum == 0 && ~(isfield(data, 'aborted') && data.aborted)
        simulation_auditoryTask(prefs, paths);
end
