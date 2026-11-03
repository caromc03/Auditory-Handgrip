function [EEG, rec, epochRun, epochInRun] = effort_eeg_epoch(EEG, runLog, autoRuns, epochWindow, rec, hb)
% effort_eeg_epoch  Reconstruct triggers, append EyeLink channels, epoch around every sound onset (step 4).
%
%   [EEG, rec, epochRun, epochInRun] = effort_eeg_epoch(EEG, runLog, autoRuns, epochWindow, rec)
%
%   EEG          continuous, high-pass filtered dataset (pop_loadbv + pop_eegfiltnew), 63 scalp + ECG
%   runLog       from effort_eeg_runlog
%   autoRuns     true = if the EEG does not match the logs with training included, retry without it
%   epochWindow  [-2 2] s around sound onset
%   rec          struct with subjectID, rawVhdr, tag, prov; comes back with runs, runTags, nTriggers,
%                nSoundOnsets (the bookkeeping saved with every later file)
%   epochRun     run number of each epoch (original numbering of the recording), column
%   epochInRun   position of each epoch among its run's sound onsets, column
%
% Trigger codes (mergedTask_eventCode): code = BASE + combo, combo = (effortIdx-1)*3 + subblockIdx
% Effort LOW = 1, HIGH = 2;  subblock RANDOM = 1, CHANGEPOINT = 2, ODDBALL = 3
%
%   combo         | LOW EFFORT | HIGH EFFORT |
%   RANDOM        |      1     |      4      |   (training run only)
%   CHANGEPOINT   |      2     |      5      |
%   ODDBALL       |      3     |      6      |
%
%   MAIN BLOCK START   10 + subblockIdx  -> 12 CHANGEPOINT, 13 ODDBALL
%   MAIN BLOCK END     20 + subblockIdx  -> 22, 23
%   TRAINING START     100,  TRAINING END 101
%   SUBBLOCK START     30 + combo        SUBBLOCK END         40 + combo
%   EFFORT CUE         50 + combo        THRESHOLD CROSSING   60 + combo
%   SOUND ONSET        70 + combo   -> 71/74 training (RANDOM); a main session has one environment with
%                                      both effort levels: 72/75 (CHANGEPOINT) or 73/76 (ODDBALL)
%   LOCALIZATION CLICK 80 + combo        PREDICTION CLICK     90 + combo
%   LOCALIZATION ONSET 110 + combo       PREDICTION ONSET     120 + combo
%
% Parallel port: the high nibble (16, 32, 64, 128) arrives as an 'R' marker and the low nibble (1, 2, 4,
% 8) as an 'S' marker, so S is never > 15 and code = 16 * high nibble + low nibble. If a nibble is zero
% only one marker appears. reconstruct_split_triggers recombines them, guided by the task log.
%
% Known hardware glitch (sub002, sub004): the very first pulse of a recording can lose its S marker, so
% TRAINING_START (100 = R 6 + S 4) reconstructs as 96. local_triggers repairs exactly that signature
% (equal counts, a single mismatch at position 1, same high nibble, zero low nibble, not a sound-onset
% code), warns, and records it in rec.triggerRepair. Anything else still stops with an error. The real
% fix is routing all 8 trigger lines to one amplifier input.

soundCodes = 71:76;                                                   % every SOUND_ONSET code
Triggers   = arrayfun(@num2str, soundCodes, 'UniformOutput', false);  % {'71',...,'76'} for pop_epoch
subjectID  = rec.subjectID;

% ---- 1. triggers: rebuild the split markers against the task logs, slice the trigger list per run ----
[EEG, runLog, trig] = local_triggers(EEG, runLog, autoRuns, subjectID);
runsInEEG = [runLog.run];

% ---- 2. eye channels: each run's EyeLink .asc mapped onto the EEG sample grid, appended as channels ----
EEG = local_eyechannels(EEG, runLog, trig, subjectID);

% ---- 3. epoch on every sound onset, tracing each epoch back to its run ----
% Each sound-onset event is tagged with its index in the recording (sndIdx) before epoching, so every
% epoch is traced back even if pop_epoch drops one (e.g. a boundary inside the window).
isSnd  = ismember(trig.code, soundCodes);
sndPos = find(isSnd);                                   % position in the trigger list
[EEG.event.sndIdx] = deal(NaN);
for j = 1:numel(sndPos), EEG.event(trig.idx(sndPos(j))).sndIdx = j; end
sndRun   = trig.runOf(sndPos);                          % run of each sound onset
sndInRun = zeros(size(sndRun));
for r = runsInEEG, m = sndRun == r; sndInRun(m) = 1:sum(m); end
nSoundPerRun = arrayfun(@(r) sum(sndRun == r), runsInEEG);

[EEG, rec.cardiacEvents] = effort_eeg_hbevents(EEG, hb);

EEG = pop_epoch(EEG, Triggers, epochWindow, 'newname', 'Epochs', 'epochinfo', 'yes');

epochSnd = nan(EEG.trials, 1);
for k = 1:EEG.trials
    lat = EEG.epoch(k).eventlatency; if iscell(lat), lat = cell2mat(lat); end
    si  = EEG.epoch(k).eventsndIdx;  if iscell(si),  si  = cell2mat(si);  end
    c = find(~isnan(si));
    if isempty(c), error('Epoch %d has no sound-onset event.', k); end
    [~, mi] = min(abs(lat(c)));                         % the time-locking sound (t = 0)
    epochSnd(k) = si(c(mi));
end
epochRun   = sndRun(epochSnd);                          % column, one entry per epoch
epochInRun = sndInRun(epochSnd);
if EEG.trials < numel(sndPos)
    warning('%s: pop_epoch kept %d of %d sound onsets (dropped sound onsets: %s).', subjectID, ...
        EEG.trials, numel(sndPos), mat2str(setdiff(1:numel(sndPos), epochSnd)));
end
for i = 1:numel(runLog)
    fprintf('%s %-9s: %d epochs = epochs %d to %d of the recording (use these numbers in subject_EEG_cleaning)\n', ...
        subjectID, runLog(i).tag, sum(epochRun == runLog(i).run), ...
        find(epochRun == runLog(i).run, 1), find(epochRun == runLog(i).run, 1, 'last'));
end

% ---- 4. channel types (63 scalp + ECG + 6 eye) and the Cz placeholder (the online reference, re-created at re-referencing) ----
nScalp = 63;
assert(EEG.nbchan == nScalp + 1 + 6, '%s: expected %d channels here (63 scalp + ECG + 6 eye), found %d.', subjectID, nScalp + 7, EEG.nbchan);
if ~any(contains(upper(EEG.chanlocs(nScalp+1).labels), {'ECG', 'EKG'}))
    warning('%s: channel %d is labelled ''%s'' but is being tagged as the ECG channel. Check the montage.', ...
        subjectID, nScalp+1, EEG.chanlocs(nScalp+1).labels);
end
for ii = 1:nScalp, EEG.chanlocs(ii).type = 'EEG'; EEG.chanlocs(ii).urchan = ii; end
EEG.chanlocs(nScalp+1).type = 'ECG';
EEG = pop_chanedit(EEG, 'append', EEG.nbchan, 'changefield', {EEG.nbchan+1, 'labels', 'Cz', 'type', 'EEG'});
EEG = eeg_checkset(EEG);

rec.runs = runsInEEG; rec.runTags = {runLog.tag}; rec.nTriggers = trig.nTrig; rec.nSoundOnsets = nSoundPerRun;
rec.triggerRepair = trig.repair;                        % [] when nothing was repaired
end


function [EEG, runLog, trig] = local_triggers(EEG, runLog, autoRuns, subjectID)
% Reconstruct the split R/S markers using the concatenated task logs of the runs in the recording.
% The EEG must contain exactly that sequence; in auto mode a failed match is retried without the training
% run. Returns the numeric trigger list in time order (idx into EEG.event, code, latency), the per-run
% slices (runStart, runEnd, nTrig) and the run of every trigger (runOf).
EEGraw  = EEG;                                 % events untouched, so the reconstruction can be redone
tryRuns = {1:numel(runLog)};
if autoRuns && runLog(1).run == 0 && numel(runLog) > 1, tryRuns{end+1} = 2:numel(runLog); end
matched = false;
repair  = [];                                  % filled only if the first-pulse glitch is repaired
for t = 1:numel(tryRuns)
    sel = tryRuns{t};
    triggerCodes = vertcat(runLog(sel).codes);
    try
        EEG = reconstruct_split_triggers(EEGraw, 'prefix', '', 'triggerLog', triggerCodes);
    catch err
        warning('reconstruct_split_triggers failed for %s: %s', strjoin({runLog(sel).tag}, '+'), err.message);
        continue
    end
    % numeric trigger events of the reconstructed stream, in time order ('boundary', 'S 7' etc. skipped)
    n = numel(EEG.event); idx = nan(n,1); code = nan(n,1); lat = nan(n,1);
    for i = 1:n
        v = str2double(string(EEG.event(i).type));   % '71'->71, 71->71, 'S 7'/'boundary'->NaN
        if isscalar(v) && ~isnan(v) && v > 0
            idx(i) = i; code(i) = v; lat(i) = EEG.event(i).latency;
        end
    end
    keep = ~isnan(code); idx = idx(keep); code = code(keep); lat = lat(keep);
    [lat, ord] = sort(lat); idx = idx(ord); code = code(ord);
    fprintf('Trigger match (%s): task log %d | EEG %d\n', strjoin({runLog(sel).tag}, '+'), numel(triggerCodes), numel(code));
    if isequal(triggerCodes(:), code(:)), matched = true; break; end

    % ---- known hardware glitch: the first pulse of the recording lost its S (low-nibble) marker ----
    % Repair only this exact signature: equal counts, a single mismatch and it is position 1, same high
    % nibble, zero low nibble in the EEG while the log has a non-zero one, and not a sound-onset code.
    % Everything else falls through to the report below and, if no attempt matches, to the error.
    if numel(triggerCodes) == numel(code)
        bad  = find(triggerCodes(:) ~= code(:));
        exp1 = triggerCodes(1); got1 = code(1);
        if isequal(bad, 1) && floor(exp1/16) == floor(got1/16) && mod(got1, 16) == 0 && mod(exp1, 16) ~= 0 ...
                && ~ismember(exp1, 71:76)
            warning(['%s: the first trigger of the recording reconstructed as %d instead of %d: the S marker of the ' ...
                     'first pulse is missing (known hardware glitch). Restored from the task log; recorded in rec.triggerRepair.'], ...
                     subjectID, got1, exp1);
            code(1) = exp1;
            if ischar(EEG.event(idx(1)).type), EEG.event(idx(1)).type = num2str(exp1); else, EEG.event(idx(1)).type = exp1; end
            repair = struct('position', 1, 'expected', exp1, 'reconstructed', got1, 'runTag', runLog(sel(1)).tag, ...
                            'note', 'S marker of the first pulse of the recording missing; low nibble restored from the task log');
            matched = true; break
        end
    end

    % ---- otherwise say where the sequences differ ----
    nComp = min(numel(triggerCodes), numel(code));
    bad   = find(triggerCodes(1:nComp) ~= code(1:nComp));
    fprintf('   %d mismatching position(s) among the first %d; first ones: %s\n', numel(bad), nComp, mat2str(bad(1:min(5, end))'));
    if numel(code) == numel(triggerCodes) - 1 && isequal(triggerCodes(2:end), code(:)) && floor(triggerCodes(1)/16) == 0
        fprintf(['   The EEG equals the task log from its 2nd trigger on: the first trigger (code %d, carried by the S line alone) ' ...
                 'seems to be missing entirely. Same first-pulse glitch, not repaired automatically yet.\n'], triggerCodes(1));
    end
end
if ~matched
    error(['%s: EEG trigger sequence does not match the task logs of %s. The run split depends on it, ' ...
           'so fix this first (set runsInEEG to the runs actually in the recording, or check ' ...
           'reconstruct_split_triggers).'], subjectID, strjoin({runLog.tag}, '+'));
end
if numel(sel) < numel(runLog)
    warning('%s: the EEG does not contain the %s run; continuing with %s.', subjectID, ...
        strjoin({runLog(setdiff(1:numel(runLog), sel)).tag}, '+'), strjoin({runLog(sel).tag}, '+'));
    runLog = runLog(sel);
end
nTrig  = arrayfun(@(r) numel(r.codes), runLog);
runEnd = cumsum(nTrig); runStart = runEnd - nTrig + 1;
trig = struct('idx', idx, 'code', code, 'lat', lat, 'nTrig', nTrig, 'runStart', runStart, 'runEnd', runEnd, ...
              'runOf', repelem([runLog.run]', nTrig(:)), 'repair', repair);
end


function EEG = local_eyechannels(EEG, runLog, trig, subjectID)
% Map each run's EyeLink .asc onto the EEG sample grid (one clock fit per run) and append the six eye
% signals as channels of type 'EYE'. MSG lines carry the same numeric codes as the EEG triggers (the text
% markers SIM_REMINDER_* have no pulse and are skipped by the regexp). A run without an .asc, or whose
% messages do not match its EEG triggers, is left NaN with a warning: the eye channels only serve to
% judge ICA components.
eyeLabels = {'L_GAZE_X','L_GAZE_Y','L_PUPIL','R_GAZE_X','R_GAZE_Y','R_PUPIL'};
eegGrid   = 1:EEG.pnts;
eyeOnEEG  = nan(6, EEG.pnts);
for i = 1:numel(runLog)
    idx = trig.runStart(i):trig.runEnd(i);              % this run's EEG triggers
    if exist(runLog(i).eyeAsc, 'file') ~= 2
        warning('%s %s: EyeLink .asc not found (%s); eye channels left NaN for this run.', subjectID, runLog(i).tag, runLog(i).eyeAsc);
        continue
    end
    fid = fopen(runLog(i).eyeAsc); raw = textscan(fid, '%s', 'Delimiter', '\n', 'Whitespace', ''); fclose(fid);
    lines  = raw{1};
    msgTok = regexp(lines(startsWith(strtrim(lines), 'MSG')), '^MSG\s+(\d+)\s+(\d+)\s*$', 'tokens', 'once');
    msgTok = msgTok(~cellfun(@isempty, msgTok));
    elMsgTime = cellfun(@(c) str2double(c{1}), msgTok);   % EyeLink ms
    elMsgCode = cellfun(@(c) str2double(c{2}), msgTok);   % full code (already 8-bit here)
    fprintf('%s %s: EyeLink MSG %d | EEG triggers %d\n', subjectID, runLog(i).tag, numel(elMsgCode), numel(idx));
    if numel(elMsgCode) ~= numel(idx) || ~isequal(elMsgCode(:), trig.code(idx))
        warning('%s %s: EyeLink messages do not match the EEG triggers of this run; eye channels left NaN.', subjectID, runLog(i).tag);
        continue
    end
    ab = polyfit(elMsgTime(:), trig.lat(idx), 1);        % EyeLink clock -> EEG sample index
    fprintf('   EyeLink->EEG map: slope %.6f samp/ms (expect ~%.3f), resid %.2f samp\n', ...
        ab(1), EEG.srate/1000, std(trig.lat(idx) - polyval(ab, elMsgTime(:))));

    % sample lines: <time> L_X L_Y L_AREA R_X R_Y R_AREA ... (missing values are written as '.', read as NaN)
    cand = lines(~cellfun(@isempty, regexp(lines, '^\d+\s', 'once')));   % starts with digits + space
    cand = regexprep(cand, '(?<=\s)\.(?=\s)', 'NaN');
    vals = cellfun(@(s) sscanf(s, '%f', 7), cand, 'UniformOutput', false);
    good = cellfun(@numel, vals) == 7;                  % keep only rows that yielded all 7 numbers
    if ~all(good), fprintf('   dropped %d lines that start with digits but are not 7-column samples.\n', sum(~good)); end
    M = cell2mat(vals(good)')';                         % Nsamp x 7
    if size(M,1) < 2
        warning('%s %s: no usable sample lines in the .asc (expects binocular lines: time L_X L_Y L_P R_X R_Y R_P); eye channels left NaN.', subjectID, runLog(i).tag);
        continue
    end
    % interp1 needs unique, increasing sample times: keep the first line of each timestamp, in time order
    nBack = sum(diff(M(:,1)) < 0);
    [tEye, iu] = unique(M(:,1));
    nDup = size(M,1) - numel(tEye);
    if nDup > 0 || nBack > 0
        fprintf('   %d duplicate-timestamp and %d out-of-order sample lines handled (%d samples kept, median step %.2f ms).\n', ...
            nDup, nBack, numel(tEye), median(diff(tEye)));
    end
    M    = M(iu,:);
    pos  = polyval(ab, tEye);                           % fractional EEG-sample index per eye sample
    span = eegGrid >= pos(1) & eegGrid <= pos(end);     % only the EEG samples this run covers
    for ch = 1:6
        v = M(:,ch+1)';  v(v==0) = NaN;                 % EyeLink stores blinks as 0 -> NaN
        eyeOnEEG(ch, span) = interp1(pos, v, eegGrid(span), 'linear', NaN);
    end
end
nEEGch = size(EEG.data, 1);
EEG.data(nEEGch+1:nEEGch+6, :) = eyeOnEEG;
EEG.nbchan = size(EEG.data, 1);
for ch = 1:6
    EEG.chanlocs(nEEGch+ch).labels = eyeLabels{ch};
    EEG.chanlocs(nEEGch+ch).type   = 'EYE';
end
EEG = eeg_checkset(EEG);
end
