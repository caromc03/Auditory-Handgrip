function T = check_trigger_alignment(paths, s)
% CHECK_TRIGGER_ALIGNMENT  Compare task trigger times (data.triggerLog) with the EyeLink trigger
% messages (cleaned pupil CSV) for one run, code by code, and fit the relation between the task
% clock (GetSecs) and the EyeLink clock.
%
% Usage:  T = check_trigger_alignment(paths, s)    s = 0 (training run), 1 or 2 (main sessions)
%
% Output T (one row per trigger code seen in both streams) is saved to the run's trigger alignment
% mat (effort_run_files(paths, s).triggerAlignMat) together with
%   alignment.offsetSec   constant offset, task_s = eye_s + offsetSec (kept for older callers)
%   alignment.clockFit    linear clock model used by effort_pupil_timeline:
%                         task_s = taskRef_s + slope * (eye_s - eyeRef_s)
%
% The two computers' clocks drift apart by roughly 10-15 ppm (about 0.7 ms per minute), so the raw
% EyeLink - task difference walks steadily across the run; T keeps those raw statistics
% (meanDiff_ms, sdDiff_ms, ...) but they are not printed. What is printed, and what matters, is
% the timing after the linear fit removes the drift: residMean_ms (Mean) should be ~0 for every
% code, and residSD_ms (SD) is the actual trigger jitter, ~0.5 ms. Benchmarks that flag a code with
% "!" in the printout are set at the top of the printout section.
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
% The clock fit uses every paired trigger except SOUND_ONSET (71-76), whose task timestamp is the
% audio onset returned by PsychPortAudio rather than the moment the EyeLink message was sent.
% The constant offset (backward compatibility) still comes from THRESHOLD_CROSS 61-66, fallback
% EFFORT_CUE 51-56.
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

% 0 is the converter's fill value for samples without a message, not a trigger
validPupil    = isfinite(pupil_time_ms) & isfinite(pupil_code) & pupil_code ~= 0;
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

%% Summarize by code (raw differences, saved in T) and collect every pair for the clock fit
rows = {};
nMismatch = 0;
pairEye  = [];   % EyeLink ms, one entry per paired trigger
pairTask = [];   % task ms (GetSecs * 1000)
pairCode = [];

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

    pairEye  = [pairEye;  tEye(1:nPair)];            %#ok<AGROW>
    pairTask = [pairTask; tTask(1:nPair)];           %#ok<AGROW>
    pairCode = [pairCode; repmat(c, nPair, 1)];      %#ok<AGROW>

    lbls = unique(task_label(idxTask));
    lbls = lbls(~cellfun(@isempty, lbls));
    if isempty(lbls), labelStr = ''; else, labelStr = lbls{1}; end

    rows(end + 1, :) = {c, nPair, nTask, nEye, mean(diff_ms), std(diff_ms), median(diff_ms), min(diff_ms), max(diff_ms), labelStr}; %#ok<AGROW>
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

%% Constant offset (saved for older callers, not printed)
[offsetSec, offsetFamily, offsetCodes] = local_offset(T, 61:66, 51:56);
if ~isfinite(offsetSec)
    warning('check_trigger_alignment:offset', 'No threshold-cross (61-66) or effort-cue (51-56) pairs: the pupil scripts will not be able to align this run.');
end

%% Linear clock model: task_s = taskRef_s + slope * (eye_s - eyeRef_s)
fitUse = ~ismember(pairCode, 71:76);            % sound onsets carry the audio clock, not the send time
if sum(fitUse) < 2, fitUse = true(size(pairCode)); end
eyeRef_s   = pairEye(1) / 1000;                 % centre the fit so polyfit stays well conditioned
taskRef0_s = pairTask(1) / 1000;
x = pairEye(fitUse)  / 1000 - eyeRef_s;
y = pairTask(fitUse) / 1000 - taskRef0_s;
if numel(x) >= 2
    p = polyfit(x, y, 1);
else
    p = [1, mean(y - x)];                       % a single pair: no drift estimate, plain offset
end
clockFit   = struct('eyeRef_s', eyeRef_s, 'taskRef_s', taskRef0_s + p(2), 'slope', p(1));
predTask_s = clockFit.taskRef_s + clockFit.slope * (pairEye / 1000 - clockFit.eyeRef_s);
resid_ms   = (pairTask / 1000 - predTask_s) * 1000;
driftPpm   = (clockFit.slope - 1) * 1e6;
residSD_ms = std(resid_ms(fitUse));

T.residMean_ms = arrayfun(@(c) mean(resid_ms(pairCode == c)), T.code);
T.residSD_ms   = arrayfun(@(c) std(resid_ms(pairCode == c)),  T.code);
driftRun_ms    = (clockFit.slope - 1) * (max(pairEye) - min(pairEye));   % total drift over this run

%% Printout: one table (timing after the clock fit) + the fit, with flags against benchmarks
MEAN_FLAG_MS = 1;    % a code whose mean is off by more than this (with >= MIN_N pairs) has a delay of its own
SD_FLAG_MS   = 2;    % link jitter is normally ~0.5 ms; above this something is delaying the message
MIN_N        = 10;   % single-event codes carry one trigger's jitter, so their mean is not judged
DRIFT_FLAG_PPM = 100;

fprintf('\n================ TRIGGER ALIGNMENT (%s) ================\n', f.tag);
fprintf('Mean / SD = EyeLink vs task trigger timing after removing the clock drift, in ms\n\n');
fprintf('%6s  %7s  %6s  %6s  %8s  %7s  %s\n', 'Code', 'NPairs', 'NTask', 'NEye', 'Mean', 'SD', 'Label');
nFlag = 0;
for r = 1:height(T)
    flag = '';
    if T.nTask(r) ~= T.nEye(r),                                   flag = [flag ' count']; end %#ok<AGROW>
    if T.nPairs(r) >= MIN_N && abs(T.residMean_ms(r)) > MEAN_FLAG_MS, flag = [flag ' mean'];  end %#ok<AGROW>
    if T.residSD_ms(r) > SD_FLAG_MS,                              flag = [flag ' sd'];    end %#ok<AGROW>
    if ~isempty(flag), flag = ['   !' flag]; nFlag = nFlag + 1; end
    fprintf('%6d  %7d  %6d  %6d  %8.2f  %7.2f  %s%s\n', ...
        T.code(r), T.nPairs(r), T.nTask(r), T.nEye(r), T.residMean_ms(r), T.residSD_ms(r), T.label{r}, flag);
end
fprintf('\nClock fit: task clock runs %+.1f ppm relative to EyeLink (%+.2f ms per minute, %+.1f ms over this run); trigger jitter %.2f ms (SD over %d pairs)\n', ...
    driftPpm, (clockFit.slope - 1) * 6e4, driftRun_ms, residSD_ms, sum(fitUse));
fprintf('Benchmarks: ! marks NTask ~= NEye, |Mean| > %g ms (codes with >= %d pairs), or SD > %g ms. Drift beyond %d ppm, or very different from this subject''s other runs, also needs a look.\n', ...
    MEAN_FLAG_MS, MIN_N, SD_FLAG_MS, DRIFT_FLAG_PPM);
if nFlag == 0 && abs(driftPpm) <= DRIFT_FLAG_PPM
    fprintf('Result: all codes within benchmarks.\n');
else
    fprintf('Result: %d code(s) flagged%s.\n', nFlag, local_drift_note(driftPpm, DRIFT_FLAG_PPM));
end
if nMismatch > 0
    warning('check_trigger_alignment:count', ...
        '%d code(s) have different counts in the task log and the EyeLink stream (flagged "count"). Pairing is in order within code, so their Mean/SD may be off; check the EyeLink .asc for missed messages.', nMismatch);
end

alignment = struct('sessionNum', s, 'runTag', f.tag, 'offsetSec', offsetSec, 'offsetFamily', offsetFamily, ...
    'offsetCodes', offsetCodes, 'clockFit', clockFit, 'clockDriftPpm', driftPpm, 'clockResidSD_ms', residSD_ms, ...
    'nMarkerRowsIgnored', height(markers), 'gripMat', handgripMatPath, 'pupilCsvClean', pupilCsvClean); %#ok<NASGU>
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

function s = local_drift_note(driftPpm, limit)
if abs(driftPpm) > limit, s = sprintf(', drift %+.1f ppm exceeds %d ppm', driftPpm, limit); else, s = ''; end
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
