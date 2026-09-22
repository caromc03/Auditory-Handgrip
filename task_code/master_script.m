% Master script -- merged auditory + effort task

% Run order for every subject:
%   sessionNum = 0   TRAINING run: handgrip calibration, instructions, two practice blocks,
%                    then (automatically, right after) the explainer of the two bee environments (simulation_auditoryTask).
%   sessionNum = 1   first main session : short reminder of this session's environment, then the block
%   sessionNum = 2   second main session: short reminder of the other environment, then the block

whichComp  = 1;         % 1 = Mac test machine, 2 = lab Windows computer

%% Edit subjectID and sessionNum before each run 
subjectID  = 'sub001';  % e.g. 'sub001'
sessionNum = 1;         % 0 = training, 1 = first main session, 2 = second main session

% Set paths and prefs for this subject & run 
paths = auditory_paths(whichComp, subjectID, sessionNum);
prefs = auditoryTaskprefs(paths);

%% Print and verify information for this run 
if sessionNum == 0
    fprintf('Subject: %s | TRAINING run | Order %d | Practice effort order: %s\n', ...
        subjectID, paths.subject.orderIndex, strjoin(paths.subject.effortSubblockOrder, '->'));
else
    fprintf('Subject: %s | Session: %d | Order %d | This session block: %s | Effort order: %s\n', ...
        subjectID, sessionNum, paths.subject.orderIndex, ...
        paths.subject.mainBlockOrder{min(max(sessionNum,1),numel(paths.subject.mainBlockOrder))}, ...
        strjoin(paths.subject.effortSubblockOrder, '->'));
end

%% Set up biopac 
% If using real handgrip, start BIOPAC first:
% SetupBiopac(1,20);
% StartAcquisitionNoDaemon();

%% Run Task 
% run both lines together for enviornment explanation after training
data = run_auditoryTask(paths, prefs);
if sessionNum == 0 && ~(isfield(data, 'aborted') && data.aborted)
    simulation_auditoryTask(prefs, paths);
end
