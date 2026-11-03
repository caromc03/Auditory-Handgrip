%% EEG preprocessing for the auditory effort task: master script 
% Caroline 06/2026 (from the Anne Collins lab script used by Harry); restructured 10/2026.
%
% One continuous BrainVision recording per subject (<id>_all.vhdr: training + session 1 + session 2,
% training may be absent). The recording is filtered, epoched, cleaned and decomposed ONCE; the last
% step splits the cleaned epochs into the differnt blocks
%
% Steps (one helper per step, effort_eeg_<step>.m, all in this folder):
%   1  setup       subject, runs in the recording, task logs                          effort_eeg_runlog
%   2  load        pop_loadbv
%   3  high-pass   0.1 Hz on the continuous data                                     -> _EEGeyeRawFilt.mat
%   4  epoch       triggers, eye channels, -2..2 s around every sound onset          effort_eeg_epoch      -> _EEGeyerawEpoched.mat
%   5  clean       interpolate / reject / average reference, lists from               effort_eeg_clean      -> _EEGeyeCLEANED.mat
%                  subject_EEG_cleaning
%   6  inspect     scroll + gross RMS screening BEFORE ICA (muscle, electrodes,       effort_eeg_rmscheck
%                  huge artifacts); fill the lists, redo 5-6 until clean (seconds)
%   (repeat 5 & 6)
%
%   7  ICA         once per subject, on a 1 Hz copy, weights transferred; later        effort_eeg_ica        -> _EEGeyeICA.mat
%                  re-entries reuse the saved weights unless to_interp changed
%   8  components  inspect, fill to_ICAreject
%   9  remove      subtract components, drop eye channels, low-pass 30 Hz                                   -> _FILT_STIM.mat
%   10 final check fine RMS screening on the filtered data; more rejections need       effort_eeg_rmscheck
%                  only 5, 7 (weights reused) and 9 again
%   11 split       one file per run                                                   effort_eeg_splitruns
%

%% 1. Setup: subject, runs, paths, task logs
clear; close all; clc

subjectID     = 'sub001';   % subject to process
runsInEEG     = [];         % runs in the recording, in order (0 training, 1 session1, 2 session2); [] = every run with a grip file
firstPass     = false;      % true only for a subject with no case yet in subject_EEG_cleaning (empty lists allowed)
reuseICA      = true;       % step 7 reuses the saved weights when to_interp is unchanged (new rejections need no new ICA)
icaHighPassHz = 1;          % ICA runs on a copy high-passed here; weights go onto the 0.1 Hz data (0 = ICA on the data as they are)

paths = effort_auditory_paths(subjectID);

rawVhdr    = paths.eegRecording;                 % <id>_all.vhdr
recTag     = paths.eegRecordingTag;              % 'all'
outputDir  = paths.preprocFolder;                % analysis folder: intermediate + final files, never the raw data folder
filePrefix = [subjectID '_' recTag];             % e.g. sub001_all_EEGeyeRawFilt.mat: one set of files per recording
cleanKey   = subjectID;                          % case label in subject_EEG_cleaning
if ~strcmp(recTag, 'all'), cleanKey = [subjectID '_' recTag]; end
if ~exist(outputDir, 'dir'), mkdir(outputDir); end
F = struct( ...                                  % the files of this recording, in pipeline order
    'rawFilt',  fullfile(outputDir, [filePrefix '_EEGeyeRawFilt.mat']), ...
    'epoched',  fullfile(outputDir, [filePrefix '_EEGeyerawEpoched.mat']), ...
    'cleaned',  fullfile(outputDir, [filePrefix '_EEGeyeCLEANED.mat']), ...
    'rejected', fullfile(outputDir, [filePrefix '_rejectedEpochsAndChannels.mat']), ...
    'ica',      fullfile(outputDir, [filePrefix '_EEGeyeICA.mat']), ...
    'noEye',    fullfile(outputDir, [filePrefix '_EEGeyeICAxNoEye.mat']), ...
    'filt',     fullfile(outputDir, [filePrefix '_FILT_STIM.mat']));

% task logs of the runs in the recording. BEFORE EEGLAB goes on the path: its plugins shadow the table
% functions that triggerLog needs.
[runLog, runsInEEG, autoRuns] = effort_eeg_runlog(paths, runsInEEG);

addpath(paths.eeglabDir);                        % eeglab adds its own subfolders at startup
addpath(genpath(paths.eegSharedFolder));
addpath(paths.EEGfunctions);                     % eegfilt_JFC, reconstruct_split_triggers (delete once they are copied into this folder)
[ALLEEG, EEG, CURRENTSET, ALLCOM] = eeglab;

% provenance, saved with every file: which copy of the two lab functions, which EEGLAB, which script
prov = struct('matlab', version, 'eeglab', eeg_getversion, ...
    'reconstruct_split_triggers', which('reconstruct_split_triggers'), 'eegfilt_JFC', which('eegfilt_JFC'), ...
    'script', mfilename('fullpath'), 'date', char(datetime('now')));
rec  = struct('subjectID', subjectID, 'rawVhdr', rawVhdr, 'tag', recTag, 'prov', prov);

%% 2. Load the raw recording
if ~exist(rawVhdr, 'file')
    error('Raw EEG file not found: %s (name the continuous BrainVision recording <id>_all.vhdr).', rawVhdr);
end
[vhdrDir, vhdrName, vhdrExt] = fileparts(rawVhdr);
EEG = pop_loadbv(vhdrDir, [vhdrName vhdrExt]);
assert(EEG.nbchan == 64, '%s: expected the 64-channel montage (63 scalp + ECG), the file has %d channels.', subjectID, EEG.nbchan);
eeglab redraw

%% 3. High-pass 0.1 Hz on the continuous data
% Removes drift (sweat, electrode polarization).
EEG = pop_eegfiltnew(EEG, 'locutoff', 0.1, 'plotfreqz', 0);   % identical filter to the old (EEG, [], 0.1, [], true, [], 0) call
save(F.rawFilt, 'EEG', '-v7.3');
fprintf('%s: high-pass filtered continuous data saved.\n', subjectID); beep

% Step 3b: heartbeats from the ECG (R-peaks, T-end, systole/diastole)
hb = effort_eeg_heartbeat(EEG, paths);     % 'flip', true if the R-locked average points down

%% 4. Triggers, eye channels, epochs (-2..2 s around every sound onset)
% Rebuilds the split R/S markers against the task logs 
epochWindow = [-2 2];
tmp = load(paths.eegHeartbeats, 'hb');  hb = tmp.hb;  clear tmp
[EEG, rec, epochRun, epochInRun] = effort_eeg_epoch(EEG, runLog, autoRuns, epochWindow, rec, hb);
runsInEEG = rec.runs;
[ALLEEG, EEG, CURRENTSET] = eeg_store([], EEG); eeglab redraw
save(F.epoched, 'EEG', 'epochRun', 'epochInRun', 'rec', '-v7.3');
fprintf('%s: epoched data saved, %d epochs.\n', subjectID, EEG.trials); beep

%% 5. Clean: interpolate channels, reject trials, average reference (lists from subject_EEG_cleaning)
% Always restarts from the raw epoched file, so the lists can be revised and this cell re-run any time.
L = load(F.epoched); EEG = L.EEG; epochRun = L.epochRun; epochInRun = L.epochInRun; rec = L.rec; clear L
[to_interp, to_reject, to_ICAreject, found] = subject_EEG_cleaning(cleanKey);
if ~found && ~firstPass
    error('subject_EEG_cleaning has no case ''%s''. Add it, or set firstPass = true in step 1 to run with empty lists.', cleanKey);
end
[EEG, epochNumbers] = effort_eeg_clean(EEG, to_interp, to_reject, cleanKey);
save(F.cleaned,  'EEG', 'epochNumbers', 'epochRun', 'epochInRun', 'rec', '-v7.3');
save(F.rejected, 'to_interp', 'to_reject', 'to_ICAreject', 'epochNumbers', 'epochRun', 'rec', '-v7.3');
fprintf('%s: cleaned data saved (%d of %d trials kept, %d channel(s) interpolated).\n', subjectID, EEG.trials, numel(epochRun), numel(to_interp)); beep

%% 6. Inspect BEFORE ICA: scroll + gross RMS screening
% Blinks are still in the data here, so this pass only looks for what ICA cannot fix and what hurts it:
% muscle and electrode noise (the >12 Hz band) and huge artifacts (broadband above 40 uV). Add flagged
% trials to to_reject and flagged channels to to_interp in subject_EEG_cleaning, re-run 5 and 6 until
% nothing is flagged (seconds per pass). The fine screening comes in step 10, after the eye components are out.
pop_eegplot(pop_select(EEG, 'channel', find(strcmpi({EEG.chanlocs.type}, 'EEG'))), 1, 0, 0, [], 'winlength', 1);  % EEG channels, one trial at a time
chk = effort_eeg_rmscheck(EEG, epochNumbers, subjectID, 'cleanKey', cleanKey, 'label', 'before ICA', ...
    'trialThr_uV', 40, 'madK', 8, 'flagBands', [false true false]);

%% Plot before rejecting channels 
% first run only exclude channels if really bad... here will still see blink contamination 
chan = find(strcmpi({EEG.chanlocs.labels}, 'CP2'));
pop_prop(EEG, 1, chan, NaN, {'freqrange', [1 60]});
% alpha common to O1, O2, Oz, PO7, PO8, P7, P8
% frontal blink activity Fp1, Fp2, AF7, AF8, F7, F8 leave during first pass!! will proabbly improve after ICA 
% most common to interploate are TP10 and FT10 

%% 7. ICA, once per subject (30-45 minutes; do not interrupt)
% Runs on a copy high-passed at icaHighPassHz (slow drift makes ICA separate worse); the unmixing weights
% are copied onto the 0.1 Hz data. If reuseICA is true and F.ica exists with the same to_interp, the saved
% weights are reused instead, so re-entering here after rejecting more trials takes seconds.
EEG = effort_eeg_ica(EEG, F.ica, to_interp, icaHighPassHz, reuseICA);
save(F.ica, 'EEG', 'epochNumbers', 'epochRun', 'epochInRun', 'rec', 'to_interp', '-v7.3');
fprintf('%s: ICA saved.\n', subjectID); beep

%% 8. Inspect components; write the eye components into to_ICAreject in subject_EEG_cleaning
pop_selectcomps(EEG, 1:size(EEG.icawinv, 2));     % all scalp maps

rec.cfa = effort_eeg_cfa_score(EEG, 'figFile', paths.eegCfaScoreFig);
rec.eyes = effort_eeg_eyescore(EEG); %0.3 and up is probably eye 

effort_eeg_icview(EEG, [6 9 12 14 16 19], 'eyes', rec.eyes, 'cfa', rec.cfa);   % one row each, six per figure
effort_eeg_icview(EEG, 28);                                                     % one: pop_prop + the scroll with pupil and gaze

%% 9. Remove the components, drop the eye channels, low-pass 30 Hz
EEGpre = EEG;
[~, ~, to_ICAreject] = subject_EEG_cleaning(cleanKey);
if isempty(to_ICAreject)
    warning('%s: to_ICAreject is empty in subject_EEG_cleaning; nothing removed.', subjectID);
else
    EEG = pop_subcomp(EEG, to_ICAreject, 0);
    EEG = eeg_checkset(EEG);
end
EEG = pop_select(EEG, 'nochannel', find(strcmpi({EEG.chanlocs.type}, 'EYE')));   % their job (judging components) is done
save(F.noEye, 'EEG', 'epochNumbers', 'epochRun', 'epochInRun', 'rec', '-v7.3');
hf0 = rms(diff(double(EEG.data(1,:,1))));                 % sample-to-sample jitter, mostly high-frequency content
X = eegfilt_JFC(double(EEG.data), EEG.srate, [], 30, EEG.pnts);   % 30 Hz low-pass, every epoch on its own
EEG.data = reshape(X, size(EEG.data)); clear X
hf1 = rms(diff(double(EEG.data(1,:,1))));
assert(hf1 < 0.7 * hf0, 'step 9: the 30 Hz low-pass did not change the data (%.2f -> %.2f uV).', hf0, hf1);
fprintf('low-pass check: sample-to-sample RMS %.2f -> %.2f uV\n', hf0, hf1);
save(F.filt, 'EEG', 'epochNumbers', 'epochRun', 'epochInRun', 'rec', 'to_ICAreject', '-v7.3');
fprintf('%s: components %s removed, 30 Hz low-pass applied, FILT_STIM saved.\n', subjectID, mat2str(to_ICAreject)); beep

rec.cfaCheck = effort_eeg_cfa_check(EEGpre, EEG, 'figFile', paths.eegCfaCheckFig);
clear EEGpre
%% 10. Final check on the filtered data: fine RMS screening (15 uV cap, all bands)
% If trials get flagged: add them to to_reject, re-run 5, 7 and 9 (7 reuses the weights). 
% stop when the flagged trials are all below about 1.1 times their line, or when a round flags only a handful of marginal trials
% Stop around 15% rejected.
chk = effort_eeg_rmscheck(EEG, epochNumbers, subjectID, 'cleanKey', cleanKey, 'label', 'final', ...
    'trialThr_uV', 15, 'flagBands', [true true true]);

%% 11. Split into one file per run (what effort_erp loads). Uses the last saved FILT_STIM file.
effort_eeg_splitruns(F.filt, paths, subjectID);
