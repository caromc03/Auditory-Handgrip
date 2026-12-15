function eyecleaning_handgrip(paths, s)
% EYECLEANING_HANDGRIP  Blink interpolation + tracking-loss handling for one run's pupil CSV (from convert_eyelink_asc.py).
%
% Usage:  eyecleaning_handgrip(paths, s)    s = 0 (training run), 1 or 2 (main sessions)
% Output: cleaned CSV and MAT (effort_run_files(paths, s).pupilCsvClean / .pupilMatClean) with
%           left_pupil, right_pupil   blinks interpolated, tracking loss left as NaN (per eye)
%           mean_pupil                two-eye average: NaN wherever either eye is lost
%           is_blink                  raw missing sample in either eye (same meaning as before)
%           interp_left, interp_right samples filled by the blink interpolation (per eye)
%           lost_left, lost_right     tracking loss incl. its pad = NaN in that eye (per eye)
%         The MAT also holds pupilQC: per-eye coverage, longest loss and where it starts, loss per
%         tenth of the run and a gap-duration histogram, printed below as well.
%
% Gap rule. Each eye's missing samples (pupil 0) are padded by blinkPadMs on each side and grouped
% into runs. A padded run up to maxGapMs long is a blink; longer is tracking loss (one eye lost
% behind glasses, both eyes lost, a flicker train that merges into one long run). Blinks are handled
% on both eyes together (a blink seen by one camera is a blink): NaN in both eyes, then linear
% interpolation. Loss stays NaN in the eye that lost tracking only; the other eye keeps its samples.
% No interpolation ever bridges a loss: a blink run that touches a loss run merges with it and stays
% NaN. Which signal runs the analysis (mean, left or right) is decided per session downstream
% (effort_pupil_timeline / analyze_pupil_handgrip), not here.
%
% Works at any EyeLink sampling rate: the pad is given in ms and converted to samples from the
% file's own sample interval, and 2000 Hz files (two samples per integer ms in the ASC) get their
% duplicate timestamps spread to .0 / .5 ms so time is strictly increasing.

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

blinkPadMs = 150;   % pad on each side of every missing sample, in ms (independent of sampling rate)
maxGapMs   = 800;   % padded missing run up to this long = blink (interpolated); longer = tracking loss (NaN)

% QC printout only (the "!" marks, nothing is changed by them)
lossFlagPct = 10;   % flag an eye lost for more than this % of the run
lossFlagSec = 10;   % or with a single loss longer than this, in s
histEdgesMs = unique([0 250 500 maxGapMs 2000 10000 Inf]);   % bins of the gap-duration histogram (padded runs)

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
time        = local_dedupe_time(time);   % 2000 Hz ASC prints the same integer ms twice per pair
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

% sample interval and pad in samples
dtMs        = median(diff(time));           % 0.5 ms at 2000 Hz, 1 ms at 1000 Hz
blinkWindow = round(blinkPadMs / dtMs);     % samples on each side of a missing sample

%% --------- Gaps: blinks (interpolated) vs tracking loss (left NaN) ---------
% 1. missing samples per eye (the converter writes 0 when the eye is not tracked)
missL = ~isfinite(left_pupil)  | left_pupil  == 0;
missR = ~isfinite(right_pupil) | right_pupil == 0;
left_pupil(missL)  = NaN;
right_pupil(missR) = NaN;
isBlink = missL | missR;                    % is_blink column: raw missing in either eye, as before

% 2. per eye: pad, group into runs, classify each run by its length
[blinkL, lostL, gapsL] = local_classify_gaps(missL, time, dtMs, blinkWindow, maxGapMs);
[blinkR, lostR, gapsR] = local_classify_gaps(missR, time, dtMs, blinkWindow, maxGapMs);

% 3. blinks, combined: a blink seen by either camera is removed from both eyes
blinkAny = blinkL | blinkR;
left_pupil(blinkAny)  = NaN;
right_pupil(blinkAny) = NaN;

% 4. per eye: interpolate the blinks, keep the loss as NaN (a blink run touching a loss joins it)
[left_pupil,  interpL, lostL] = local_fill_blinks(left_pupil,  lostL);
[right_pupil, interpR, lostR] = local_fill_blinks(right_pupil, lostR);

% 5. two-eye average: NaN by arithmetic wherever either eye is lost
if strcmp(paths.subjectID, 'sub005')
    % sub005 only: left eye was never tracked (EyeLink technical issue, not real tracking loss), which
    % would otherwise make mean_pupil NaN for the entire run. Fall back to whichever eye has data.
    mean_pupil = mean([left_pupil, right_pupil], 2, 'omitnan');
else
    mean_pupil = (left_pupil + right_pupil) / 2;
end

%% --------- QC ---------
qcL = local_eye_stats(missL, interpL, lostL, gapsL, time, histEdgesMs);
qcR = local_eye_stats(missR, interpR, lostR, gapsR, time, histEdgesMs);
bothValidPct = 100 * mean(~lostL & ~lostR);

fprintf('%s: %d samples at %.0f Hz; pad = %d ms = %d samples per side; blink gap limit = %d ms (longer = tracking loss, left NaN)\n', ...
    f.tag, numel(time), 1000 / dtMs, blinkPadMs, blinkWindow, maxGapMs);
fprintf('  %-6s %8s %8s %8s   %s\n', 'eye', 'missing', 'interp', 'lost', 'longest loss (start)');
fprintf('  %-6s %7.1f%% %7.1f%% %7.1f%%   %s\n', 'left',  qcL.missingPct, qcL.interpPct, qcL.lostPct, local_loss_str(qcL));
fprintf('  %-6s %7.1f%% %7.1f%% %7.1f%%   %s\n', 'right', qcR.missingPct, qcR.interpPct, qcR.lostPct, local_loss_str(qcR));
fprintf('  mean_pupil valid (both eyes tracked): %.1f%% of the run\n', bothValidPct);
fprintf('  lost per tenth of run (%%)  left : %s\n', sprintf('%6.1f', qcL.lostPerTenthPct));
fprintf('                             right: %s\n', sprintf('%6.1f', qcR.lostPerTenthPct));
histLabels = local_hist_labels(histEdgesMs);
fprintf('  padded gap runs by duration (ms): %s\n', sprintf('%11s', histLabels{:}));
fprintf('    left                            %s\n', sprintf('%11d', qcL.gapHistCounts));
fprintf('    right                           %s\n', sprintf('%11d', qcR.gapHistCounts));

flagL = qcL.lostPct > lossFlagPct || qcL.longestLossSec > lossFlagSec;
flagR = qcR.lostPct > lossFlagPct || qcR.longestLossSec > lossFlagSec;
if ~flagL && ~flagR
    fprintf('  Result: both eyes tracked (lost left %.1f%%, right %.1f%%); mean_pupil usable.\n', qcL.lostPct, qcR.lostPct);
else
    if flagL, fprintf('  Result: ! left eye lost tracking for %.1f%% of the run (longest %.0f s, %.0f%% into the run)\n', qcL.lostPct, qcL.longestLossSec, 100 * qcL.longestLossStartFrac); end
    if flagR, fprintf('  Result: ! right eye lost tracking for %.1f%% of the run (longest %.0f s, %.0f%% into the run)\n', qcR.lostPct, qcR.longestLossSec, 100 * qcR.longestLossStartFrac); end
    fprintf('          mean_pupil is NaN there (%.1f%% valid); left alone covers %.1f%%, right alone %.1f%%. The eye is chosen per session downstream.\n', ...
        bothValidPct, 100 - qcL.lostPct, 100 - qcR.lostPct);
end

pupilQC = struct('tag', f.tag, 'nSamples', numel(time), 'fsHz', 1000 / dtMs, 'blinkPadMs', blinkPadMs, ...
    'maxGapMs', maxGapMs, 'histEdgesMs', histEdgesMs, 'left', qcL, 'right', qcR, 'bothValidPct', bothValidPct, ...
    'flagLeft', flagL, 'flagRight', flagR);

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
Tclean.(col('time'))         = time;
Tclean.(col('left_pupil'))  = left_pupil;
Tclean.(col('right_pupil')) = right_pupil;
Tclean.mean_pupil   = mean_pupil;
Tclean.is_blink     = isBlink;
Tclean.interp_left  = interpL;
Tclean.interp_right = interpR;
Tclean.lost_left    = lostL;
Tclean.lost_right   = lostR;
Tclean = Tclean(keepIdx, :);

outDir = fileparts(pupilCsvClean);
if ~isempty(outDir) && ~exist(outDir, 'dir'), mkdir(outDir); end
writetable(Tclean, pupilCsvClean);
save(pupilMatClean, 'Tclean', 'pupilQC');

fprintf('Saved cleaned CSV: %s\n', pupilCsvClean);
fprintf('Saved cleaned MAT: %s\n', pupilMatClean);
end

%% ========================================================================
function [st, en] = local_runs(mask)
% Start / end indices of the runs of true in a logical vector.
d  = diff([false; logical(mask(:)); false]);
st = find(d == 1);
en = find(d == -1) - 1;
end

function [blink, lost, gaps] = local_classify_gaps(miss, time, dtMs, w, maxGapMs)
% Pad the missing samples of one eye by w samples on each side, group into runs and classify each
% run: duration <= maxGapMs is a blink, longer is tracking loss. gaps lists every padded run.
padded   = movmax(double(miss), 2 * w + 1) > 0;
[st, en] = local_runs(padded);
durMs    = time(en) - time(st) + dtMs;
isLost   = durMs > maxGapMs;
blink = false(size(miss));
lost  = false(size(miss));
for k = 1:numel(st)
    if isLost(k)
        lost(st(k):en(k)) = true;
    else
        blink(st(k):en(k)) = true;
    end
end
gaps = table(st, en, (time(st) - time(1)) / 1000, durMs, isLost, ...
    'VariableNames', {'startIdx', 'endIdx', 'startSec', 'durMs', 'lost'});
end

function [x, filled, lost] = local_fill_blinks(x, lost)
% Linear interpolation of the NaN runs of one eye, except the loss: a NaN run that touches the
% (padded) loss mask is merged into it and left NaN, so no line is ever drawn across a loss or off
% an anchor sample inside its pad. Leading / trailing NaN runs cannot be filled and count as loss.
wasNaN   = isnan(x);
[st, en] = local_runs(wasNaN);
for k = 1:numel(st)
    if any(lost(st(k):en(k)))
        lost(st(k):en(k)) = true;
    end
end
x       = fillmissing(x, 'linear', 'EndValues', 'none');
x(lost) = NaN;
lost    = isnan(x);
filled  = wasNaN & ~lost;
end

function q = local_eye_stats(miss, filled, lost, gaps, time, histEdgesMs)
% Coverage numbers for one eye (fractions of the whole file).
n = numel(miss);
q.missingPct = 100 * mean(miss);
q.interpPct  = 100 * mean(filled);
q.lostPct    = 100 * mean(lost);
[ls, le] = local_runs(lost);
if isempty(ls)
    q.longestLossSec = 0; q.longestLossStartSec = NaN; q.longestLossStartFrac = NaN;
else
    d = (time(le) - time(ls)) / 1000;
    [q.longestLossSec, k]   = max(d);
    q.longestLossStartSec  = (time(ls(k)) - time(1)) / 1000;
    q.longestLossStartFrac = ls(k) / n;
end
q.nLossRuns = numel(ls);
edges = round(linspace(0, n, 11));
q.lostPerTenthPct = zeros(1, 10);
for k = 1:10
    q.lostPerTenthPct(k) = 100 * mean(lost(edges(k) + 1:edges(k + 1)));
end
q.gapHistCounts = histcounts(gaps.durMs, histEdgesMs);
q.gaps = gaps;
end

function s = local_loss_str(q)
if q.longestLossSec == 0
    s = 'none';
else
    s = sprintf('%.1f s at %.1f s (%.0f%% into the run)', q.longestLossSec, q.longestLossStartSec, 100 * q.longestLossStartFrac);
end
end

function labels = local_hist_labels(edges)
labels = cell(1, numel(edges) - 1);
for i = 1:numel(edges) - 1
    if isinf(edges(i + 1))
        labels{i} = sprintf('>%g', edges(i));
    else
        labels{i} = sprintf('%g-%g', edges(i), edges(i + 1));
    end
end
end

function t = local_dedupe_time(t)
% EyeLink ASC only has 1 ms time resolution, so at 2000 Hz each ms value is printed twice (once
% per sample). Spread duplicate runs evenly across the ms so time is strictly increasing, as
% required by interp1 in analyze_pupil_handgrip.
n = numel(t);
i = 1;
while i <= n
    j = i;
    while j < n && t(j + 1) == t(i)
        j = j + 1;
    end
    count = j - i + 1;
    if count > 1
        t(i:j) = t(i) + (0:count - 1)' / count;
    end
    i = j + 1;
end
end
