function merge_sessions(paths)
% MERGE_SESSIONS  Merge the session 1 and session 2 grip .mat files (one MAIN block each) into one.
%
% Usage:
%   merge_sessions(paths)   % paths from effort_auditory_paths(subjectID)
%
% Reads   paths.gripMat{1}  ->  <subjectID>_grip_session1.mat
%         paths.gripMat{2}  ->  <subjectID>_grip_session2.mat
% Writes  paths.mergedGripMat  ->  <subjectID>_grip_merged.mat
%
% The training run (<subjectID>_grip_training.mat, calibration + practice blocks) is NOT merged:
% the behavioral analyses use MAIN trials only. Its calibration struct is the one both sessions
% carry in data.calibration.
%
% What the merged `data` contains (v2, September 2026 task build):
%   trials, triggerLog       tables, concatenated, with a sessionNum column (1 or 2)
%   trials.globalSubblockIndex  made UNIQUE across sessions (session 2 offset by the number of
%                            session-1 subblocks); the task's per-run value is kept in
%                            trials.runSubblockIndex. All grouping by subblock must use the unique one.
%   subblockSequences, schedule  struct arrays concatenated in the same unique order, sessionNum added
%   effortLog, continuousEffort  arrays concatenated field-wise, sessionNum added. NOTE t_task is
%                            relative to each session's own taskStart (two time bases).
%   sessions(k)              per-session provenance: files, taskStart/End, dates, prefs, notes, aborted
%   calibration, prefs, paths  from session 1 (calibration is identical in both: loaded from training)
% triggerLog contains log-only rows with code = NaN (reminder markers); see effort_ttl_triggers.

mat1   = paths.gripMat{1};
mat2   = paths.gripMat{2};
outMat = paths.mergedGripMat;

%% Validate inputs
if ~isfile(mat1)
    error('Session 1 grip mat not found: %s', mat1);
end
if ~isfile(mat2)
    error('Session 2 grip mat not found: %s\nRun session 2 before merging.', mat2);
end
fprintf('Merging sessions:\n  Session 1: %s\n  Session 2: %s\n  Output:    %s\n', mat1, mat2, outMat);

d1 = load(mat1, 'data');
d2 = load(mat2, 'data');
if ~isfield(d1, 'data') || ~isfield(d2, 'data')
    error('Both session mats must contain a ''data'' struct.');
end
data1 = d1.data;
data2 = d2.data;
local_check_session(data1, 1, mat1);
local_check_session(data2, 2, mat2);

%% Unique subblock numbering across sessions
% The task numbers subblocks per run (globalSubblockIndex = position in that run's schedule),
% so session 2 restarts at 1. Offset session 2 so grouping by subblock never mixes sessions.
n1 = local_n_subblocks(data1);
[data1, ~] = local_renumber(data1, 0);
[data2, ~] = local_renumber(data2, n1);

%% Merge
dataMerged = struct();
dataMerged.trials     = local_cat_tables(data1.trials, data2.trials);
dataMerged.triggerLog = local_cat_tables(data1.triggerLog, data2.triggerLog);

dataMerged.schedule          = local_cat_structarrays(local_field(data1, 'schedule'), local_field(data2, 'schedule'));
dataMerged.subblockSequences = local_cat_structarrays(local_field(data1, 'subblockSequences'), local_field(data2, 'subblockSequences'));
dataMerged.effortLog         = local_cat_struct_of_arrays(local_field(data1, 'effortLog'), local_field(data2, 'effortLog'));
dataMerged.continuousEffort  = local_cat_struct_of_arrays(local_field(data1, 'continuousEffort'), local_field(data2, 'continuousEffort'));

% Session-level metadata kept from session 1 (calibration is identical: both load the training file)
keepFrom1 = {'paths', 'prefs', 'selectedHRTF', 'calibration', 'effortUnits', 'effortRecordingVersion'};
for i = 1:numel(keepFrom1)
    if isfield(data1, keepFrom1{i}), dataMerged.(keepFrom1{i}) = data1.(keepFrom1{i}); end
end

% Per-session provenance
metaFields = {'sessionFile', 'logFile', 'startDateTime', 'endDateTime', 'taskStart', 'taskEnd', ...
              'aborted', 'abortDateTime', 'notes', 'prefs', 'calibration', 'cleanup', 'error'};
dataMerged.sessions = struct('sessionNum', {1, 2}, 'sourceFile', {mat1, mat2});
srcs = {data1, data2};
for k = 1:2
    for i = 1:numel(metaFields)
        if isfield(srcs{k}, metaFields{i})
            dataMerged.sessions(k).(metaFields{i}) = srcs{k}.(metaFields{i});
        end
    end
    dataMerged.sessions(k).mainBlockType = local_main_block(srcs{k});
end

dataMerged.mergedFromSessions = {mat1, mat2};
dataMerged.mergeDate    = datestr(now); %#ok<TNOW1,DATST>
dataMerged.mergeVersion = 2;

%% Save
data = dataMerged; %#ok<NASGU>
outDir = fileparts(outMat);
if ~isempty(outDir) && ~exist(outDir, 'dir')
    mkdir(outDir);
end
save(outMat, 'data');

fprintf('Saved merged mat: %s\n', outMat);
fprintf('  Session 1 (%s): %d trial rows, %d subblocks\n', dataMerged.sessions(1).mainBlockType, height(data1.trials), n1);
fprintf('  Session 2 (%s): %d trial rows, %d subblocks\n', dataMerged.sessions(2).mainBlockType, height(data2.trials), local_n_subblocks(data2));
fprintf('  Merged: %d trial rows, %d trigger rows (%d log-only markers)\n', height(dataMerged.trials), ...
    height(dataMerged.triggerLog), sum(~isfinite(double(dataMerged.triggerLog.code))));
end


%% ------------------------------------------------------------------------
function local_check_session(data, expectedSession, file)
if ~isfield(data, 'trials') || ~istable(data.trials)
    error('%s: no data.trials table.', file);
end
if height(data.trials) == 0
    error('%s: data.trials is empty (run aborted before the first trial?).', file);
end
if isfield(data, 'prefs') && isfield(data.prefs, 'sessionNum') && ~isempty(data.prefs.sessionNum)
    sn = data.prefs.sessionNum;
    if sn == 0
        error('%s is a TRAINING run file (sessionNum 0), not session %d. merge_sessions merges the two main sessions only.', file, expectedSession);
    elseif sn ~= expectedSession
        warning('merge_sessions:sessionNum', '%s was recorded as session %d but is being merged as session %d.', file, sn, expectedSession);
    end
end
if ismember('phase', data.trials.Properties.VariableNames) && ~any(strcmpi(cellstr(string(data.trials.phase)), 'MAIN'))
    warning('merge_sessions:noMain', '%s contains no MAIN trials.', file);
end
if isfield(data, 'aborted') && data.aborted
    warning('merge_sessions:aborted', '%s was aborted; the block is incomplete.', file);
end
end

function n = local_n_subblocks(data)
n = 0;
if isfield(data, 'schedule') && ~isempty(data.schedule)
    n = numel(data.schedule);
elseif ismember('globalSubblockIndex', data.trials.Properties.VariableNames)
    n = max(double(data.trials.globalSubblockIndex));
end
end

function [data, offset] = local_renumber(data, offset)
% Keep the task's per-run index in runSubblockIndex; make globalSubblockIndex unique.
T = data.trials;
if ismember('globalSubblockIndex', T.Properties.VariableNames)
    if ~ismember('runSubblockIndex', T.Properties.VariableNames)
        T.runSubblockIndex = double(T.globalSubblockIndex);
    end
    T.globalSubblockIndex = double(T.runSubblockIndex) + offset;
end
data.trials = T;
end

function v = local_field(s, f)
if isfield(s, f), v = s.(f); else, v = []; end
end

function out = local_cat_tables(a, b)
if ~istable(a) || ~istable(b)
    error('merge_sessions: expected tables.');
end
if ~ismember('sessionNum', a.Properties.VariableNames), a.sessionNum = ones(height(a), 1); end
if ~ismember('sessionNum', b.Properties.VariableNames), b.sessionNum = 2 * ones(height(b), 1); end
commonCols = intersect(a.Properties.VariableNames, b.Properties.VariableNames, 'stable');
missing1 = setdiff(b.Properties.VariableNames, a.Properties.VariableNames);
missing2 = setdiff(a.Properties.VariableNames, b.Properties.VariableNames);
if ~isempty(missing1) || ~isempty(missing2)
    warning('merge_sessions:columns', 'Columns not in both sessions are dropped: %s', strjoin([missing1(:); missing2(:)]', ', '));
end
out = [a(:, commonCols); b(:, commonCols)];
end

function out = local_cat_structarrays(a, b)
% Struct arrays (schedule, subblockSequences): concatenate when the fields match, tag sessionNum.
if isempty(a) && isempty(b), out = []; return; end
if isempty(a), a = b([]); end
if isempty(b), b = a([]); end
a = a(:); b = b(:);
fa = fieldnames(a); fb = fieldnames(b);
if ~isempty(a) && ~isempty(b) && ~isequal(sort(fa), sort(fb))
    warning('merge_sessions:structFields', 'Struct-array fields differ between sessions; keeping common fields only.');
    common = intersect(fa, fb);
    a = local_keep_fields(a, common); b = local_keep_fields(b, common);
end
for i = 1:numel(a), a(i).sessionNum = 1; end
for i = 1:numel(b), b(i).sessionNum = 2; end
if isempty(a), out = b; elseif isempty(b), out = a; else, out = [a; b(:)]; end
end

function s = local_keep_fields(s, keep)
f = fieldnames(s);
s = rmfield(s, f(~ismember(f, keep)));
end

function out = local_cat_struct_of_arrays(a, b)
% Structs of column arrays with one row per sample (effortLog, continuousEffort).
if isempty(a) && isempty(b), out = []; return; end
if isempty(a), out = b; out.sessionNum = 2 * ones(local_nsamp(b), 1); return; end
if isempty(b), out = a; out.sessionNum = ones(local_nsamp(a), 1); return; end
out = struct();
fields = union(fieldnames(a), fieldnames(b), 'stable');
for i = 1:numel(fields)
    f = fields{i};
    va = []; vb = [];
    if isfield(a, f), va = a.(f); end
    if isfield(b, f), vb = b.(f); end
    if (isnumeric(va) || islogical(va) || iscell(va)) && (isnumeric(vb) || islogical(vb) || iscell(vb)) && ...
            (isempty(va) || isempty(vb) || size(va, 2) == size(vb, 2))
        out.(f) = [va(:, :); vb(:, :)];
    else
        out.(f) = va;   % non-array metadata: keep session 1
    end
end
out.sessionNum = [ones(local_nsamp(a), 1); 2 * ones(local_nsamp(b), 1)];
end

function n = local_nsamp(s)
n = 0;
if isfield(s, 't_task'), n = numel(s.t_task); end
end

function bt = local_main_block(data)
bt = '';
T = data.trials;
if ismember('mainBlockType', T.Properties.VariableNames) && ismember('phase', T.Properties.VariableNames)
    isMain = strcmpi(cellstr(string(T.phase)), 'MAIN');
    u = unique(cellstr(string(T.mainBlockType(isMain))));
    bt = strjoin(u, '+');
end
end
