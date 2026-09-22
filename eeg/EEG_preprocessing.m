%% EEG preprocessing script for auditory effort task
% Caroline 06/2026 (modified from a script that was in Anne Collins lab later used by Harry)
% One EEG recording per task run: set sessionNum below and walk through the cells once per runFiles.
%   sessionNum 1 / 2 = main sessions  (<id>_session1.vhdr -> <id>_EEG_finalpreproc_session1, ...)
%   sessionNum 0     = training run   (<id>_training.vhdr -> <id>_EEG_finalpreproc_training), optional
% effort_erp(paths, id) loads whichever of the per-session final files exist.
% Needs <root> (the analysis code folder) on the saved MATLAB path once
% (Home > Set Path > Add Folder > Save). effort_auditory_paths adds the subfolders.

clear
close all
clc

%% ────────────────────────── Set subject, run & paths  ─────────────────────────────────────────%%
subjectID  = 'sub001'; % subject to process
sessionNum = 1;        % 0 = training run, 1 or 2 = main sessions
subnoStr   = subjectID;
subno      = str2double(regexp(subjectID,'\d+$','match','once'));

paths = effort_auditory_paths(subjectID);
runFiles = effort_run_files(paths, sessionNum);  % this run's files (grip mat, .asc, .vhdr, final preproc name)
showPlots = true;

% load the behavioral data of THIS run BEFORE EEGLAB is on the path (EEGLAB shadows
% the table machinery, so triggerLog won't reconstruct afterwards). Pull the codes out as a
% plain double so no table op is needed once EEGLAB is loaded.
% data.triggerLog also has log-only rows with code = NaN (SIM_REMINDER_* markers): no port pulse
% was sent for them, so effort_ttl_triggers drops them and the sequence matches the EEG stream.
S = load(runFiles.gripMat);
[ttl, markers] = effort_ttl_triggers(S.data.triggerLog);
triggerCodes = double(ttl.code);
fprintf('%s %s: %d TTL triggers in the task log (%d log-only marker rows ignored)\n', subjectID, runFiles.tag, numel(triggerCodes), height(markers));
clear S ttl markers

rawVhdr   = runFiles.eegRaw;                          % <id>_session1.vhdr etc. (paths.eegRaw / paths.training.eegRaw)
outputDir = paths.eegPreprocDir;                 % intermediate + final EEG files (analysis folder, not the raw data folder)
filePrefix= [subjectID '_' runFiles.tag];             % e.g. sub001_session1_EEGeyeRawFilt.mat: one set of files per run
eeglabDir = paths.eeglabDir;
sharedFuncDir = paths.eegSharedFolder;
if ~exist(outputDir, 'dir'), mkdir(outputDir); end

addpath(genpath(eeglabDir))
addpath(genpath(sharedFuncDir))
addpath(genpath(paths.EEGfunctions))

% EEGLAB GUI Startup
[ALLEEG EEG CURRENTSET ALLCOM] = eeglab;


%% ────────────────────────────── Load data ──────────────────────────────────────────────%%
[vhdrDir, vhdrName, vhdrExt] = fileparts(rawVhdr);
if ~exist(rawVhdr, 'file')
    error('Raw EEG file not found: %s\nName the BrainVision files <id>_training / _session1 / _session2 .vhdr (see paths.eegRaw).', rawVhdr);
end
cd(vhdrDir);
EEG = pop_loadbv(vhdrDir, [vhdrName vhdrExt]);
eeglab redraw

%% ────────────────────────── Filter low freq before epoch ────────────────────────────%%
EEG=pop_eegfiltnew(EEG, [], 0.1,[],true,[],0); % previously was 0.05
cd(outputDir);
fn=fullfile(outputDir,[filePrefix,'_EEGeyeRawFilt.mat']);
save(fn,'EEG','-v7.3');
fprintf('filtered data saved for subject %s (%s)!\n', subjectID, runFiles.tag);

beep
%% ─────────────────────────  Epoching around stimulus onset ──────────────────────────────%%
epochWindow= [-2 2]; % -2 s to +2 s around sound onset, no baseline (mean-centred over the whole window)

% Trigger codes (mergedTask_eventCode): code = BASE + combo, combo = (effortIdx-1)*3 + subblockIdx
% Effort LOW = 1, HIGH = 2;  subblock RANDOM = 1, CHANGEPOINT = 2, ODDBALL = 3
%
% combo         | LOW EFFORT | HIGH EFFORT |
% RANDOM        |      1     |      4      |   (training run only)
% CHANGEPOINT   |      2     |      5      |
% ODDBALL       |      3     |      6      |
%
% MAIN BLOCK START   10 + subblockIdx  -> 12 CHANGEPOINT, 13 ODDBALL
% MAIN BLOCK END     20 + subblockIdx  -> 22, 23
% TRAINING START     100,  TRAINING END 101
%
% SUBBLOCK START            30 + combo
% SUBBLOCK END              40 + combo
% EFFORT CUE                50 + combo
% THRESHOLD CROSSING        60 + combo
% SOUND ONSET               70 + combo   -> 72/73 LOW, 75/76 HIGH in the main sessions; 71/74 training
% LOCALIZATION CLICK        80 + combo
% PREDICTION CLICK          90 + combo
% LOCALIZATION ONSET        110 + combo
% PREDICTION ONSET          120 + combo
%
% in parallel port divided up by high 'R' (16, 32, 64, 128) /low nibble 'S' (1, 2, 4, 8)
% trigger = high nibble* 16 + low nibble .... note S will never be >15

% Reconstruct triggers, then epoch on every SOUND_ONSET code (a main session only contains its
% own two: 72/73 or 75/76; the extra names are harmless)
Triggers = {'71','72','73','74','75','76'};
EEG = reconstruct_split_triggers(EEG, 'prefix', '', 'triggerLog', triggerCodes);

% Append eye channels by mapping EyeLink time -> EEG samples (same triggers)
% Read EyeLink MSG times from this run's .asc (numeric messages only: the text markers
% SIM_REMINDER_* are skipped by the regexp, as they must be, since they have no EEG pulse)
if ~exist(runFiles.eyeAsc, 'file')
    error('EyeLink .asc not found for %s: %s', runFiles.tag, runFiles.eyeAsc);
end
fid = fopen(runFiles.eyeAsc); raw = textscan(fid, '%s', 'Delimiter','\n', 'Whitespace',''); fclose(fid);
lines = raw{1};
msgMask = startsWith(strtrim(lines), 'MSG');
msgTok  = regexp(lines(msgMask), '^MSG\s+(\d+)\s+(\d+)\s*$', 'tokens', 'once');
msgTok  = msgTok(~cellfun(@isempty, msgTok));
elMsgTime = cellfun(@(c) str2double(c{1}), msgTok);   % EyeLink ms
elMsgCode = cellfun(@(c) str2double(c{2}), msgTok);   % full code (already 8-bit here)

% EEG events for the reconstructed triggers
eegLat = nan(numel(EEG.event),1); eegCode = nan(numel(EEG.event),1);
for i = 1:numel(EEG.event)
    v = str2double(string(EEG.event(i).type));   % '71'->71, 71->71, 'S 7'/'boundary'->NaN
    if isscalar(v) && ~isnan(v) && v > 0
        eegCode(i) = v;
        eegLat(i)  = EEG.event(i).latency;
    end
end
eegLat = eegLat(~isnan(eegCode)); eegCode = eegCode(~isnan(eegCode));

% Sanity: same count + same code sequence (task log, EyeLink messages, EEG triggers)
fprintf('Triggers: task log %d | EyeLink MSG %d | EEG %d\n', numel(triggerCodes), numel(elMsgCode), numel(eegCode));
assert(numel(elMsgCode) == numel(eegCode), ...
    'EyeLink MSGs (%d) != EEG triggers (%d).', numel(elMsgCode), numel(eegCode));
assert(isequal(elMsgCode(:), eegCode(:)), 'Trigger code sequences differ between EyeLink and EEG.');
if numel(triggerCodes) ~= numel(eegCode) || ~isequal(triggerCodes(:), eegCode(:))
    warning('EEG trigger sequence differs from the task log (%d vs %d codes). Check reconstruct_split_triggers output.', numel(eegCode), numel(triggerCodes));
end
ab = polyfit(elMsgTime(:), eegLat(:), 1);
fprintf('EyeLink->EEG map: slope %.6f samp/ms (expect ~%.3f), resid %.2f samp\n', ...
    ab(1), EEG.srate/1000, std(eegLat(:) - polyval(ab, elMsgTime(:))));
sampMask = ~cellfun(@isempty, regexp(lines, '^\d+\s', 'once'));   % starts with digits + space
cand = lines(sampMask);

vals = cellfun(@(s) sscanf(s, '%f', 7), cand, 'UniformOutput', false);
good = cellfun(@numel, vals) == 7;           % keep only rows that yielded all 7 numbers
if ~all(good)
    fprintf('(e) dropped %d non-sample lines that slipped through the mask.\n', sum(~good));
end
M = cell2mat(vals(good)')';                   % Nsamp x 7

elSampTime = M(:,1);
eyeData    = M(:,2:7)';            % 6 x Nsamp : L_X L_Y L_AREA R_X R_Y R_AREA
eyeLabels  = {'L_GAZE_X','L_GAZE_Y','L_PUPIL','R_GAZE_X','R_GAZE_Y','R_PUPIL'};

% Place each EyeLink sample on the EEG sample grid, then resample to EEG.pnts
eyeSampPos = polyval(ab, elSampTime);                 % fractional EEG-sample index per eye sample
eegGrid    = 1:EEG.pnts;
eyeOnEEG   = zeros(6, EEG.pnts);
for ch = 1:6
    v = eyeData(ch,:);  v(v==0) = NaN;                % EyeLink stores blinks as 0 -> NaN
    eyeOnEEG(ch,:) = interp1(eyeSampPos, v, eegGrid, 'linear', NaN);
end

% Append as new channels
nEEGch = size(EEG.data,1);
EEG.data(nEEGch+1:nEEGch+6, :) = eyeOnEEG;
EEG.nbchan = size(EEG.data,1);
for ch = 1:6
    EEG.chanlocs(nEEGch+ch).labels = eyeLabels{ch};
    EEG.chanlocs(nEEGch+ch).type   = 'EYE';
end
EEG = eeg_checkset(EEG);

% Epoch (eye channels ride along), then tag channel types and append Cz placeholder
EEG = pop_epoch(EEG, Triggers, epochWindow, 'newname','Epochs','epochinfo','yes');

for ii = 1:63, EEG.chanlocs(ii).type = 'EEG'; EEG.chanlocs(ii).urchan = ii; end
EEG.chanlocs(64).type = 'ECG';
EEG = pop_chanedit(EEG, 'append', EEG.nbchan, ...
        'changefield', {EEG.nbchan+1, 'labels','Cz','type','EEG'});

% Save
EEG = eeg_checkset(EEG);
[ALLEEG, EEG, CURRENTSET] = eeg_store([], EEG);   % keep an active dataset (don't blank ALLEEG)
eeglab redraw

fnEpoched = fullfile(outputDir,[filePrefix '_EEGeyerawEpoched.mat']);
save(fnEpoched, 'EEG', '-v7.3');
fprintf('epoched data saved for subject %s (%s): %d epochs\n', subnoStr, runFiles.tag, EEG.trials);

%% ─────────────────────────   Reject epoch/interpolate channels  ─────────────────────────   %%

% First pass: look through channels and list out in subject_EEG_cleaning.m noisy channels/trials to reject

% SECOND PASS ONLY: comes after ICA and filter, wil add new channels to reject (renumbered to original), and re-run this section with rawEpoched file
load(fullfile(outputDir,[filePrefix '_EEGeyerawEpoched.mat']))
if sum(~cellfun(@isempty,{EEG.chanlocs.theta})) < 10
    EEG = pop_chanedit(EEG, 'lookup', 'standard-10-5-cap385.elp');
    EEG = eeg_checkset(EEG);
end
%%
% per-subject AND per-run channels to interpolate, epochs to reject, and ICA comps to reject.
% Bad epochs differ between runs, so subject_EEG_cleaning takes the run tag as 2nd argument
% ('training' / 'session1' / 'session2'). Falls back to the old one-argument form with a warning.
try
    [to_interp, to_reject, ~] = subject_EEG_cleaning(subjectID, runFiles.tag);
catch err
    if ~contains(err.message, 'Too many input arguments'), rethrow(err); end
    warning('subject_EEG_cleaning(subjectID) has no run-tag argument yet: the same lists are used for every run of %s. Add a 2nd argument (''training'' / ''session1'' / ''session2'').', subjectID);
    [to_interp, to_reject, ~] = subject_EEG_cleaning(subjectID);
end

epochNumbers = 1:EEG.trials;
epochNumbers(to_reject)=[];

%Interpolate bad channels
badchans=[];
if ~isempty(to_interp)
    for xi=1:size(to_interp,2)
        for ei=1:63
            if strmatch(EEG.chanlocs(ei).labels,to_interp{xi})
               badchans(xi)=ei;
            end
        end
    end
    EEG.data=double(EEG.data);
    EEG = pop_interp(EEG,badchans,'spherical');
end

% Reject bad epochs
if ~isempty(to_reject)
    binarized=zeros(1,EEG.trials);
    binarized(to_reject)=1;
    EEG = pop_rejepoch(EEG,binarized,0);
end


% NOW re-ref - after interpolation (old ref: Cz). Exclude ECG + eye channels.

excl = find(ismember({EEG.chanlocs.type},{'ECG','EYE'}));
EEG = pop_reref(EEG, [], 'exclude', excl, ...
    'refloc', struct('labels',{'Cz'},'type',{'EEG'},'theta',{0},'radius',{0}, ...
    'X',{0},'Y',{0},'Z',{1},'sph_theta',{0},'sph_phi',{90},'sph_radius',{1}, ...
    'urchan',{find(strcmpi({EEG.chanlocs.labels},'Cz'))},'ref',{''}));
% Add missing info to chanlocs (type and urchan)
beep

%% ─────────────────────────  Save cleaned data & rejected channels and epochs  ───────────────────────── %%
fn = fullfile(outputDir,[filePrefix '_EEGeyeCLEANED.mat']);

save(fn,'EEG','epochNumbers','-v7.3');
fprintf('cleaned data saved for subject %s (%s)!\n', subnoStr, runFiles.tag);

% save rejected epochs and channels:
fn=fullfile(outputDir,[filePrefix  '_rejectedEpochsAndChannels']);
save(fn,'to_interp','to_reject','epochNumbers', '-v7.3');

beep

%% ────────────────────────────────────  Run ICA   ──────────────────────────────────────────────────────── %%
%Ctrl Enter, Ignore popup box
% ICA -- Use separate script (batchICA) if running multiple subjects at once (recommended)

%this may take 10-15 minutes. Do not interrupt ICA.
EEG = pop_runica(EEG,'icatype','runica','chanind',find(strcmpi({EEG.chanlocs.type},'EEG')));

fn=fullfile(outputDir,[filePrefix ,'_EEGeyeICA.mat']);
save(fn,'EEG','epochNumbers','-v7.3');
fprintf('ICA saved for subject %s (%s)!\n', subnoStr, runFiles.tag);

beep

%% ─────────────────────────   Manually inspect components ───────────────────────── %%
% Often reject 2-5 components
% Need to re-do in second pass!

if sum(~cellfun(@isempty,{EEG.chanlocs.theta})) < 10
    EEG = pop_chanedit(EEG, 'lookup', 'standard-10-5-cap385.elp');
    EEG = eeg_checkset(EEG);
end

% inspect ALL component scalp maps (blinks are gradients from front to back, and saccades from the side)
nComp = size(EEG.icawinv, 2);
pop_selectcomps(EEG, 1:nComp);

% Can also look at time domain (deflection) and spectrum (concentration at
% low frequency) for individual component broad hump in 10-20 Hz range
component= 4;
pop_prop(EEG, 0, component)

%% ─────────────────────────────────  Reject ICA  ───────────────────────────────────── %%
% insert component number and re-run subject function (per run, see above)
try
    [~, ~, to_ICAreject] = subject_EEG_cleaning(subjectID, runFiles.tag);
catch err
    if ~contains(err.message, 'Too many input arguments'), rethrow(err); end
    [~, ~, to_ICAreject] = subject_EEG_cleaning(subjectID);
end

EEG = pop_subcomp(EEG, to_ICAreject, 0);
EEG = eeg_checkset( EEG );

%remove eye channles
EEG = pop_select(EEG, 'nochannel', find(strcmpi({EEG.chanlocs.type},'EYE')));

fn=fullfile(outputDir,[filePrefix '_EEGeyeICAxNoEye.mat']);
save(fn,'EEG','epochNumbers','-v7.3');
fprintf('EEG data with eye channels removed saved for subject %s (%s)!\n', subnoStr, runFiles.tag);
beep
%% ─────────────────────────────────   Filtering  ─────────────────────────────────   %%

dims=size(EEG.data);
clear FEEDBACK
for i=1:dims(3)
    FEEDBACK(:,:,i)=EEG.data(:,:,i);
end

% Filter
dims = size(FEEDBACK);
FILT=eegfilt_JFC(FEEDBACK,EEG.srate,[],30); % eegfilt % low pass
%FILT=eegfilt_JFC(FILT,EEG.srate,.1,[]); % eegfilt % high pass
FILT_FB=reshape(FILT,dims(1),dims(2),dims(3));
%FILT=[];
EEG.data = FILT_FB;
fn=fullfile(outputDir,[filePrefix,'_FILT_STIM.mat']);
save(fn,'EEG','epochNumbers','-v7.3');
fprintf('filtered data saved for subject %s (%s)!\n', num2str(subno), runFiles.tag);
beep


%% ──────────────────────────────────── Second Pass Cleaning  ────────────────────────────────────  %%
% Checking Signal RMS, usually higher = more noise
%% Checking Signal RMS, usually higher = more noise
% Bar figures use new trial number so need to convert back to original trial number before second pass (below)
% Some posterior channels (e.g. PO8, PO7, other Ps and other Os) may have large alpha signals that look like noise here
% look for outliers in voltage and trials (aim is to flatten response)

clear maxMeans maxChange maxChanMeans

eegCh = find(strcmpi({EEG.chanlocs.type},'EEG'));   % scalp + Cz, excludes ECG (and any non-EEG)

for i = 1:numel(eegCh)
    chanLabs(i) = convertCharsToStrings(EEG.chanlocs(eegCh(i)).labels);
end

channelMeans = rms(rms(EEG.data(eegCh,:,:),3),2);
[maxChanMeans(:,1),maxChanMeans(:,2)] = sortrows(channelMeans);
figure
subplot(3,3,1)
bar(maxChanMeans(:,1))
xticks(1:numel(eegCh))
xticklabels(chanLabs(maxChanMeans(:,2)))
title("Channels by Voltage RMS")

trialMeans = squeeze(rms(rms(EEG.data(eegCh,:,:),2),1))';
subplot(3,3,2)
[maxMeans(:,1),maxMeans(:,2)] = sortrows(trialMeans');
bar(maxMeans(:,1))
xticks(1:length(epochNumbers))
xticklabels(maxMeans(:,2))
title("Trials by Voltage RMS")

subplot(3,3,3)
topoplot(channelMeans(:,1),EEG.chanlocs(eegCh));

reFILT=eegfilt_JFC(EEG.data(eegCh,:,:),EEG.srate,12,[]); % eegfilt % high pass @ 12 hz to catch HF noise
reFILT=reshape(reFILT,numel(eegCh),size(EEG.data,2),size(EEG.data,3));

channelMeans = rms(rms(reFILT,3),2);
[maxChanMeans(:,1),maxChanMeans(:,2)] = sortrows(channelMeans);
subplot(3,3,4)
bar(maxChanMeans(:,1))
xticks(1:numel(eegCh))
xticklabels(chanLabs(maxChanMeans(:,2)))
title("(hi freq) Channels by Voltage RMS")

trialMeans = squeeze(rms(rms(reFILT,2),1))';
subplot(3,3,5)
[maxMeans(:,1),maxMeans(:,2)] = sortrows(trialMeans');
bar(maxMeans(:,1))
xticks(1:length(epochNumbers))
xticklabels(maxMeans(:,2))
title("(hi freq) Trials by Voltage RMS")

subplot(3,3,6)
topoplot(channelMeans(:,1),EEG.chanlocs(eegCh));

reFILT=eegfilt_JFC(EEG.data(eegCh,:,:),EEG.srate,[],4); % eegfilt % low  pass @ 4 hz to catch LF  noise
reFILT=reshape(reFILT,numel(eegCh),size(EEG.data,2),size(EEG.data,3));

channelMeans = rms(rms(reFILT,3),2);
[maxChanMeans(:,1),maxChanMeans(:,2)] = sortrows(channelMeans);
subplot(3,3,7)
bar(maxChanMeans(:,1))
xticks(1:numel(eegCh))
xticklabels(chanLabs(maxChanMeans(:,2)))
title("(lo freq) Channels by Voltage RMS")

trialMeans = squeeze(rms(rms(reFILT,2),1))';
subplot(3,3,8)
[maxMeans(:,1),maxMeans(:,2)] = sortrows(trialMeans');
bar(maxMeans(:,1))
xticks(1:length(epochNumbers))
xticklabels(maxMeans(:,2))
title("(lo freq) Trials by Voltage RMS")

subplot(3,3,9)
topoplot(channelMeans(:,1),EEG.chanlocs(eegCh));


% disp(maxChange(end-9:end)')
% xticklabels(EEG.chanlocs.labels{1:64})
xtickangle(45)

figure
imagesc(squeeze(rms(EEG.data(eegCh,:,:),2)))
colorbar
%% Clear var newRejects, enter into newRejects epochs that contain extreme voltage fluctuations during critical epochs, Ctrl Enter, enter the numbers into the Second line of the to-reject matrix for that particular subject
% start script over and run all cells in script THROUGH the filter cell

% Write numbers of epochs containing extreme voltage fluctuations (numbering of the CURRENT dataset):

 secRuntoReject =[]; %  WRITE NEW REJECTED EPOCHS HERE (e.g. [17, 160:164, 171, 176])
% this code gets the epoch numbers from the original dataset (before rejecting).
origEpochNumb = []; % DON'T ENTER ANYTHING HERE
for j = 1:size(secRuntoReject,2)
    origEpochNumb = cat(2,origEpochNumb,epochNumbers(secRuntoReject(j)));
end

disp(['Enter these numbers back into subject_EEG_cleaning under to_reject for ' subjectID ' / ' runFiles.tag ' (add to existing bad epochs)']);

% ADD THE NUMBERS THAT GET DISPLAYED IN COMMAND LINE TO subject_EEG_cleaning
% (where you added epoch numbers from first pass)
disp(num2str(origEpochNumb));
% DON'T FORGOT TO ADD 2ND PASS EPOCHS TO subject_EEG_cleaning AND RE-RUN *through* FILTERING
% When you're all done, FILT_FB file should be most recently saved

%% save final preprocessed file
fn = runFiles.finalpreproc;      % <id>_EEG_finalpreproc_session1 / _session2 / _training (what effort_erp loads)
save(fn,'EEG','epochNumbers','-v7.3');
fprintf('Saved final preproc file for subject %s (%s): %s\n', subjectID, runFiles.tag, fn);

