function assignHRTF(subjectID, hrtfID, whichComp)
% ASSIGNHRTF  Assign an HRTF to a participant by hand (skips or overrides hrtfCalibration).
%
%   assignHRTF('sub001', 'P0028')          % Mac (whichComp = 1)
%   assignHRTF('sub001', 'P0028', 2)       % lab Windows computer
%   assignHRTF('list')                     % show every assignment (Mac)
%   assignHRTF('list', 2)                  % same on the lab Windows computer
%
% Writes the same file hrtfCalibration writes, so the task cannot tell them apart except by
% result.assignmentMethod ('manual' here, 'calibration' there):
%   <calibrationDataDir>/<subjectID>_sonicom_calibration_result.mat (+ .json)
% Paths come from auditory_paths(whichComp): paths.sounds.calibrationDataDir and
% paths.sounds.sonicomFrontRoot (the HRTF folder must exist there with pulses_5x50ms).

if nargin >= 2 && isnumeric(hrtfID) && nargin < 3     % assignHRTF('list', 2)
    whichComp = hrtfID; hrtfID = '';
end
if nargin < 3 || isempty(whichComp), whichComp = 1; end
paths    = auditory_paths(whichComp);
calibDir = paths.sounds.calibrationDataDir;
stimRoot = paths.sounds.sonicomFrontRoot;
if isempty(calibDir) || isempty(stimRoot)
    error('assignHRTF: fill in paths.sounds.calibrationDataDir and paths.sounds.sonicomFrontRoot for whichComp = %d in auditory_paths.m.', whichComp);
end
if ~exist(calibDir, 'dir'), mkdir(calibDir); end

%% List mode
if nargin >= 1 && strcmpi(subjectID, 'list')
    local_list(calibDir);
    return;
end
if nargin < 2 || isempty(hrtfID) || ~ischar(hrtfID) && ~isstring(hrtfID)
    error('Usage: assignHRTF(''sub001'', ''P0028'', whichComp)');
end
subjectID = char(subjectID); hrtfID = char(hrtfID);

%% The HRTF must be where the task will look for it
hrtfPath = fullfile(stimRoot, hrtfID, 'pulses_5x50ms');
if ~exist(hrtfPath, 'dir') || isempty(dir(fullfile(hrtfPath, '*.wav')))
    avail = dir(fullfile(stimRoot, 'P*')); avail = avail([avail.isdir]);
    error('HRTF %s has no pulses_5x50ms wavs under %s.\nAvailable: %s', hrtfID, stimRoot, strjoin({avail.name}, ', '));
end

%% Existing assignment?
matFile  = fullfile(calibDir, sprintf('%s_sonicom_calibration_result.mat', subjectID));
jsonFile = fullfile(calibDir, sprintf('%s_sonicom_calibration_result.json', subjectID));
if exist(matFile, 'file') == 2
    old = load(matFile, 'result');
    fprintf('%s is already assigned to %s (%s).\n', subjectID, old.result.selectedHRTF, local_field(old.result, 'assignmentMethod', 'calibration'));
    c = input(sprintf('Overwrite with %s? (y/n): ', hrtfID), 's');
    if ~strcmpi(c, 'y'), fprintf('Cancelled.\n'); return; end
end

%% Same format as hrtfCalibration
result = struct();
result.subjectID           = subjectID;
result.selectedHRTF        = hrtfID;
result.poorCalibrationFlag = false;
result.aborted             = false;
result.assignmentMethod    = 'manual';
result.assignedBy          = 'assignHRTF';
result.assignedDate        = datestr(now, 'yyyy-mm-dd HH:MM:SS');
result.panel               = {hrtfID};
result.stimulusName        = 'pulses_5x50ms';
result.soundRoot           = stimRoot;
result.scoreTable          = [];
result.trials              = [];
result.frontBack           = struct('answer', 'not asked', 'note', '');
result.correctionTable     = table((-90:90)', (-90:90)', 'VariableNames', {'desiredAngle', 'renderedAngleToPlay'});
save(matFile, 'result');

j = struct('subjectID', subjectID, 'selectedHRTF', hrtfID, 'poorCalibrationFlag', false, 'aborted', false, ...
    'assignmentMethod', 'manual', 'assignedDate', result.assignedDate);
fid = fopen(jsonFile, 'w');
if fid >= 0, fwrite(fid, jsonencode(j)); fclose(fid); end

fprintf('\n  Subject:  %s\n  HRTF:     %s\n  Sounds:   %s\n  Saved:    %s\n\n', subjectID, hrtfID, hrtfPath, matFile);
end

function local_list(calibDir)
files = dir(fullfile(calibDir, '*_sonicom_calibration_result.mat'));
if isempty(files), fprintf('\nNo assignments in %s\n\n', calibDir); return; end
fprintf('\n  %-10s  %-8s  %-12s  %-6s  %s\n', 'Subject', 'HRTF', 'Method', 'Poor', 'Front/back');
for i = 1:numel(files)
    S = load(fullfile(files(i).folder, files(i).name), 'result'); r = S.result;
    sid = erase(files(i).name, '_sonicom_calibration_result.mat');
    fb = ''; if isfield(r, 'frontBack') && isstruct(r.frontBack), fb = r.frontBack.answer; end
    fprintf('  %-10s  %-8s  %-12s  %-6s  %s\n', sid, local_field(r, 'selectedHRTF', '(none)'), local_field(r, 'assignmentMethod', 'calibration'), ...
        local_iff(local_field(r, 'poorCalibrationFlag', false), 'yes', 'no'), fb);
end
fprintf('\n');
end

function v = local_field(s, f, d)
if isstruct(s) && isfield(s, f) && ~isempty(s.(f)), v = s.(f); else, v = d; end
end

function s = local_iff(c, a, b)
if c, s = a; else, s = b; end
end
