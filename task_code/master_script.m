% Master script — merged auditory + effort task
% Edit whichComp, subjectID, and sessionNum before each run.

whichComp  = 1;         % 1 = Mac test machine, 2 = lab Windows computer
subjectID  = 'sub001';  % subject folder name, e.g. 'sub001'
sessionNum = 1;         % 1 = first session (CP or OB), 2 = second session

% selectedHRTF is auto-loaded from the HRTF calibration result.
% Block and effort order are determined by subject number (counterbalanced).
paths = auditory_paths(whichComp, subjectID, sessionNum);
prefs = auditoryTaskprefs(paths); 

% Run simulation to explain statistical enviornments
simulation_auditoryTask(prefs)

fprintf('Subject: %s | Session: %d | Order %d | This session block: %s | Effort order: %s\n', ...
    subjectID, sessionNum, paths.subject.orderIndex, ...
    paths.subject.mainBlockOrder{min(max(sessionNum,1),numel(paths.subject.mainBlockOrder))}, ...
    strjoin(paths.subject.effortSubblockOrder, '->'));

% If using real handgrip, start BIOPAC first:
% SetupBiopac(1,20);
% StartAcquisitionNoDaemon();

data = run_auditoryTask(paths, prefs);
