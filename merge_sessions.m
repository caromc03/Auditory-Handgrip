function merge_sessions(paths)
% MERGE_SESSIONS  Concatenate session 1 + session 2 grip .mat files into one.
%
% Usage:
%   merge_sessions(paths)   % paths from effort_auditory_paths(subjectID)
%
% Requires both session grip mats to exist:
%   paths.gripMat{1}  →  <subjectID>_grip_session1.mat
%   paths.gripMat{2}  →  <subjectID>_grip_session2.mat
%
% Saves merged result to:
%   paths.mergedGripMat  →  <subjectID>_grip_merged.mat
%
% Both .mat files must contain a 'data' struct with a 'trials' table.
% All matching top-level fields inside data are concatenated (tables and
% numeric/cell arrays with matching columns); scalar metadata fields from
% session 1 are kept as-is.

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

%% Load
d1 = load(mat1);
d2 = load(mat2);

if ~isfield(d1, 'data') || ~isfield(d2, 'data')
    error('Both session mats must contain a ''data'' struct.');
end

data1 = d1.data;
data2 = d2.data;

if ~isfield(data1, 'trials') || ~isfield(data2, 'trials')
    error('Both session mats must contain data.trials.');
end

%% Merge fields inside data struct
fields = union(fieldnames(data1), fieldnames(data2));
dataMerged = struct();

for i = 1:numel(fields)
    f = fields{i};
    inD1 = isfield(data1, f);
    inD2 = isfield(data2, f);

    if inD1 && ~inD2
        dataMerged.(f) = data1.(f);
        continue;
    end
    if ~inD1 && inD2
        dataMerged.(f) = data2.(f);
        continue;
    end

    a = data1.(f);
    b = data2.(f);

    if istable(a) && istable(b)
        % Add sessionNum column if not present
        if ~ismember('sessionNum', a.Properties.VariableNames)
            a.sessionNum = ones(height(a),1);
        end
        if ~ismember('sessionNum', b.Properties.VariableNames)
            b.sessionNum = 2*ones(height(b),1);
        end
        % Align columns (session 2 may have extra or different columns)
        commonCols = intersect(a.Properties.VariableNames, b.Properties.VariableNames);
        dataMerged.(f) = [a(:,commonCols); b(:,commonCols)];

    elseif isnumeric(a) && isnumeric(b) && size(a,2) == size(b,2)
        dataMerged.(f) = [a; b];

    elseif iscell(a) && iscell(b) && size(a,2) == size(b,2)
        dataMerged.(f) = [a; b];

    else
        % Scalar / struct / metadata — keep session 1 value
        dataMerged.(f) = a;
    end
end

%% Tag merged file
dataMerged.mergedFromSessions = {mat1, mat2};
dataMerged.mergeDate = datestr(now);  %#ok<TNOW1,DATST>

%% Save
data = dataMerged; %#ok<NASGU>
outDir = fileparts(outMat);
if ~isempty(outDir) && ~exist(outDir, 'dir')
    mkdir(outDir);
end
save(outMat, 'data');

fprintf('Saved merged mat: %s\n', outMat);
fprintf('  Session 1 trials: %d\n', height(data1.trials));
fprintf('  Session 2 trials: %d\n', height(data2.trials));
fprintf('  Merged trials:    %d\n', height(data.trials));

end
