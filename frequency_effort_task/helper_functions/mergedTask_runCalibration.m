function calibration = mergedTask_runCalibration(window, devices, prefs, abortKey)
% mergedTask_runCalibration
% -------------------------------------------------------------------------
% Fish-style calibration loop:
% - free-running getMostRecentSample() reads (no per-read wait)
% - screen redraws capped by prefs.effortDrawHz
% - dynamic calibration bar based on running peak unless prefs say fixed
% -------------------------------------------------------------------------

calibration = struct();
calibration.skipped = false;
calibration.zeroOffset = NaN;
calibration.mvcAttempts = struct('raw', {}, 'ts', {}, 'eff', {}, 'peakEffort', {}, 'meanEffort', {});
calibration.mvcPeaks = [];
calibration.mvcReferencePeak = NaN;
calibration.mvcBestAttemptIdx = NaN;
calibration.lowThr = NaN;
calibration.highThr = NaN;
calibration.lowThresholdPctOfMVC = prefs.lowThresholdPctOfMVC;
calibration.highThresholdPctOfMVC = prefs.highThresholdPctOfMVC;
calibration.taskBarMaxMode = string(local_pref(prefs, 'taskBarMaxMode', 'CALIBRATION_MAX'));
calibration.calibTime = datetime('now');

if ~prefs.useHandgrip && prefs.skipCalibrationWhenNoHandgrip
    calibration.skipped = true;
    return;
end

cx = window.centerX;
cy = window.centerY;
barW = min(600, 0.8 * window.screenX);
barH = 40;
barRect = CenterRectOnPoint([0 0 barW barH], cx, cy + 80);

local_show_message(window, prefs, ['We will first calibrate your effort levels. \n\n'...
                                   'There will be a timed rest (only hold handgrip), then you will squeeze as hard as you can 3 times \n\n'... 
                                   'Hold the handgrip with you left hand. Do NOT squeeze yet. \n\n' ...
                                   'press SPACE']);
local_wait_for_space(abortKey, prefs);
[baselineRaw, baselineTs] = local_collect_stage(window, prefs, abortKey, barRect, cy, prefs.baselineCalibSec, 'BASELINE / REST', 0, false);
zeroOffset = mean(baselineRaw, 'omitnan');

nCal = prefs.mvcCalibrationRepeats;
mvcAttempts = repmat(struct('raw', [], 'ts', [], 'eff', [], 'peakEffort', NaN, 'meanEffort', NaN), nCal, 1);
mvcPeaks = nan(nCal, 1);

for k = 1:nCal
    local_show_message(window, prefs, sprintf(['Maximum effort %d of %d' newline newline ...
        'Squeeze as hard as you can!' newline newline 'Press SPACE to begin'], k, nCal));
    local_wait_for_space(abortKey, prefs);

    [raw, ts] = local_collect_stage(window, prefs, abortKey, barRect, cy, prefs.mvcCalibSqueezeSec, sprintf('MAX SQUEEZE %d/%d', k, nCal), zeroOffset);
    eff = max(0, raw - zeroOffset);
    mvcAttempts(k).raw = raw;
    mvcAttempts(k).ts = ts;
    mvcAttempts(k).eff = eff;
    mvcAttempts(k).peakEffort = max(eff, [], 'omitnan');
    mvcAttempts(k).meanEffort = mean(eff, 'omitnan');
    mvcPeaks(k) = mvcAttempts(k).peakEffort;

    if k < nCal
        local_show_message(window, prefs, ['Release the grip fully.' newline newline ...
            'Rest briefly before the next squeeze.' newline newline 'Press SPACE to continue']);
        local_wait_for_space(abortKey, prefs);
    end
end

validIdx = find(isfinite(mvcPeaks));
if isempty(validIdx)
    error('Calibration failed: no valid MVC peaks were collected.');
end
[bestPeak, relIdx] = max(mvcPeaks(validIdx));
bestIdx = validIdx(relIdx);
lowThr = max(prefs.minThresholdVolts, prefs.lowThresholdPctOfMVC  * bestPeak);
highThr = max(prefs.minThresholdVolts, prefs.highThresholdPctOfMVC * bestPeak);

calibration.zeroOffset = zeroOffset;
calibration.baselineRaw = baselineRaw;
calibration.baselineTs = baselineTs;
calibration.mvcAttempts = mvcAttempts;
calibration.mvcPeaks = mvcPeaks;
calibration.mvcReferencePeak = bestPeak;
calibration.mvcBestAttemptIdx = bestIdx;
calibration.lowThr = lowThr;
calibration.highThr = highThr;
calibration.taskBarMaxRecommended = local_task_bar_max_from_calibration(bestPeak, prefs);
calibration.calibTime = datetime('now');

local_show_message(window, prefs, sprintf(['Calibration complete!' newline newline ...
    'Baseline = %.4f V' newline ...
    'Best peak = %.4f V' newline ...
    'Low thr (%.0f%%%% MVC)  = %.4f V' newline ...
    'High thr (%.0f%%%% MVC) = %.4f V' newline newline ...
    'Press SPACE to continue'], ...
    zeroOffset, bestPeak, 100 * prefs.lowThresholdPctOfMVC, lowThr, ...
    100 * prefs.highThresholdPctOfMVC, highThr));
local_wait_for_space(abortKey, prefs);
end

function [vals, ts] = local_collect_stage(window, prefs, abortKey, barRect, cy, T, stageName, zeroRef, showBar)
if nargin < 8
    zeroRef = 0;
end
if nargin < 9
    showBar = true;
end

drawInterval = 1 / max(1, local_pref(prefs, 'effortDrawHz', 30));
controlInterval = 1 / max(1, local_pref(prefs, 'effortControlHz', 50));
controlWindowSec = max(controlInterval, local_pref(prefs, 'effortControlWindowSec', 0.10));
controlMethod = upper(string(local_pref(prefs, 'effortControlMethod', 'MEAN')));
abortInterval = local_pref(prefs, 'abortPollIntervalSec', 0.025);
yieldSec = local_pref(prefs, 'effortLoopYieldSec', 0.0);
capacity = max(5000, ceil(T * local_pref(prefs, 'effortMaxExpectedHz', 500) * 2));

vals = nan(capacity, 1);
ts = nan(capacity, 1);
sampleIdx = 0;
t0 = GetSecs();
tEnd = t0 + T;
lastDraw = -inf;
nextAbort = t0;
nextControl = t0 + controlInterval;
latestEff = 0;
displayEff = 0;
runningPeakEff = 0;
bucketSum = 0;
bucketN = 0;
controlHist = [];
controlHistTime = [];

local_draw_stage(window, prefs, stageName, T, displayEff, runningPeakEff, barRect, cy, showBar);

while GetSecs() < tEnd
    nowT = GetSecs();
    if nowT >= nextAbort
        local_abort_guard(abortKey);
        nextAbort = nowT + abortInterval;
    end

    raw = mergedTask_readEffortVolt(prefs);
    nowT = GetSecs();

    sampleIdx = sampleIdx + 1;
    if sampleIdx > numel(vals)
        vals = [vals; nan(capacity, 1)]; %#ok<AGROW>
        ts = [ts; nan(capacity, 1)]; %#ok<AGROW>
    end
    vals(sampleIdx) = raw;
    ts(sampleIdx) = nowT;

    latestEff = max(0, raw - zeroRef);
    if latestEff > runningPeakEff
        runningPeakEff = latestEff;
    end
    bucketSum = bucketSum + latestEff;
    bucketN = bucketN + 1;

    if nowT >= nextControl
        if bucketN > 0
            switch controlMethod
                case "LATEST"
                    controlEff = latestEff;
                otherwise
                    controlEff = bucketSum / bucketN;
            end
        else
            controlEff = latestEff;
        end
        bucketSum = 0;
        bucketN = 0;

        controlHist(end+1,1) = controlEff; %#ok<AGROW>
        controlHistTime(end+1,1) = nowT; %#ok<AGROW>
        keepIdx = controlHistTime >= (nowT - controlWindowSec);
        controlHist = controlHist(keepIdx);
        controlHistTime = controlHistTime(keepIdx);
        if ~isempty(controlHist)
            displayEff = mean(controlHist, 'omitnan');
        else
            displayEff = controlEff;
        end

        while nextControl <= nowT
            nextControl = nextControl + controlInterval;
        end
    end

    if (nowT - lastDraw) >= drawInterval
        timeLeft = max(0, tEnd - nowT);
        local_draw_stage(window, prefs, stageName, timeLeft, displayEff, runningPeakEff, barRect, cy, showBar);
        lastDraw = nowT;
    end

    if yieldSec > 0
        WaitSecs('YieldSecs', yieldSec);
    end
end

vals = vals(1:sampleIdx);
ts = ts(1:sampleIdx);
end

function local_draw_stage(window, prefs, stageName, timeLeft, displayEff, runningPeakEff, barRect, cy, showBar)
if nargin < 9
    showBar = true;
end
barMax = local_calibration_bar_max(runningPeakEff, prefs);
Screen('FillRect', window.onScreen, prefs.bgColor);
if showBar
    local_draw_bar(window, prefs, displayEff, barMax, barRect);
end
Screen('TextStyle', window.onScreen, 0);
Screen('TextSize', window.onScreen, prefs.instructions.textSize);
Screen('TextFont', window.onScreen, prefs.instructions.textFont);
if showBar
    stageText = sprintf('%s\n\n%.1f s left\n\n%.4f V', stageName, timeLeft, displayEff);
else
    stageText = sprintf('%s\n\n%.1f s left', stageName, timeLeft);
end
DrawFormattedText(window.onScreen, stageText, 'center', cy - 100, prefs.txtColor);
Screen('Flip', window.onScreen);
end

function local_draw_bar(window, prefs, eff, barMax, barRect)
barMax = max(barMax, 1e-6);
frac = min(max(eff, 0), barMax) / barMax;
Screen('FillRect', window.onScreen, prefs.barBackColor, barRect);
Screen('FrameRect', window.onScreen, prefs.barFrameColor, barRect, 2);
w = barRect(3) - barRect(1);
wFill = round(max(1, frac * w));
Screen('FillRect', window.onScreen, prefs.barFillColor, [barRect(1), barRect(2), barRect(1) + wFill, barRect(4)]);
DrawFormattedText(window.onScreen, '0', barRect(1) - 10, barRect(4) + 25, [150 150 150]);
DrawFormattedText(window.onScreen, sprintf('%.2fV', barMax), barRect(3) - 55, barRect(4) + 25, [150 150 150]);
end

function barMax = local_calibration_bar_max(runningPeakEff, prefs)
mode = upper(string(local_pref(prefs, 'calibrationBarMaxMode', 'RUNNING_PEAK')));
switch mode
    case "FIXED"
        barMax = local_pref(prefs, 'calibrationBarMaxFixed', 0.03);
    otherwise
        minBar = local_pref(prefs, 'calibrationBarMinimum', 0.05);
        headroomFrac = local_pref(prefs, 'calibrationBarHeadroomFrac', 0.10);
        maxBar = local_pref(prefs, 'calibrationBarMaxFixed', 0.50);
        barMax = max(minBar, runningPeakEff * (1 + headroomFrac));
        barMax = min(barMax, maxBar);
end
barMax = max(barMax, 1e-6);
end

function barMax = local_task_bar_max_from_calibration(bestPeak, prefs)
mode = upper(string(local_pref(prefs, 'taskBarMaxMode', 'CALIBRATION_MAX')));
switch mode
    case "FIXED"
        barMax = local_pref(prefs, 'taskBarMaxFixed', prefs.barMaxScale);
    case "THRESHOLD_HEADROOM"
        barMax = local_pref(prefs, 'taskBarMaxFixed', prefs.barMaxScale);
    otherwise
        barMax = bestPeak * local_pref(prefs, 'taskBarMaxMultiplier', 1.0);
end
barMax = max(barMax, local_pref(prefs, 'taskBarMaxMinimum', 0.05));
end

function local_show_message(window, prefs, msg)
Screen('TextStyle', window.onScreen, 0);
Screen('TextSize', window.onScreen, prefs.instructions.textSize);
Screen('TextFont', window.onScreen, prefs.instructions.textFont);
Screen('FillRect', window.onScreen, prefs.bgColor);
DrawFormattedText(window.onScreen, msg, 'center', 'center', prefs.txtColor);
Screen('Flip', window.onScreen);
end

function local_wait_for_space(abortKey, prefs)
mergedTask_waitForSpace(prefs, abortKey, prefs.instructions.pageMinReadSec);
end

function local_abort_guard(abortKey)
[kd, ~, kc] = KbCheck(-1);
if kd && kc(abortKey)
    error('User:Abort', 'Aborted by user.');
end
end

function v = local_pref(prefs, fieldName, defaultValue)
if isfield(prefs, fieldName) && ~isempty(prefs.(fieldName))
    v = prefs.(fieldName);
else
    v = defaultValue;
end
end
