%% master_pitch_behavior
% Behavior-only analysis of the PITCH task pilots (frequency_effort_task): online runs (CSV files
% downloaded from the web page) and runs done on the lab computer (.mat files, simulated effort).
% Pupil, effort and EEG are not touched here; master_handgrip_analysis is unchanged.
%
% WHERE THE FILES GO (one folder per participant, named P001, P002, ...):
%   data/pitch_pilot/P001/behavior/   that person's results file(s), with their original names
%       online version : the .csv file(s) the web page downloaded (one file with everything, or
%                        separate practice / session files)
%       lab version    : <id>_grip_training.mat, <id>_grip_session1.mat, <id>_grip_session2.mat
% WHERE THE RESULTS GO:
%   analysis/pitch_pilot/P001/behavior/    six figures per participant
%   analysis/pitch_pilot/group/behavior/   five group figures + group_pitch_summary.csv / .mat
%
% WHAT IS ANALYZED: main sessions 1 and 2 only. The practice errors are printed in the Command
% Window and kept in the summary table, but are in no figure.
% GROUP FIGURES: every person is shown (one line or marker each) with one mean of all of them. The
% limit on keys played per answer, which the files themselves say, is shown by the marker (filled =
% '3 tries', open = 'no limit'); online and lab runs are not separated.
% ERRORS are always "answer minus true note" in semitones (the convention the pitch task stores).
%
% Functions are in behavioral_pitch/ (all start with pitch_); see README_pitch_behavior.md.

addpath(genpath('/Users/caro/Brown Dropbox/Caroline Mclaughlin/Caro_tasks/handgrip_pupil_integrated'));

%% ------------------- SETTINGS ------------------------------------------
participants  = {};       % {} = everyone found in data/pitch_pilot, or a list: {'P001', 'P003'}
runIndividual = true;     % the six figures of every participant in the list
runGroup      = true;     % the group figures and the summary table
showFigures   = false;    % false = figures are only saved as PNG files (best when running everyone)
                          % true  = figures also open on screen and stay open

%% -- 1. Paths and list of participants
paths = effort_auditory_paths('P001');            % only the pitch folders are used; the label is set per participant below
if isempty(participants), participants = pitch_list_participants(paths); end
opts = pitch_options(struct('showFigures', showFigures));
fprintf('Pitch pilots: %d participant(s): %s\n', numel(participants), strjoin(participants, ', '));

%% ------------------- SINGLE PARTICIPANTS -------------------------------
failed = {};
if runIndividual
    for i = 1:numel(participants)
        p = pitch_participant_paths(paths, participants{i});
        fprintf('\n===== %s =====\n', participants{i});
        try
            % -- 2. Read this person's file(s) (online CSV or lab .mat) into one common format
            B = pitch_load_participant(p);

            % -- 3. Numbers in the Command Window (practice errors are only shown here)
            S = pitch_participant_summary(B, opts);
            pitch_print_summary(S);

            % -- 4. Figures
            pitch_plot_sequence(p, B, opts);                 % the whole run, round by round (replaces plot_task_sequence)
            pitch_analyze_accuracy(p, B, opts);              % perceptual accuracy
            pitch_analyze_prediction(p, B, opts);            % prediction accuracy + how predictions were updated
            pitch_analyze_perceptual_bias(p, B, opts);       % pull of the answer toward the prediction
            pitch_analyze_bias_after_surprise(p, B, opts);   % the same pull in the rounds after a shift / stray
        catch err
            fprintf('  FAILED %s: %s\n', participants{i}, err.message);
            failed{end + 1} = participants{i}; %#ok<SAGROW>
        end
    end
end

%% ------------------- GROUP ---------------------------------------------
% -- 5. One line or marker per participant (filled = '3 tries', open = 'no limit'); writes group_pitch_summary.csv
if runGroup
    G = pitch_group_behavior(paths, participants, opts);
end

if ~isempty(failed)
    fprintf('\nCould not be analyzed (see the messages above): %s\n', strjoin(failed, ', '));
end
