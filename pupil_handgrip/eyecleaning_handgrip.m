function eyecleaning_handgrip(paths, s)
% EYECLEANING_HANDGRIP  Blink removal + interpolation for one run's pupil CSV (from convert_eyelink_asc.py).
%
% Usage:  eyecleaning_handgrip(paths, s)    s = 0 (training run), 1 or 2 (main sessions)
% Output: cleaned CSV and MAT (effort_run_files(paths, s).pupilCsvClean / .pupilMatClean) with
%         blink-interpolated left/right pupil, mean_pupil and is_blink columns.

f             = effort_run_files(paths, s);
inFile        = f.pupilCsvRaw;
pupilCsvClean = f.pupilCsvClean;
pupilMatClean = f.pupilMatClean;

if ~isfile(inFile)
    error('%s raw pupil CSV not found: %s\nRun convert_eyelink_asc.py on %s first.', f.tag, inFile, f.eyeAsc);
end

% Optional trimming by trigger code (set to [] to skip). Task codes (mergedTask_eventCode):
%   main sessions: MAIN_BLOCK_START 12 (CHANGEPOINT) / 13 (ODDBALL), MAIN_BLOCK_END 22 / 23
%   training run:  TRAINING_START 100, TRAINING_END 101
startTrigger = [];
endTrigger   = [];

blinkWindow = 150;  % samples to pad around blinks

%% --------- Load ---------
if endsWith(inFile, '.csv')
    T = readtable(inFile, 'VariableNamingRule', 'preserve');
elseif endsWith(inFile, '.mat')
    S = load(inFile);
    if isfield(S, 'pupil_data')
        T = array2table(S.pupil_data, 'VariableNames', ...
            {'time', 'left_x', 'left_y', 'left_pupil', 'right_x', 'right_y', 'right_pupil', 'trigger'});
    else
        error('MAT file missing pupil_data.');
    end
else
    error('Unsupported input file type.');
end

% normalize column names (match case-insensitively, keep the file's own spelling)
vnames = T.Properties.VariableNames;
fprintf('%s: columns read: %s\n', f.tag, strjoin(vnames, ', '));
vars = lower(vnames);
col  = @(name) vnames{find(strcmp(vars, name), 1, 'first')};

req = {'time', 'left_x', 'left_y', 'left_pupil', 'right_x', 'right_y', 'right_pupil', 'trigger'};
for i = 1:numel(req)
    if ~any(strcmp(vars, req{i}))
        error('Missing column: %s', req{i});
    end
end

% extract
time        = double(T.(col('time')));
left_pupil  = double(T.(col('left_pupil')));
right_pupil = double(T.(col('right_pupil')));
trigger     = T.(col('trigger'));
if ~isnumeric(trigger) && ~islogical(trigger)
    % The task also sends text EyeLink messages (SIM_REMINDER_* markers). If the converter kept
    % them the column comes in as text: numeric codes are recovered, text becomes NaN.
    trigger = str2double(cellstr(string(trigger)));
    T.(col('trigger')) = trigger;
end
trigger = double(trigger(:));

%% --------- Blink handling ---------
left_pupil(left_pupil == 0)   = NaN;
right_pupil(right_pupil == 0) = NaN;

% if either eye is NaN, set both NaN
nanLeft  = isnan(left_pupil);
nanRight = isnan(right_pupil);
left_pupil(nanRight) = NaN;
right_pupil(nanLeft) = NaN;

isBlink  = isnan(left_pupil);
blinkIdx = find(isBlink);

% pad blink window
for k = 1:numel(blinkIdx)
    i0 = max(blinkIdx(k) - blinkWindow, 1);
    i1 = min(blinkIdx(k) + blinkWindow, numel(left_pupil));
    left_pupil(i0:i1)  = NaN;
    right_pupil(i0:i1) = NaN;
end

% interpolate
left_pupil  = fillmissing(left_pupil,  'linear', 'EndValues', 'none');
right_pupil = fillmissing(right_pupil, 'linear', 'EndValues', 'none');

mean_pupil = (left_pupil + right_pupil) / 2;

fprintf('%s: %d samples, %d blink samples (%.1f%%) before padding\n', f.tag, numel(time), sum(isBlink), 100 * mean(isBlink));

%% --------- Optional trimming by trigger ---------
keepIdx = true(size(time));
if ~isempty(startTrigger)
    sIdx = find(trigger == startTrigger, 1, 'last');
    if ~isempty(sIdx)
        keepIdx(1:sIdx - 1) = false;
    end
end
if ~isempty(endTrigger)
    eIdx = find(trigger == endTrigger, 1, 'first');
    if ~isempty(eIdx)
        keepIdx(eIdx + 1:end) = false;
    end
end

%% --------- Save ---------
Tclean = T;
Tclean.(col('left_pupil'))  = left_pupil;
Tclean.(col('right_pupil')) = right_pupil;
Tclean.mean_pupil = mean_pupil;
Tclean.is_blink   = isBlink;
Tclean = Tclean(keepIdx, :);

outDir = fileparts(pupilCsvClean);
if ~isempty(outDir) && ~exist(outDir, 'dir'), mkdir(outDir); end
writetable(Tclean, pupilCsvClean);
save(pupilMatClean, 'Tclean');

fprintf('Saved cleaned CSV: %s\n', pupilCsvClean);
fprintf('Saved cleaned MAT: %s\n', pupilMatClean);
end
