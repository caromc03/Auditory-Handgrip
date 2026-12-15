function paths = effort_auditory_paths(subjectID)
% effort_auditory_paths file paths for the auditory + effort task.
%
% Runs per subject (make sure follows this labeling):
%   sessionNum 0 = TRAINING run : handgrip calibration + 2 practice blocks   -> <id>_grip_training.mat
%   sessionNum 1 = session 1    : one main block (CHANGEPOINT or ODDBALL)    -> <id>_grip_session1.mat
%   sessionNum 2 = session 2    : the other main block                       -> <id>_grip_session2.mat

% EyeLink EDFs follow the same labels: <id>_eye_training.edf, <id>_eye_session1.edf, <id>_eye_session2.edf.

% EEG: one continuous BrainVision recording per subject, <id>_all.vhdr (paths.eegRecording), preprocesses it once.

paths.rootFolder     = '/Users/caro/Brown Dropbox/Caroline Mclaughlin/Caro_tasks/handgrip_pupil_integrated';

% Raw/source data only, read-only. Will move to an external drive.
paths.dataFolder     = fullfile(paths.rootFolder, 'data');
paths.rawBehavior    = fullfile(paths.dataFolder,  subjectID, 'behavior');
paths.rawPupil       = fullfile(paths.dataFolder,  subjectID, 'pupil');
paths.rawEEG         = fullfile(paths.dataFolder,  subjectID, 'raw EEG');

% All analysis-generated output. Will move to an external drive.
paths.analysisFolder = fullfile(paths.rootFolder, 'analysis', subjectID);
% Intermediate EEG + pupil preprocessing output (raw/cleaned pupil, trigger alignment, EEG
% intermediate + final-per-run files); analysis-ready / figure-input files stay in analysisFolder.
paths.preprocFolder  = fullfile(paths.analysisFolder, 'preproc');

addpath(genpath(paths.rootFolder));
paths.subjectID = subjectID;
paths.runTags   = {'training', 'session1', 'session2'};   
paths.calibrationResult = fullfile(paths.dataFolder , subjectID, sprintf('%s_sonicom_calibration_result.mat', subjectID));

%% Per-session source files (written by task; read-only)
paths.gripSession1   = fullfile(paths.rawBehavior, [subjectID '_grip_session1.mat']);
paths.gripSession2   = fullfile(paths.rawBehavior, [subjectID '_grip_session2.mat']);
paths.eyeAscSession1 = fullfile(paths.rawPupil, [subjectID '_eye_session1.asc']);
paths.eyeAscSession2 = fullfile(paths.rawPupil, [subjectID '_eye_session2.asc']);

%% Raw pupil CSVs (output of convert_eyelink_asc.py; written next to the source .asc in rawPupil,
%% not duplicated into preprocFolder)
paths.pupilCsvSession1 = fullfile(paths.rawPupil, [subjectID '_session1.csv']);
paths.pupilCsvSession2 = fullfile(paths.rawPupil, [subjectID '_session2.csv']);

%% Cleaned pupil (output of eyecleaning_handgrip, per session)
paths.pupilCsvCleanSession1 = fullfile(paths.preprocFolder, [subjectID '_pupil_cleaned_session1.csv']);
paths.pupilCsvCleanSession2 = fullfile(paths.preprocFolder, [subjectID '_pupil_cleaned_session2.csv']);
paths.pupilMatCleanSession1 = fullfile(paths.preprocFolder, [subjectID '_pupil_cleaned_session1.mat']);
paths.pupilMatCleanSession2 = fullfile(paths.preprocFolder, [subjectID '_pupil_cleaned_session2.mat']);

%% Trigger alignment (output of check_trigger_alignment, per session)
paths.triggerAlignmentSession1 = fullfile(paths.preprocFolder, [subjectID '_trigger_alignment_session1.mat']);
paths.triggerAlignmentSession2 = fullfile(paths.preprocFolder, [subjectID '_trigger_alignment_session2.mat']);

%% Training run (handgrip calibration + practice blocks; RANDOM sequences, feedback on every trial)
% Not part of the merged behavioral file. 
paths.training.gripMat        = fullfile(paths.rawBehavior,    [subjectID '_grip_training.mat']);
paths.training.eyeAsc         = fullfile(paths.rawPupil,       [subjectID '_eye_training.asc']);
paths.training.pupilCsvRaw    = fullfile(paths.rawPupil,      [subjectID '_training.csv']);
paths.training.pupilCsvClean  = fullfile(paths.preprocFolder, [subjectID '_pupil_cleaned_training.csv']);
paths.training.pupilMatClean  = fullfile(paths.preprocFolder, [subjectID '_pupil_cleaned_training.mat']);
paths.training.triggerAlignMat = fullfile(paths.preprocFolder, [subjectID '_trigger_alignment_training.mat']);
paths.training.finalpreproc   = fullfile(paths.preprocFolder, [subjectID '_EEG_finalpreproc_training']);

%% EEG pre-processing
paths.EEGfunctions      = fullfile(paths.rootFolder, 'eeg');
paths.eeglabDir         = fullfile(paths.EEGfunctions, 'eeglab2024.2.1');
paths.eegSharedFolder   = fullfile(paths.EEGfunctions, 'eegAnalysis');
paths.locpath           = fullfile(paths.EEGfunctions, 'eeglab2022.0', 'plugins', 'dipfit', 'standard_BESA', 'standard-10-5-cap385_old.elp'); % _old.elp only exists in the 2022.0 install
paths.eegRecording      = fullfile(paths.rawEEG, [subjectID '_all.vhdr']); % Raw BrainVision recording: ONE continuous file per subject 
paths.eegRecordingTag   = 'all'; % prefix of the intermediate files: <id>_all_EEGeye*.mat                        

paths.finalpreprocSession = { fullfile(paths.preprocFolder, [subjectID '_EEG_finalpreproc_session1']), ...
                              fullfile(paths.preprocFolder, [subjectID '_EEG_finalpreproc_session2']) };

paths.eegCfaScoreFig = fullfile(paths.preprocFolder, [subjectID '_' paths.eegRecordingTag '_cfa_score.png']);
paths.eegCfaCheckFig = fullfile(paths.preprocFolder, [subjectID '_' paths.eegRecordingTag '_cfa_check.png']);                          
                          
% Heartbeat detection
paths.ecgToolboxDir    = fullfile(paths.EEGfunctions, 'ecg-toolbox');
paths.eegHeartbeats    = fullfile(paths.preprocFolder, [subjectID '_' paths.eegRecordingTag '_heartbeats.mat']);
paths.eegHeartbeatsFig = fullfile(paths.preprocFolder, [subjectID '_' paths.eegRecordingTag '_heartbeats.png']);

%% Figure directories
% paths.analysisFolder is already per-subject (analysis/<subjectID>); group output lives outside any
% one subject's folder, at the shared analysis/group location.
paths.results.behavior      = fullfile(paths.analysisFolder, 'behavior');
paths.results.groupBehavior = fullfile(paths.rootFolder, 'analysis', 'group', 'behavior');

%% Merged grip mat (written by merge_sessions: session 1 + session 2, MAIN blocks)
paths.mergedGripMat = fullfile(paths.results.behavior, [subjectID '_grip_merged.mat']);
% Pupil figures
paths.results.pupil      = fullfile(paths.analysisFolder, 'pupil');
paths.results.groupPupil = fullfile(paths.rootFolder, 'analysis', 'group', 'pupil');
% EEG figures
paths.results.erp    = fullfile(paths.analysisFolder, 'ERP');

%% Pitch task pilots (behavior only; online CSV or lab .mat) -- used by master_pitch_behavior
% One folder per participant, named P001, P002, ...: data/pitch_pilot/P001/behavior/ holds that
% person's results file(s) with their original names (online: *.csv; lab: *_grip_training.mat,
% *_grip_session1.mat, *_grip_session2.mat). Call effort_auditory_paths('P001') for these.
paths.pitch.label           = subjectID;
paths.pitch.pilotData       = fullfile(paths.dataFolder, 'pitch_pilot');
paths.pitch.rawBehavior     = fullfile(paths.pitch.pilotData, subjectID, 'behavior');
paths.pitch.resultsRoot     = fullfile(paths.rootFolder, 'analysis', 'pitch_pilot');
paths.pitch.results         = fullfile(paths.pitch.resultsRoot, subjectID, 'behavior');
paths.pitch.groupResults    = fullfile(paths.pitch.resultsRoot, 'group', 'behavior');
paths.pitch.allParticipants = {};   % {} = every participant folder found in data/pitch_pilot

%% Subject list for group-average analysis
paths.allSubjects = {'sub001', 'sub002', 'sub003', 'sub004', 'sub005', 'sub006', 'sub007'}; % 6 still needs EEG preprocessing 

%% Convenience arrays -- index by MAIN session number (1 or 2) in loops
paths.gripMat         = { paths.gripSession1,             paths.gripSession2            };
paths.eyeAsc          = { paths.eyeAscSession1,           paths.eyeAscSession2          };
paths.pupilCsvRaw     = { paths.pupilCsvSession1,         paths.pupilCsvSession2        };
paths.pupilCsvClean   = { paths.pupilCsvCleanSession1,    paths.pupilCsvCleanSession2   };
paths.pupilMatClean   = { paths.pupilMatCleanSession1,    paths.pupilMatCleanSession2   };
paths.triggerAlignMat = { paths.triggerAlignmentSession1, paths.triggerAlignmentSession2};

end
