function T = check_trigger_alignment(paths, s)
% CHECK_TRIGGER_ALIGNMENT  Compare task trigger times (data.triggerLog) with the EyeLink trigger
% messages (cleaned pupil CSV) for one run, code by code.
%
% Usage:  T = check_trigger_alignment(paths, s)    s = 0 (training run), 1 or 2 (main sessions)
%
% Output T (one row per trigger code seen in both streams) is saved to the run's trigger alignment
% mat (effort_run_files(paths, s).triggerAlignMat) together with the clock offset the pupil scripts
% use. diff_ms = EyeLink time - Task time; a low SD within a code = consistent timing for that code.
%
% Trigger scheme (task build of September 2026, mergedTask_eventCode):
%   code = event BASE + combo,   combo = (effortIdx - 1) * 3 + subblockIdx
%   Effort:   LOW = 1, HIGH = 2          Subblock: RANDOM = 1, CHANGEPOINT = 2, ODDBALL = 3
%   SUBBLOCK_START 30+  SUBBLOCK_END 40+  EFFORT_CUE 50+  THRESHOLD_CROSS 60+  SOUND_ONSET 70+
%   LOCALIZATION_CLICK 80+  PREDICTION_CLICK 90+  LOCALIZATION_ONSET 110+  PREDICTION_ONSET 120+
%   MAIN_BLOCK_START 12 (CHANGEPOINT) / 13 (ODDBALL), MAIN_BLOCK_END 22 / 23, TRAINING 100 / 101
%   Main sessions therefore use combos 2,3,5,6 (e.g. thresholds 62/63/65/66, sounds 72/73/75/76);
%   the training run (RANDOM) uses combos 1 and 4 (61/64, 71/74).
%
% Codes used for the clock offset (see effort_pupil_timeline): THRESHOLD_CROSS 61-66 (motor-locked,
% low jitter), fallback EFFORT_CUE 51-56. Sound onsets (71-76) and clicks (81-96) carry scheduling /
% response jitter and are only reported here.
%
% data.triggerLog also holds log-only rows with code = NaN (SIM_REMINDER_START/END markers, no
% port pulse, text-only EyeLink message). They are dropped here via effort_ttl_triggers.

f = effort_run_files(paths, s);
handgripMatPath = f.gripMat;
pupilCsvClean   = f.pupilCsvClean;
saveMatPath     = f.triggerAlignMat;

if ~isfile(handgripMatPath)
    error('%s grip mat not found: %s', f.tag, handgripMatPath);
end
if ~isfile(pupilCsvClean)
    error('%s cleaned pupil CSV not found: %s\nRun eyecleaning_handgrip(paths, %d) first.', f.tag, pupilCsvClean, s);
end

%% Load pupil CSV
pupilData = readtable(pupilCsvClean, 'VariableNamingRule', 'preserve');
if ~all(ismember({'time', 'trigger'}, pupilData.Properties.VariableNames))
    error('Pupil CSV must contain columns named `time` and `trigger`.');
end
pupil_time_ms = double(pupilData.time);
pupil_code    = local_numeric(pupilData.trigger);   % text markers (if the converter kept them) -> NaN

validPupil    = isfinite(pupil_time_ms) & isfinite(pupil_code);
pupil_time_ms = pupil_time_ms(validPupil);
pupil_code    = pupil_code(validPupil);

%% Load task triggerLog (TTL rows only)
S = load(handgripMatPath, 'data');
if ~isfield(S, 'data'), error('MAT file must contain a variable named `data`.'); end
data = S.data;
if ~isfield(data, 'triggerLog') || isempty(data.triggerLog) || ~istable(data.triggerLog)
    error('data.triggerLog missing, empty or not a table.');
end
if ~all(ismember({'timestamp', 'code', 'label'}, data.triggerLog.Properties.VariableNames))
    error('data.triggerLog must contain columns: timestamp, code, label');
end
[trig, markers] = effort_ttl_triggers(data.triggerLog);
fprintf('%s: %d task triggers (%d log-only marker rows ignored), %d EyeLink triggers\n', ...
    f.tag, height(trig), height(markers), numel(pupil_code));

task_time_ms = double(trig.timestamp) * 1000;
task_code    = double(trig.code);
task_label   = cellstr(string(trig.label));

validTask    = isfinite(task_time_ms) & isfinite(task_code) & (task_time_ms > 0);
task_time_ms = task_time_ms(validTask);
task_code    = task_code(validTask);
task_label   = task_label(validTask);

%% Overlapping codes
commonCodes = intersect(unique(task_code), unique(pupil_code));
if isempty(commonCodes)
    error('No overlapping trigger codes found between task and pupil data.');
end
onlyTask = setdiff(unique(task_code), unique(pupil_code));
onlyEye  = setdiff(unique(pupil_code), unique(task_code));
if ~isempty(onlyTask), fprintf('Codes only in the task log: %s\n', mat2str(onlyTask(:)')); end
if ~isempty(onlyEye),  fprintf('Codes only in the EyeLink stream: %s\n', mat2str(onlyEye(:)')); end

%% Summarize by code
rows = {};
nMismatch = 0;

fprintf('\n================ TRIGGER ALIGNMENT SUMMARY (%s) ================\n', f.tag);
fprintf('diff_ms = EyeLink - Task\n\n');
fprintf('%6s  %8s  %8s  %8s  %12s  %10s  %10s  %10s  %10s  %s\n', ...
    'Code', 'NPairs', 'NTask', 'NEye', 'MeanDiff', 'SD', 'Median', 'Min', 'Max', 'Label');
fprintf('%s\n', repmat('-', 1, 110));

for c = commonCodes(:)'
    idxTask = (task_code == c);
    idxEye  = (pupil_code == c);
    tTask = task_time_ms(idxTask);
    tEye  = pupil_time_ms(idxEye);
    nTask = numel(tTask);
    nEye  = numel(tEye);
    nPair = min(nTask, nEye);
    if nPair == 0, continue; end
    if nTask ~= nEye, nMismatch = nMismatch + 1; end

    % Pair in order within code (a count mismatch shifts the pairing: see the warning below)
    diff_ms = tEye(1:nPair) - tTask(1:nPair);

    lbls = unique(task_label(idxTask));
    lbls = lbls(~cellfun(@isempty, lbls));
    if isempty(lbls), labelStr = ''; else, labelStr = lbls{1}; end

    meanDiff   = mean(diff_ms);
    sdDiff     = std(diff_ms);
    medianDiff = median(diff_ms);
    minDiff    = min(diff_ms);
    maxDiff    = max(diff_ms);

    fprintf('%6d  %8d  %8d  %8d  %12.3f  %10.3f  %10.3f  %10.3f  %10.3f  %s%s\n', ...
        c, nPair, nTask, nEye, meanDiff, sdDiff, medianDiff, minDiff, maxDiff, labelStr, local_flag(nTask, nEye));

    rows(end + 1, :) = {c, nPair, nTask, nEye, meanDiff, sdDiff, medianDiff, minDiff, maxDiff, labelStr}; %#ok<AGROW>
end
fprintf('===========================================================\n');
if nMismatch > 0
    warning('check_trigger_alignment:count', ...
        '%d code(s) have different counts in the task log and the EyeLink stream (marked *). Pairing is in order within code, so the mean/SD of those codes may be off; check the EyeLink .asc for missed messages.', nMismatch);
end

%% Output table
if isempty(rows)
    T = table();
    warning('No pairable trigger codes found.');
    return;
end
T = cell2table(rows, 'VariableNames', ...
    {'code', 'nPairs', 'nTask', 'nEye', 'meanDiff_ms', 'sdDiff_ms', 'medianDiff_ms', 'minDiff_ms', 'maxDiff_ms', 'label'});
T = sortrows(T, 'code');

% Clock offset exactly as effort_pupil_timeline computes it (task clock = EyeLink clock + offset)
[offsetSec, offsetFamily, offsetCodes] = local_offset(T, 61:66, 51:56);
if isfinite(offsetSec)
    fprintf('Clock offset for the pupil scripts: %+.6f s (%s, codes %s)\n', offsetSec, offsetFamily, mat2str(offsetCodes(:)'));
else
    warning('check_trigger_alignment:offset', 'No threshold-cross (61-66) or effort-cue (51-56) pairs: the pupil scripts will not be able to align this run.');
end

alignment = struct('sessionNum', s, 'runTag', f.tag, 'offsetSec', offsetSec, 'offsetFamily', offsetFamily, ...
    'offsetCodes', offsetCodes, 'nMarkerRowsIgnored', height(markers), 'gripMat', handgripMatPath, 'pupilCsvClean', pupilCsvClean); %#ok<NASGU>
save(saveMatPath, 'T', 'alignment');
fprintf('Trigger alignment table saved to: %s\n', saveMatPath);
end


%% ------------------------------------------------------------------------
function v = local_numeric(col)
% Trigger column as double; anything non-numeric (text messages) becomes NaN.
if isnumeric(col) || islogical(col)
    v = double(col(:));
else
    v = str2double(cellstr(string(col(:))));
end
end

function s = local_flag(nTask, nEye)
if nTask == nEye, s = ''; else, s = '  *'; end
end

function [offsetSec, family, codes] = local_offset(T, primary, fallback)
offsetSec = NaN; family = ''; codes = [];
code = double(T.code); n = double(T.nPairs); d = double(T.meanDiff_ms);
use = ismember(code, primary) & n > 0; family = 'threshold triggers';
if ~any(use), use = ismember(code, fallback) & n > 0; family = 'effort cue triggers'; end
if ~any(use), family = ''; return; end
offsetSec = -sum(d(use) .* n(use)) / sum(n(use)) / 1000;
codes = code(use);
end
