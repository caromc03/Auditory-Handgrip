function eyecleaning_handgrip(paths, s)
% Eye cleaning for handgrip pupil data (CSV/MAT)
% Usage: eyecleaning_handgrip(paths, s)  where s = 1 or 2
% Output: cleaned CSV and MAT with blink interpolation + mean pupil

inFile        = paths.pupilCsvRaw{s};
pupilCsvClean = paths.pupilCsvClean{s};
pupilMatClean = paths.pupilMatClean{s};

if ~isfile(inFile)
    error('Session %d raw pupil CSV not found: %s\nRun convert_eyelink_asc.py first.', s, inFile);
end

% SKIP FOR NOW - Trigger trimming (set to [] to skip trimming)
startTrigger = [];  % e.g., 15 in older datasets, or 100+b for block start
endTrigger = [];    % e.g., 14 in older datasets

blinkWindow = 150;  % samples to pad around blinks

%% --------- Load ---------
if endsWith(inFile, '.csv')
    T = readtable(inFile, 'VariableNamingRule', 'preserve');
elseif endsWith(inFile, '.mat')
    S = load(inFile);
    if isfield(S, 'pupil_data')
        T = array2table(S.pupil_data, 'VariableNames', ...
            {'time','left_x','left_y','left_pupil','right_x','right_y','right_pupil','trigger'});
    else
        error('MAT file missing pupil_data.');
    end
else
    error('Unsupported input file type.');
end

% normalize column names
fprintf('Columns read: ');
disp(T.Properties.VariableNames);
vars = lower(string(T.Properties.VariableNames));
col = @(name) find(vars == name, 1, 'first');

req = {"time","left_x","left_y","left_pupil","right_x","right_y","right_pupil","trigger"};
for i = 1:numel(req)
    if isempty(col(req{i}))
        error('Missing column: %s', req{i});
    end
end

% extract
time = T{:, col("time")};
left_pupil = T{:, col("left_pupil")};
right_pupil = T{:, col("right_pupil")};
trigger = T{:, col("trigger")};

%% --------- Blink handling ---------
left_pupil(left_pupil == 0) = NaN;
right_pupil(right_pupil == 0) = NaN;

% if either eye is NaN, set both NaN
nanLeft = isnan(left_pupil);
nanRight = isnan(right_pupil);
left_pupil(nanRight) = NaN;
right_pupil(nanLeft) = NaN;

isBlink = isnan(left_pupil);
blinkIdx = find(isBlink);

% pad blink window
for k = 1:numel(blinkIdx)
    i0 = max(blinkIdx(k) - blinkWindow, 1);
    i1 = min(blinkIdx(k) + blinkWindow, numel(left_pupil));
    left_pupil(i0:i1) = NaN;
    right_pupil(i0:i1) = NaN;
end

% interpolate
left_pupil = fillmissing(left_pupil, 'linear', 'EndValues', 'none');
right_pupil = fillmissing(right_pupil, 'linear', 'EndValues', 'none');

mean_pupil = (left_pupil + right_pupil) / 2;

%% --------- Optional trimming by trigger ---------
keepIdx = true(size(time));
if ~isempty(startTrigger)
    sIdx = find(trigger == startTrigger, 1, 'last');
    if ~isempty(sIdx)
        keepIdx(1:sIdx-1) = false;
    end
end
if ~isempty(endTrigger)
    eIdx = find(trigger == endTrigger, 1, 'first');
    if ~isempty(eIdx)
        keepIdx(eIdx+1:end) = false;
    end
end

%% --------- Save ---------
Tclean = T;
Tclean{:, col("left_pupil")} = left_pupil;
Tclean{:, col("right_pupil")} = right_pupil;
Tclean.mean_pupil = mean_pupil;
Tclean.is_blink = isBlink;
Tclean = Tclean(keepIdx, :);

writetable(Tclean, pupilCsvClean);
save(pupilMatClean, 'Tclean');

fprintf('Saved cleaned CSV: %s\n', pupilCsvClean);
fprintf('Saved cleaned MAT: %s\n', pupilMatClean);

end
