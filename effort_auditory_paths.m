function paths = effort_auditory_paths(subjectID)
% effort_auditory_paths  Analysis-side file paths for the auditory + effort task.
%
% Runs per subject (task side, master_script):
%   sessionNum 0 = TRAINING run : handgrip calibration + 2 practice blocks   -> <id>_grip_training.mat
%   sessionNum 1 = session 1    : one main block (CHANGEPOINT or ODDBALL)    -> <id>_grip_session1.mat
%   sessionNum 2 = session 2    : the other main block                       -> <id>_grip_session2.mat
% EyeLink EDFs follow the same tags: <id>_eye_training.edf, <id>_eye_session1.edf, <id>_eye_session2.edf.
% The session-indexed cell arrays at the bottom (index 1 or 2) cover the two MAIN sessions;
% the training run lives under paths.training.*  Use effort_run_files(paths, s) with s = 0, 1, 2
% to get one run's files without caring which of the two it is.

paths.rootFolder     = '/Users/caro/Brown Dropbox/Caroline Mclaughlin/Caro_tasks/handgrip_pupil_integrated';
paths.tasksFolder    = '/Users/caro/Brown Dropbox/Caroline Mclaughlin/Caro_tasks';

% Raw/source data only -- read-only, never written to by analysis. Will move to an external drive.
paths.dataFolder     = fullfile(paths.rootFolder, 'data');
paths.rawBehavior    = fullfile(paths.dataFolder, 'behavior', subjectID);
paths.rawPupil       = fullfile(paths.dataFolder, 'pupil', subjectID);
paths.rawEEG         = fullfile(paths.dataFolder, 'raw EEG', subjectID);

% All analysis-generated output. Will move to an external drive.
paths.analysisFolder = fullfile(paths.rootFolder, 'analysis', subjectID);

addpath(genpath(paths.rootFolder));

paths.subjectID = subjectID;
paths.runTags   = {'training', 'session1', 'session2'};   % task-side file tags (sessionNum 0, 1, 2)

%% Per-session source files (written by task; read-only)
paths.gripSession1   = fullfile(paths.rawBehavior, [subjectID '_grip_session1.mat']);
paths.gripSession2   = fullfile(paths.rawBehavior, [subjectID '_grip_session2.mat']);
paths.eyeAscSession1 = fullfile(paths.rawPupil, [subjectID '_eye_session1.asc']);
paths.eyeAscSession2 = fullfile(paths.rawPupil, [subjectID '_eye_session2.asc']);

%% Raw pupil CSVs (output of convert_eyelink_asc.py; pass --raw-csv to point it at analysisFolder)
paths.pupilCsvSession1 = fullfile(paths.analysisFolder, [subjectID '_session1.csv']);
paths.pupilCsvSession2 = fullfile(paths.analysisFolder, [subjectID '_session2.csv']);

%% Cleaned pupil (output of eyecleaning_handgrip, per session)
paths.pupilCsvCleanSession1 = fullfile(paths.analysisFolder, [subjectID '_pupil_cleaned_session1.csv']);
paths.pupilCsvCleanSession2 = fullfile(paths.analysisFolder, [subjectID '_pupil_cleaned_session2.csv']);
paths.pupilMatCleanSession1 = fullfile(paths.analysisFolder, [subjectID '_pupil_cleaned_session1.mat']);
paths.pupilMatCleanSession2 = fullfile(paths.analysisFolder, [subjectID '_pupil_cleaned_session2.mat']);

%% Trigger alignment (output of check_trigger_alignment, per session)
paths.triggerAlignmentSession1 = fullfile(paths.analysisFolder, [subjectID '_trigger_alignment_session1.mat']);
paths.triggerAlignmentSession2 = fullfile(paths.analysisFolder, [subjectID '_trigger_alignment_session2.mat']);

%% Training run (handgrip calibration + practice blocks; RANDOM sequences, feedback on every trial)
% Not part of the merged behavioral file. Use it for the calibration record, for practice-block
% behavior, and for its own pupil/EEG files if those were recorded.
paths.training.gripMat        = fullfile(paths.rawBehavior,    [subjectID '_grip_training.mat']);
paths.training.eyeAsc         = fullfile(paths.rawPupil,       [subjectID '_eye_training.asc']);
paths.training.pupilCsvRaw    = fullfile(paths.analysisFolder, [subjectID '_training.csv']);
paths.training.pupilCsvClean  = fullfile(paths.analysisFolder, [subjectID '_pupil_cleaned_training.csv']);
paths.training.pupilMatClean  = fullfile(paths.analysisFolder, [subjectID '_pupil_cleaned_training.mat']);
paths.training.triggerAlignMat = fullfile(paths.analysisFolder, [subjectID '_trigger_alignment_training.mat']);
paths.training.eegRaw         = fullfile(paths.rawEEG,         [subjectID '_training.vhdr']);
paths.training.finalpreproc   = fullfile(paths.analysisFolder, [subjectID '_EEG_finalpreproc_training']);

%% Merged grip mat (written by merge_sessions: session 1 + session 2, MAIN blocks)
paths.mergedGripMat = fullfile(paths.analysisFolder, [subjectID '_grip_merged.mat']);

%% EEG pre-processing
paths.EEGfunctions      = fullfile(paths.tasksFolder, 'EEG functions');
paths.eeglabDir         = fullfile(paths.EEGfunctions, 'eeglab2024.2.1');
paths.eegSharedFolder   = fullfile(paths.EEGfunctions, 'eegAnalysis');
paths.locpath           = fullfile(paths.EEGfunctions, 'eeglab2022.0', 'plugins', 'dipfit', 'standard_BESA', 'standard-10-5-cap385_old.elp'); % _old.elp only exists in the 2022.0 install
% Raw BrainVision recordings: one per run, named like the other run files (<id>_session1.vhdr, ...).
paths.eegRaw            = { fullfile(paths.rawEEG, [subjectID '_session1.vhdr']), ...
                            fullfile(paths.rawEEG, [subjectID '_session2.vhdr']) };
% EEG_preprocessing writes its intermediate files (<id>_<run>_EEGeye*.mat) here, not into the raw data folder.
paths.eegPreprocDir     = paths.analysisFolder;
% One preprocessed, sound-onset-epoched file per MAIN session (EEG is recorded per run).
paths.finalpreprocSession = { fullfile(paths.analysisFolder, [subjectID '_EEG_finalpreproc_session1']), ...
                              fullfile(paths.analysisFolder, [subjectID '_EEG_finalpreproc_session2']) };
% Legacy single-file name (pre-split builds). effort_erp uses whichever of these exist.
paths.finalpreproc      = fullfile(paths.analysisFolder, [subjectID '_EEG_finalpreproc']);
addpath(paths.EEGfunctions); % eegfilt_JFC, reconstruct_split_triggers, eeglab (non-recursive: avoids plugin clashes)

%% Figure directories
paths.figureDir      = fullfile(paths.rootFolder, 'figures', subjectID);
paths.groupFigureDir = fullfile(paths.rootFolder, 'figures', 'group');
% Pupil figures
paths.figures.pupil  = fullfile(paths.figureDir, 'pupil');
% EEG figures
paths.figures.erp    = fullfile(paths.figureDir, 'ERP');

%% Subject list for group-average analysis
paths.allSubjects = {'sub001', 'sub002', 'sub003', 'sub004'};

%% Convenience arrays -- index by MAIN session number (1 or 2) in loops
paths.gripMat         = { paths.gripSession1,             paths.gripSession2            };
paths.eyeAsc          = { paths.eyeAscSession1,           paths.eyeAscSession2          };
paths.pupilCsvRaw     = { paths.pupilCsvSession1,         paths.pupilCsvSession2        };
paths.pupilCsvClean   = { paths.pupilCsvCleanSession1,    paths.pupilCsvCleanSession2   };
paths.pupilMatClean   = { paths.pupilMatCleanSession1,    paths.pupilMatCleanSession2   };
paths.triggerAlignMat = { paths.triggerAlignmentSession1, paths.triggerAlignmentSession2};

end
