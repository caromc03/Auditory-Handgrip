function master_handgrip_analysis
% Master analysis pipeline for the auditory + handgrip effort task.
%
% Task files per subject (September 2026 build, see README_merged_task.md):
%   <id>_grip_training.mat   training run: handgrip calibration + 2 practice blocks (RANDOM, feedback)
%   <id>_grip_session1.mat   main session 1: one block (CHANGEPOINT or ODDBALL), 2 effort subblocks
%   <id>_grip_session2.mat   main session 2: the other block
% EyeLink: <id>_eye_training / _session1 / _session2 .edf -> convert each .asc with convert_eyelink_asc.py.
% EEG:     <id>_training / _session1 / _session2 .vhdr (one recording per run).
% Run numbers: s = 0 training, 1 and 2 main sessions; effort_run_files(paths, s) gives one run's files.
% Trigger notes: data.triggerLog has log-only rows with code = NaN (reminder markers); use
%   effort_ttl_triggers(data.triggerLog) wherever codes are matched to EEG / EyeLink events.
%   Main-session threshold codes 62/63/65/66, sound onsets 72/73/75/76 (training: 61/64, 71/74).

addpath(genpath(fileparts(mfilename('fullpath'))));

%% ------------------- SINGLE SUBJECT ANALYSIS ---------------------------
%% -- 1. Build paths struct
subjectID = 'sub001'; % subject to process
paths = effort_auditory_paths(subjectID);

%% -- 2. Pupil & handgrip: per-run pupil preprocessing (MAIN sessions 1 and 2; add 0 for the training run)
for s = 1:2

    fprintf('\n===== RUN %d (%s) =====\n', s, paths.runTags{s + 1});

    % Blink removal, interpolation, mean_pupil -> saves cleaned CSV + MAT
    eyecleaning_handgrip(paths, s);

    % Task vs EyeLink trigger timing per code; saves the clock offset the pupil scripts use
    % (NaN-code marker rows are ignored via effort_ttl_triggers)
    check_trigger_alignment(paths, s);
    check_sampling_rates(paths, s);

end

%% -- 3. Behavioral: merge the two main sessions
% Produces <id>_grip_merged.mat with a sessionNum column, per-session provenance (taskStart etc.)
% and a subblock index that is unique across sessions (merge_sessions v2). Needed by 'both' below
% and by all the behavioral scripts. Re-run after any task change.
merge_sessions(paths);

% Pupil + effort figures: one session ('1' / '2') or both sessions on one axis ('both')
analyze_pupil_handgrip(paths, 'both');

% Perceptual and predictive accuracy
analyze_auditory_accuracy(paths);
analyze_auditory_prediction_accuracy(paths);

% Perceptual bias (pairs: prediction after sound i-1 vs percept of sound i, via effort_pair_trials)
analyze_auditory_perceptual_bias(paths);
analyze_auditory_bias_after_surprise(paths);

%% -- 4. EEG: pre-processing & analysis (one recording per run)
EEG_preprocessing % open it, set sessionNum (1, then 2) and walk through the cells once per run;
                  % the final file is <id>_EEG_finalpreproc_session1 / _session2
ERP = effort_erp(paths, subjectID);        % main sessions only; effort_erp(paths, id, 1, 1) adds the training run

%% ------------------- GROUP ANALYSIS -------------------------------
%% -- 1. Pupil group averages, loop through subjects (paths.allSubjects)
% Run after all subjects have completed the steps above (merged mat + both sessions' pupil files).
mean_analyze_pupil_handgrip(paths);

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
