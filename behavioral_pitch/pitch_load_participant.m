function B = pitch_load_participant(paths)
% PITCH_LOAD_PARTICIPANT  Load one participant of the pitch task into one common format.
%
%   B = pitch_load_participant(paths)        paths = effort_auditory_paths('P001')
%
% Reads every results file found in paths.pitch.rawBehavior:
%   *.csv            online version (one file per run; a person may have one file with everything
%                    or separate files for practice / session 1 / session 2)
%   *_grip_*.mat     lab version: <id>_grip_training.mat, _session1.mat, _session2.mat
% The original file names do not matter: the FOLDER (P001, P002, ...) is the participant.
%
% Rounds kept
%   online : every round with an answer
%   lab    : successful rounds in which the note was played once (success, soundPlayed,
%            nSoundsPlayed <= 1), as in the angle-task scripts. LOW / HIGH effort labels are kept
%            in B.effortType but not used by the pitch behavior scripts.
% If two files contain the same block (same session and subblock), the first file (by name) is
% used and the other one is listed as skipped.
%
% Output B: struct of N x 1 columns, sorted by session -> subblock -> round, plus run information.
%   phase {'TRAINING','MAIN'}, isMain, sessionNum (0 = practice, 1, 2), style {'RANDOM',
%   'CHANGEPOINT','ODDBALL'}, subblock (unique number: 10 * sessionNum + subblock in the session),
%   trialIndex, soundSemi, latentMeanSemi, isEvent (shift or stray on this round), isChangePoint,
%   isOddball, sinceEvent (rounds since the last event in the subblock, 0 = the event, NaN before
%   the first), reportSemi, firstKeySemi, perceptualError, firstKeyError, nKeysReport, reportRT,
%   predAsked, predSemi, predTargetSemi, predictionError, predRT, feedbackShown, paused, effortType
%   label, source ('online' / 'lab'), taskVersion, maxKeys (0 = no limit), condition ('no limit' /
%   '3 tries' ...), originalId, files, skippedFiles, n
% ALL ERRORS ARE "ANSWER MINUS TRUE NOTE" in semitones (the convention stored by the pitch task):
%   perceptualError = reportSemi - soundSemi          positive = reproduced too high
%   firstKeyError   = firstKeySemi - soundSemi        (first key clicked while reproducing)
%   predictionError = predSemi - predTargetSemi       prediction minus the note that came next
% (the angle-task scripts used true minus answer).

assert(isfield(paths, 'pitch') && isfield(paths.pitch, 'rawBehavior'), ...
    'pitch_load_participant: paths.pitch is missing; use the effort_auditory_paths.m that has the pitch block.');
folder = paths.pitch.rawBehavior;
label  = paths.pitch.label;
if ~exist(folder, 'dir')
    error('pitch_load_participant: folder not found: %s', folder);
end

%% Find the files
csvs = dir(fullfile(folder, '*.csv'));
mats = dir(fullfile(folder, '*_grip_*.mat'));
files = {}; kinds = {};
names = sort({csvs.name});
for i = 1:numel(names)
    if names{i}(1) == '.', continue; end                       % hidden files
    files{end + 1} = fullfile(folder, names{i}); kinds{end + 1} = 'online'; %#ok<AGROW>
end
names = sort({mats.name});
for i = 1:numel(names)
    low = lower(names{i});
    if names{i}(1) == '.' || ~isempty(strfind(low, 'backup')) || ~isempty(strfind(low, 'merged')) %#ok<STREMP>
        continue;
    end
    files{end + 1} = fullfile(folder, names{i}); kinds{end + 1} = 'lab'; %#ok<AGROW>
end
if isempty(files)
    error('pitch_load_participant: no results files (*.csv or *_grip_*.mat) in %s', folder);
end

%% Read and convert each file
parts = {}; used = {}; skipped = {};
for i = 1:numel(files)
    if strcmp(kinds{i}, 'online')
        C = pitch_read_csv(files{i});
    else
        C = pitch_read_lab_mat(files{i});
    end
    if ~isfield(C, 'soundSemi') || ~isfield(C, 'perceptualReportSemi')
        fprintf('  skipped (not a pitch-task results file): %s\n', files{i});
        skipped{end + 1} = files{i}; %#ok<AGROW>
        continue;
    end
    R = local_standardize(C, kinds{i}, files{i});
    if R.n == 0
        fprintf('  skipped (no usable rounds): %s\n', files{i});
        skipped{end + 1} = files{i}; %#ok<AGROW>
        continue;
    end
    parts{end + 1} = R; used{end + 1} = files{i}; %#ok<AGROW>
end
if isempty(parts)
    error('pitch_load_participant: no usable pitch-task rounds in %s', folder);
end

%% Put the files together (first file wins when a block is there twice)
cols = {'sessionNum', 'subblock', 'trialIndex', 'soundSemi', 'latentMeanSemi', 'isEvent', 'isChangePoint', 'isOddball', ...
        'reportSemi', 'firstKeySemi', 'perceptualError', 'firstKeyError', 'nKeysReport', 'reportRT', ...
        'predAsked', 'predSemi', 'predTargetSemi', 'predictionError', 'predRT', 'feedbackShown', 'paused'};
txts = {'phase', 'style', 'effortType'};
B = struct();
for c = 1:numel(cols), B.(cols{c}) = zeros(0, 1); end
for c = 1:numel(txts), B.(txts{c}) = cell(0, 1); end
haveBlocks = zeros(0, 1);
usedFinal = {};
for p = 1:numel(parts)
    R = parts{p};
    dup = ismember(R.subblock, haveBlocks);
    if any(dup)
        fprintf('  NOTE: %s repeats %d round(s) of a block already loaded from another file; those rounds are skipped.\n', ...
            local_name(used{p}), sum(dup));
    end
    if all(dup)
        skipped{end + 1} = used{p}; %#ok<AGROW>
        continue;
    end
    keep = ~dup;
    for c = 1:numel(cols), B.(cols{c}) = [B.(cols{c}); R.(cols{c})(keep)]; end
    for c = 1:numel(txts), B.(txts{c}) = [B.(txts{c}); R.(txts{c})(keep)]; end
    haveBlocks = unique([haveBlocks; R.subblock(keep)]);
    usedFinal{end + 1} = used{p}; %#ok<AGROW>
end

%% Sort: session -> subblock -> round
[~, ord] = sortrows([B.sessionNum, B.subblock, B.trialIndex]);
for c = 1:numel(cols), B.(cols{c}) = B.(cols{c})(ord); end
for c = 1:numel(txts), B.(txts{c}) = B.(txts{c})(ord); end
B.n = numel(B.soundSemi);
B.isMain = strcmp(B.phase, 'MAIN');

%% Rounds since the last event (shift or stray) within each subblock
B.sinceEvent = nan(B.n, 1);
ub = unique(B.subblock);
for k = 1:numel(ub)
    idx = find(B.subblock == ub(k));
    lastEventTrial = NaN;
    for j = 1:numel(idx)
        i = idx(j);
        if B.isEvent(i), lastEventTrial = B.trialIndex(i); end
        if isfinite(lastEventTrial), B.sinceEvent(i) = B.trialIndex(i) - lastEventTrial; end
    end
end

%% Run information (from the first file that has it)
B.label = label;
B.source = parts{1}.source;
B.taskVersion = parts{1}.taskVersion;
B.maxKeys = parts{1}.maxKeys;
B.originalId = parts{1}.originalId;
for p = 2:numel(parts)
    if ~strcmp(parts{p}.source, B.source)
        fprintf('  NOTE: %s has both online and lab files.\n', label);
    end
    if ~isempty(parts{p}.originalId) && ~isempty(B.originalId) && ~strcmp(parts{p}.originalId, B.originalId)
        fprintf('  NOTE: the files in the folder of %s carry different participant ids (%s and %s). Check that they belong to one person.\n', ...
            label, B.originalId, parts{p}.originalId);
    end
    if parts{p}.maxKeys ~= B.maxKeys
        fprintf('  NOTE: %s has files with different limits on keys played (%g and %g); the first is used as the label.\n', ...
            label, B.maxKeys, parts{p}.maxKeys);
    end
end
if B.maxKeys > 0
    B.condition = sprintf('%d tries', B.maxKeys);
else
    B.condition = 'no limit';
end
B.files = usedFinal;
B.skippedFiles = skipped;

%% Report
fprintf('%s: %s version, %s (%s), %d file(s)\n', label, B.source, B.condition, B.taskVersion, numel(usedFinal));
fprintf('  practice rounds: %d | main rounds: %d\n', sum(~B.isMain), sum(B.isMain));
for sn = 1:2
    m = B.isMain & B.sessionNum == sn;
    if any(m)
        u = unique(B.style(m));
        fprintf('  session %d: %s, %d rounds, %d events, %d predictions\n', sn, strjoin(u(:)', '+'), sum(m), sum(B.isEvent(m)), ...
            sum(B.predAsked(m) & isfinite(B.predSemi(m))));
    else
        fprintf('  session %d: no rounds found\n', sn);
    end
end
end


%% ------------------------------------------------------------------------
function R = local_standardize(C, source, file)
% One file's columns -> the common columns, usable rounds only.
n = C.nRows;
keep = true(n, 1);
if strcmp(source, 'lab')
    if isfield(C, 'success'),       keep = keep & local_bool(C.success, n); end
    if isfield(C, 'soundPlayed'),   keep = keep & local_bool(C.soundPlayed, n); end
    if isfield(C, 'nSoundsPlayed'), keep = keep & (local_num(C, 'nSoundsPlayed', n) <= 1); end
end
sound  = local_num(C, 'soundSemi', n);
report = local_num(C, 'perceptualReportSemi', n);
keep = keep & isfinite(sound) & isfinite(report);

R = struct();
R.source = source;
R.sessionNum = local_num(C, 'sessionNum', n);
if all(~isfinite(R.sessionNum))
    error('pitch_load_participant: %s has no sessionNum.', file);
end
sub = local_num(C, 'effortSubblockIndex', n);
if all(~isfinite(sub)), sub = local_num(C, 'globalSubblockIndex', n); end
R.subblock = 10 * R.sessionNum + sub;
R.trialIndex = local_num(C, 'plannedSoundTrialIndex', n);

R.phase = upper(local_txt(C, 'phase', n));
R.style = upper(local_txt(C, 'subblockType', n));
if all(cellfun('isempty', R.style)), R.style = upper(local_txt(C, 'mainBlockType', n)); end
R.effortType = upper(local_txt(C, 'effortType', n));
% a file without a phase column: session 0 = practice
noPhase = cellfun('isempty', R.phase);
R.phase(noPhase & R.sessionNum == 0) = {'TRAINING'};
R.phase(noPhase & R.sessionNum > 0)  = {'MAIN'};

R.soundSemi = sound;
R.latentMeanSemi = local_num(C, 'latentMeanSemi', n);
R.isChangePoint = local_flag(C, 'isChangePoint', n);
R.isOddball     = local_flag(C, 'isOddball', n);
if isfield(C, 'hazardTrue')
    R.isEvent = local_flag(C, 'hazardTrue', n);
else
    R.isEvent = R.isChangePoint | R.isOddball;
end

R.reportSemi = report;
R.perceptualError = report - sound;
stored = local_num(C, 'perceptualErrorSemi', n);
bad = keep & isfinite(stored) & abs(stored - R.perceptualError) > 1e-6;
if any(bad)
    warning('pitch:storedError', '%s: stored perceptualErrorSemi differs from report - note on %d round(s); report - note is used.', local_name(file), sum(bad));
end

% first key clicked: key number -> semitones with this file's own key grid
keyIdx = [local_num(C, 'soundKeyIdx', n); local_num(C, 'perceptualReportKeyIdx', n)];
keySemi = [sound; report];
[a, b] = local_key_grid(keyIdx, keySemi, C);
R.firstKeySemi = a + b * local_num(C, 'reportFirstKeyIdx', n);
R.firstKeyError = R.firstKeySemi - sound;
R.nKeysReport = local_num(C, 'nKeysPlayedReport', n);
R.reportRT = local_num(C, 'reportRT', n);

R.predAsked = local_flag(C, 'predictionAsked', n);
R.predSemi = local_num(C, 'predictedNextSemi', n);
R.predTargetSemi = local_num(C, 'predictionTargetSemi', n);
R.predAsked = R.predAsked & isfinite(R.predSemi);
R.predictionError = R.predSemi - R.predTargetSemi;
R.predRT = local_num(C, 'predictionRT', n);
R.feedbackShown = local_flag(C, 'feedbackShown', n);
R.paused = local_flag(C, 'pausedDuringTrial', n);

f = fieldnames(R);
for i = 1:numel(f)
    v = R.(f{i});
    if (isnumeric(v) || islogical(v) || iscell(v)) && numel(v) == n && ~ischar(v)
        R.(f{i}) = v(keep);
    end
end
R.n = sum(keep);

% run information
R.taskVersion = '';
if isfield(C, 'taskVersion') && iscell(C.taskVersion) && ~isempty(C.taskVersion)
    R.taskVersion = C.taskVersion{1};
elseif isfield(C, 'meta') && isfield(C.meta, 'taskVersion')
    R.taskVersion = C.meta.taskVersion;
end
R.maxKeys = 0;
if isfield(C, 'maxKeysReproduce')
    v = local_num(C, 'maxKeysReproduce', n); v = v(isfinite(v));
    if ~isempty(v), R.maxKeys = v(1); end
elseif isfield(C, 'meta') && isfield(C.meta, 'maxKeysReproduce') && ~isempty(C.meta.maxKeysReproduce)
    R.maxKeys = C.meta.maxKeysReproduce;
end
R.originalId = '';
if isfield(C, 'id')
    if iscell(C.id), R.originalId = C.id{1}; else, R.originalId = num2str(C.id(1)); end
end
end

function [a, b] = local_key_grid(keyIdx, keySemi, C)
% semitones = a + b * key number, from the keys that occur in this file (exact on the task's grid).
a = -2.5; b = 0.5;                                   % the task's grid: key 5 = 0 semitones, half-semitone keys
if isfield(C, 'meta') && isfield(C.meta, 'keysSemi') && numel(C.meta.keysSemi) >= 2
    k = (1:numel(C.meta.keysSemi))'; s = C.meta.keysSemi(:);
else
    good = isfinite(keyIdx) & isfinite(keySemi);
    k = keyIdx(good); s = keySemi(good);
end
if numel(unique(k)) >= 2
    b = (max(s) - min(s)) / (max(k) - min(k));
    a = min(s) - b * min(k);
    if any(abs(a + b * k - s) > 1e-6)
        warning('pitch:keyGrid', 'Key numbers and semitones are not on one straight grid in this file; the default grid is used.');
        a = -2.5; b = 0.5;
    end
end
end

function v = local_num(C, name, n)
v = nan(n, 1);
if ~isfield(C, name), return; end
x = C.(name);
if isnumeric(x) || islogical(x)
    v = double(x(:));
elseif iscell(x)
    v = str2double(x(:));
    t = strcmpi(x(:), 'true');  v(t) = 1;
    f = strcmpi(x(:), 'false'); v(f) = 0;
end
if numel(v) ~= n, v = nan(n, 1); end
end

function t = local_flag(C, name, n)
v = local_num(C, name, n);
t = isfinite(v) & v ~= 0;
end

function t = local_bool(x, n)
if isnumeric(x) || islogical(x)
    t = isfinite(double(x(:))) & double(x(:)) ~= 0;
elseif iscell(x)
    t = strcmpi(x(:), 'true') | strcmp(x(:), '1');
else
    t = true(n, 1);
end
if numel(t) ~= n, t = true(n, 1); end
end

function s = local_txt(C, name, n)
s = repmat({''}, n, 1);
if ~isfield(C, name), return; end
x = C.(name);
if iscell(x) && numel(x) == n
    for i = 1:n
        if ischar(x{i}), s{i} = strtrim(x{i}); end
    end
elseif isnumeric(x) && numel(x) == n
    for i = 1:n
        if isfinite(x(i)), s{i} = num2str(x(i)); end
    end
end
end

function nm = local_name(file)
[~, base, ext] = fileparts(file);
nm = [base ext];
end
