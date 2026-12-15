function master_handgrip_analysis
% Master analysis pipeline for the auditory + handgrip effort task.
%
% Task files per subject:
%   id_grip_training.mat   training run: handgrip calibration + 2 practice blocks (RANDOM, feedback)
%   id_grip_session1.mat   main session 1: one block (CHANGEPOINT or ODDBALL), 2 effort subblocks
%   id_grip_session2.mat   main session 2: the other block
% EyeLink: id_eye_training / _session1 / _session2 .edf -> run once per subject:
%   python3 pupil_handgrip/convert_eyelink_asc.py <subjectID>   (e.g. 7 or sub007)
% Converts all three .edf to .asc (via edf2asc) and each .asc to CSV, all in data/<id>/pupil/.
% EEG:     id_training / _session1 / _session2 .vhdr (one recording per run).

% Run numbers: s = 0 training, 1 and 2 main sessions; effort_run_files(paths, s) gives one run's files.

addpath(genpath('/Users/caro/Brown Dropbox/Caroline Mclaughlin/Caro_tasks/handgrip_pupil_integrated'));

%% ------------------- SINGLE SUBJECT ANALYSIS ---------------------------
%% -- 1. Build paths struct
subjectID = 'sub006'; % subject to process
paths = effort_auditory_paths(subjectID);

%% -- 2. Pupil & handgrip: per-run pupil preprocessing (MAIN sessions 1 and 2; add 0 for the training run)
for s = 1:2

    fprintf('\n===== RUN %d (%s) =====\n', s, paths.runTags{s + 1});

    % Blink removal, interpolation, mean_pupil -> saves cleaned CSV + MAT
    eyecleaning_handgrip(paths, s);

    % Task vs EyeLink trigger timing per code; saves the clock offset the pupil scripts use
    check_trigger_alignment(paths, s);
    check_sampling_rates(paths, s);

end

%% -- 3. Behavioral: merge the two main sessions
% Merges sessions together, produces id_grip_merged.mat to run scripts below 
merge_sessions(paths);

% Pupil + effort figures: one session ('1' / '2') or both sessions on one axis ('both')
analyze_pupil_handgrip(paths, 'both');

% Perceptual and predictive accuracy
analyze_auditory_accuracy(paths);
analyze_auditory_prediction_accuracy(paths);

localization_byrun(paths);
calibration_angles(paths)

% Perceptual bias 
analyze_auditory_perceptual_bias(paths);
analyze_auditory_bias_after_surprise(paths);

%% -- 4. EEG: pre-processing & analysis (one recording per run)
EEG_preprocessing % open it, set sessionNum (1, then 2) and walk through the cells once per run;
                  % the final file is id_EEG_finalpreproc_session1 / _session2
subject_EEG_cleaning % list subject options here 

effort_erp(paths, subjectID, 1, 0, [-100 0]);  % baseline -100 to 0 ms
effort_erp(paths, subjectID, 1, 0, []);    % doplot, dont include training, no baseline (change to effort contrast)

%% ------------------- GROUP ANALYSIS -------------------------------
%% -- 1. Pupil group averages, loop through subjects (paths.allSubjects)
% Run after all subjects have completed the steps above (merged mat + both sessions' pupil files).
mean_analyze_pupil_handgrip(paths);

mean_effort_erp(paths)
mean_effort_erp(paths, 'nobl')

ids = {'sub001','sub002','sub003','sub004','sub005','sub007'};
for k = 1:numel(ids)
    p = effort_auditory_paths(ids{k});
    effort_erp(p, ids{k}, false, false, [-100 0]);   % baselined   -> <id>_effortERP_bl-100to0.mat
    effort_erp(p, ids{k}, false, false, []);         % no baseline -> <id>_effortERP_nobl.mat
end
G  = mean_effort_erp(paths);                                         % baselined group
G0 = mean_effort_erp(paths, 'nobl', 'plotWindowMs', [-1500 1500]);   % un-baselined group, wide window
%% -- 2. Behavioral averages
% still need to create!!!
% mean_analyze_auditory_accuracy(paths);
% mean_analyze_auditory_prediction_accuracy(paths);
% mean_analyze_auditory_perceptual_bias(paths);
% mean_analyze_auditory_bias_after_surprise(paths);

%% Sanity checks (task sequence + angle coverage)
plot_task_sequence(paths);
plot_angle_coverage(paths);

end
