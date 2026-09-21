function T = check_trigger_alignment(paths, s)
% CHECK_TRIGGER_ALIGNMENT
% Usage: T = check_trigger_alignment(paths, s)  where s = 1 or 2

handgripMatPath = paths.gripMat{s};
pupilCsvClean   = paths.pupilCsvClean{s};
saveMatPath     = paths.triggerAlignMat{s};

if ~isfile(handgripMatPath)
    error('Session %d grip mat not found: %s', s, handgripMatPath);
end
if ~isfile(pupilCsvClean)
    error('Session %d cleaned pupil CSV not found: %s\nRun eyecleaning_handgrip first.', s, pupilCsvClean);
end
% Basic sanity check for trigger alignment between task MAT file and EyeLink CSV.
%
% Trigger scheme: each code = event BASE + comboIdx (1-9)
%   comboIdx = (effortIdx-1)*3 + subblockIdx
%   Effort:   NO=1, LOW=2, HIGH=3
%   Auditory: RANDOM=1, CHANGEPOINT=2, ODDBALL=3
%
% Recommended codes for clock-offset estimation (most consistent timing):
%   THRESHOLD_CROSS: 61-69  (best - motor-locked, low jitter)
%   EFFORT_CUE:      51-59  (fallback)
%
% Codes to EXCLUDE from offset estimation:
%   71-79  SOUND_ONSET         - software audio scheduling adds jitter
%   81-89  LOCALIZATION_CLICK  - response-time variable
%   91-99  PREDICTION_CLICK    - response-time variable
%   31-49  SUBBLOCK markers    - low count per code, less reliable
%   (74 = SOUND_ONSET for LOW_EFFORT x RANDOM, training only)
%
%   diff_ms = EyeLink time - Task time
%     low SD within a code = good alignment consistency for that trigger
%
% Optional 3rd argument: saveMatPath
%   If provided, saves T to that path as a .mat file so it can be loaded
%   directly by analyze_pupil_handgrip without re-running this function.
%   e.g.: check_trigger_alignment(matPath, csvClean, paths.triggerAlignmentMat)

clearvars -except handgripMatPath pupilCsvClean saveMatPath paths s;

%% Load pupil CSV
pupilData = readtable(pupilCsvClean, 'VariableNamingRule', 'preserve');

if ~all(ismember({'time','trigger'}, pupilData.Properties.VariableNames))
    error('Pupil CSV must contain columns named `time` and `trigger`.');
end

pupil_time_ms = double(pupilData.time);
pupil_code    = double(pupilData.trigger);

validPupil = isfinite(pupil_time_ms) & isfinite(pupil_code);
pupil_time_ms = pupil_time_ms(validPupil);
pupil_code    = pupil_code(validPupil);

%% Load MAT
S = load(handgripMatPath);

if isfield(S, 'data')
    data = S.data;
else
    error('MAT file must contain a variable named `data`.');
end

if ~isfield(data, 'triggerLog') || isempty(data.triggerLog)
    error('data.triggerLog missing or empty.');
end

trig = data.triggerLog;

if ~istable(trig)
    error('data.triggerLog must be a table.');
end

if ~all(ismember({'timestamp','code','label'}, trig.Properties.VariableNames))
    error('data.triggerLog must contain columns: timestamp, code, label');
end

task_time_ms = double(trig.timestamp) * 1000;
task_code    = double(trig.code);
task_label   = string(trig.label);

validTask = isfinite(task_time_ms) & isfinite(task_code) & (task_time_ms > 0);
task_time_ms = task_time_ms(validTask);
task_code    = task_code(validTask);
task_label   = task_label(validTask);

%% Find overlapping codes
commonCodes = intersect(unique(task_code), unique(pupil_code));
commonCodes = commonCodes(~isnan(commonCodes));

if isempty(commonCodes)
    error('No overlapping trigger codes found between task and pupil data.');
end

%% Summarize by code
rows = [];

fprintf('\n================ TRIGGER ALIGNMENT SUMMARY ================\n');
fprintf('diff_ms = EyeLink - Task\n\n');
fprintf('%6s  %8s  %8s  %8s  %12s  %10s  %10s  %10s  %10s  %s\n', ...
    'Code','NPairs','NTask','NEye','MeanDiff','SD','Median','Min','Max','Label');
fprintf('%s\n', repmat('-',1,110));

for c = commonCodes(:)'

    idxTask = (task_code == c);
    idxEye  = (pupil_code == c);

    tTask = task_time_ms(idxTask);
    tEye  = pupil_time_ms(idxEye);

    nTask = numel(tTask);
    nEye  = numel(tEye);
    nPair = min(nTask, nEye);

    if nPair == 0
        continue;
    end

    % Pair in order within code
    tTask = tTask(1:nPair);
    tEye  = tEye(1:nPair);

    diff_ms = tEye - tTask;

    lbls = unique(task_label(idxTask));
    lbls = lbls(lbls ~= "");
    if isempty(lbls)
        labelStr = "";
    else
        labelStr = lbls(1);
    end

    meanDiff  = mean(diff_ms, 'omitnan');
    sdDiff    = std(diff_ms, 'omitnan');
    medianDiff= median(diff_ms, 'omitnan');
    minDiff   = min(diff_ms);
    maxDiff   = max(diff_ms);

    fprintf('%6d  %8d  %8d  %8d  %12.3f  %10.3f  %10.3f  %10.3f  %10.3f  %s\n', ...
        c, nPair, nTask, nEye, meanDiff, sdDiff, medianDiff, minDiff, maxDiff, char(labelStr));

    rows = [rows; ...
        {c, nPair, nTask, nEye, meanDiff, sdDiff, medianDiff, minDiff, maxDiff, labelStr}];
end

fprintf('===========================================================\n\n');

%% Output table
if isempty(rows)
    T = table();
    warning('No pairable trigger codes found.');
    return;
end

T = cell2table(rows, 'VariableNames', ...
    {'code','nPairs','nTask','nEye','meanDiff_ms','sdDiff_ms', ...
     'medianDiff_ms','minDiff_ms','maxDiff_ms','label'});

T = sortrows(T, 'code');

if ~isempty(saveMatPath)
    save(saveMatPath, 'T');
    fprintf('Trigger alignment table saved to: %s\n', saveMatPath);
end

end