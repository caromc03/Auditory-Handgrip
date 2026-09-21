function master_handgrip_analysis
% Master analysis pipeline for the auditory + handgrip effort task.
% Before running: Convert .asc → .csv for each session using convert_eyelink_asc prompt

%% ------------------- SINGLE SUBJECT ANALYSIS ---------------------------
%% ── 1. Build paths struct ──────────────────────────────────────────────
subjectID = 'sub001'; % subject to process 
paths = effort_auditory_paths(subjectID);

%% ── 2. Pupil & handgrip: Per-session pupil preprocessing & figures 
for s = 1 %:2

    fprintf('\n===== SESSION %d =====\n', s);

    % Blink removal, interpolation, column relabelling → saves CSV + MAT
    eyecleaning_handgrip(paths, s);

    % Verify EyeLink and BIOPAC trigger timestamps align; save offset mat
    check_trigger_alignment(paths, s); 
    check_sampling_rates(paths, s);

end

% Pupil + effort figures by session  
 analyze_pupil_handgrip(paths, '1'); % can be '1', '2'... if average'both' and merge below first

%% ── 3. Behavioral: Changepoint vs. Oddball ────────────────────────────
% Requires both session grip mats to exist. Errors if either is missing.
merge_sessions(paths);

% Perceptual and Predictive Accuracy 
analyze_auditory_accuracy(paths);
analyze_auditory_prediction_accuracy(paths);

% Perceptual Bias 
analyze_auditory_perceptual_bias(paths);
analyze_auditory_bias_after_surprise(paths);


 %%  ── 4. EEG: Pre-processing & analysis  ────────────────────────────
EEG_processing % open and manually walk through all steps!! 
ERP = effort_erp(paths, 'sub001');     % doPlot defaults to 1

 
 
 
%% ------------------- GROUP ANALYSIS -------------------------------
%% ── 1. Pupil group averages, loop through subjects ───────────────
% Run after all subjects have completed step 6.
mean_analyze_pupil_handgrip(paths);

%% ── 2. Behavioral averages ────────────────────────────────────────
% still need to create!!! 
% mean_analyze_auditory_accuracy(paths);
% mean_analyze_auditory_prediction_accuracy(paths);
% mean_analyze_auditory_perceptual_bias(paths);
% mean_analyze_auditory_bias_after_surprise(paths);

%% Sanity checks (task sequence + angle coverage) ───────────────────
plot_task_sequence(paths);
plot_angle_coverage(paths); 
 
 
 
end

