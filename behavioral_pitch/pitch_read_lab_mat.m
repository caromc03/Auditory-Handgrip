function C = pitch_read_lab_mat(file)
% PITCH_READ_LAB_MAT  Read one run of the LAB pitch task (<id>_grip_training / _session1 / _session2
% .mat, written by run_auditoryTask) into the same struct of columns that pitch_read_csv returns.
%
%   C = pitch_read_lab_mat(file)
%
% C.<columnName> = N x 1 numeric column or N x 1 cell array of text, one per column of data.trials
% that can be converted. Added: C.sessionNum (0 = training run, 1, 2; from data.prefs.sessionNum,
% else from the file name) and C.meta (keysSemi, maxKeysReproduce, taskVersion).

if ~exist(file, 'file')
    error('pitch_read_lab_mat: file not found: %s', file);
end
S = load(file, 'data');
if ~isfield(S, 'data') || ~isfield(S.data, 'trials')
    error('pitch_read_lab_mat: %s has no data.trials.', file);
end
data = S.data;
T = data.trials;
if ~istable(T)
    error('pitch_read_lab_mat: data.trials in %s is not a table.', file);
end
names = T.Properties.VariableNames;
nT = height(T);

C = struct();
kept = {};
for i = 1:numel(names)
    [col, ok] = local_column(T.(names{i}));
    if ok && numel(col) == nT
        C.(names{i}) = col;
        kept{end + 1} = names{i}; %#ok<AGROW>
    end
end
C.columnNames = kept;
C.nRows = nT;

% Which run is this file?
sn = NaN;
if isfield(data, 'prefs') && isfield(data.prefs, 'sessionNum') && ~isempty(data.prefs.sessionNum)
    sn = double(data.prefs.sessionNum);
end
if ~isfinite(sn)
    [~, base] = fileparts(file);
    if ~isempty(strfind(lower(base), 'training')), sn = 0; %#ok<STREMP>
    elseif ~isempty(strfind(lower(base), 'session1')), sn = 1; %#ok<STREMP>
    elseif ~isempty(strfind(lower(base), 'session2')), sn = 2; %#ok<STREMP>
    end
end
if ~isfinite(sn)
    error('pitch_read_lab_mat: cannot tell which run %s is (no data.prefs.sessionNum, no training/session1/session2 in the name).', file);
end
C.sessionNum = repmat(sn, nT, 1);

% Run-level information
C.meta = struct('keysSemi', [], 'maxKeysReproduce', 0, 'taskVersion', 'lab task (MATLAB)');
if isfield(data, 'pitch') && isfield(data.pitch, 'keysSemi')
    C.meta.keysSemi = double(data.pitch.keysSemi(:));
end
if isfield(data, 'prefs') && isfield(data.prefs, 'keyboard') && isfield(data.prefs.keyboard, 'maxKeysReproduce') ...
        && ~isempty(data.prefs.keyboard.maxKeysReproduce)
    C.meta.maxKeysReproduce = double(data.prefs.keyboard.maxKeysReproduce);
end
end


function [col, ok] = local_column(v)
% One table variable -> numeric column or cell array of text. ok = false when it cannot be used.
ok = true; col = [];
if isnumeric(v) || islogical(v)
    if size(v, 2) ~= 1, ok = false; return; end
    col = double(v);
elseif iscell(v)
    if size(v, 2) ~= 1, ok = false; return; end
    col = cell(numel(v), 1);
    for k = 1:numel(v)
        x = v{k};
        if ischar(x)
            col{k} = x;
        elseif isnumeric(x) || islogical(x)
            col{k} = mat2str(double(x(:)'));
        elseif isempty(x)
            col{k} = '';
        else
            try
                col{k} = char(x);
            catch
                ok = false; col = []; return;
            end
        end
    end
elseif ischar(v)
    col = cellstr(v);
else
    try
        col = cellstr(v);                   % string arrays, categorical
    catch
        ok = false;
    end
    if ok, col = col(:); end
end
end
