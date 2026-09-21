function paths = effort_auditory_paths(subjectID)
% effort_auditory_paths  Analysis-side file paths for the session-split auditory+effort task.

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

%% Merged grip mat (written by master_handgrip_analysis after merging both sessions)
paths.mergedGripMat = fullfile(paths.analysisFolder, [subjectID '_grip_merged.mat']);

%% EEG pre-processing 
paths.EEGfunctions      = fullfile (paths.tasksFolder, 'EEG functions'); 
paths.eeglabDir         = fullfile (paths.EEGfunctions, 'eeglab2024.2.1'); 
paths.eegSharedFolder   = fullfile (paths.EEGfunctions, 'eegAnalysis');
paths.locpath           = fullfile (paths.EEGfunctions, 'eeglab2022.0', 'plugins', 'dipfit', 'standard_BESA', 'standard-10-5-cap385_old.elp'); % _old.elp only exists in the 2022.0 install
paths.finalpreproc      = fullfile(paths.analysisFolder, [subjectID, '_EEG_finalpreproc']);
addpath(paths.EEGfunctions); % so EEG_preprocessing.m etc. are on path (non-recursive: avoids eeglab2022.0/2024.2.1 plugin clashes)

%% Figure directories
paths.figureDir      = fullfile(paths.rootFolder, 'figures', subjectID);
paths.groupFigureDir = fullfile(paths.rootFolder, 'figures', 'group');
% Pupil figures
paths.figures.pupil  = fullfile(paths.figureDir, 'pupil'); 
% EEG figures 
paths.figures.erp    = fullfile(paths.figureDir, 'ERP'); 

%% Subject list for group-average analysis
paths.allSubjects = {'sub001', 'sub002', 'sub003', 'sub004'};

%% Convenience arrays — index by session number (1 or 2) in loops
paths.gripMat         = { paths.gripSession1,             paths.gripSession2            };
paths.pupilCsvRaw     = { paths.pupilCsvSession1,         paths.pupilCsvSession2        };
paths.pupilCsvClean   = { paths.pupilCsvCleanSession1,    paths.pupilCsvCleanSession2   };
paths.pupilMatClean   = { paths.pupilMatCleanSession1,    paths.pupilMatCleanSession2   };
paths.triggerAlignMat = { paths.triggerAlignmentSession1, paths.triggerAlignmentSession2};

end