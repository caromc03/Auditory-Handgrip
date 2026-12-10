function [gate] = mergedTask_runEffortGate(window, ioObj, devices, prefs, calibration, spec, context, abortKey, plannedKeyIdx)
% mergedTask_runEffortGate
% -------------------------------------------------------------------------
% effort gate on getMostRecentSample():
% - free-running raw reads for logging
% - smoother 50 Hz control signal for the bar / hold logic
% - robust to simulated no-handgrip runs with skipped calibration
% The partner's note (key index plannedKeyIdx of the tone bank) is played IMMEDIATELY when the
% threshold is first crossed, through mergedTask_playKeySound (same call pattern and onset timestamp
% as the old mergedTask_playAngleSound).
% After the hold (prefs.holdMs) completes, a release screen is shown.
% Screen luminance (2026-11-03): the squeeze screen's text uses prefs.effortCue.textColor (the matched
% grey, falls back to prefs.txtColor if the field is missing) so that the squeeze, release and fixation
% screens carry about the same light; the bar colours come from prefs.barBackColor / barFrameColor.
% -------------------------------------------------------------------------

gate = struct();
gate.success = false;
gate.failureReason = "";
gate.cueOnset = NaN;
gate.thresholdOnset = NaN;
gate.gateEnd = NaN;
gate.meanEffort = NaN;
gate.peakEffort = NaN;
gate.soundOnset = NaN;
gate.soundLabel = '';
gate.resolvedKeyIdx = NaN;
gate.nSoundsPlayed = 0;
gate.trace = struct('t_trial', [], 'v', [], 't_abs0', NaN);
gate.releaseTrace = struct('t_abs', [], 'v', []);
gate.triggerRows = table('Size', [0 3], 'VariableTypes', {'double','double','string'}, 'VariableNames', {'timestamp','code','label'});

if isfield(context, 'cueOnset') && isfinite(context.cueOnset)
    gate.cueOnset = context.cueOnset;
else
    gate.cueOnset = GetSecs();
end

% Simulated (no-handgrip) path: draw the cue, wait the fake delay, fire the
% threshold + sound triggers, play the sound, simulate the hold, then release.
% (Only LOW_EFFORT / HIGH_EFFORT exist now; the old NO_EFFORT switch was removed.)
thr = local_threshold_for_type(calibration, spec.effortType, prefs);
barMax = local_compute_task_bar_max(calibration, prefs, thr);

if ~prefs.useHandgrip && prefs.simulateEffortWhenNoHandgrip
    local_draw_effort_screen(window, prefs, spec.effortType, thr, thr, barMax, context, []);
    mergedTask_waitOrAbort(prefs.simulatedEffortDelaySec, abortKey);
    gate.thresholdOnset = GetSecs();
    thrCode = mergedTask_eventCode(prefs, 'THRESHOLD_CROSS', spec.effortType, spec.subblockType);
    thrLabel = sprintf('THRESHOLD_%s_%s_SIMULATED', upper(spec.effortType), upper(spec.subblockType));
    gate.triggerRows = [gate.triggerRows; mergedTask_sendTrigger(ioObj, devices, prefs, thrCode, thrLabel)];
    % Play sound immediately at simulated threshold cross
    gate.nSoundsPlayed = gate.nSoundsPlayed + 1;
    [gate.soundOnset, gate.soundLabel, gate.resolvedKeyIdx] = mergedTask_playKeySound(devices, prefs, plannedKeyIdx, 'note');
    sndCode = mergedTask_eventCode(prefs, 'SOUND_ONSET', spec.effortType, spec.subblockType);
    sndRow  = mergedTask_sendTrigger(ioObj, devices, prefs, sndCode, sprintf('SOUND_ONSET_%s_%s_SIMULATED', upper(spec.effortType), upper(spec.subblockType)));
    sndRow.timestamp = gate.soundOnset;
    gate.triggerRows = [gate.triggerRows; sndRow];
    % Simulate hold then show release screen
    mergedTask_waitOrAbort(prefs.holdMs / 1000, abortKey);
    Screen('FillRect', window.onScreen, prefs.bgColor);
    Screen('TextSize', window.onScreen, local_pref(prefs.effortCue, 'releaseTextSize', 56));
    DrawFormattedText(window.onScreen, 'Let go -- Good job!', 'center', 'center', prefs.releaseTextColor);
    Screen('Flip', window.onScreen);
    mergedTask_waitOrAbort(prefs.releaseScreenSec, abortKey);
    gate.success = true;
    gate.gateEnd = GetSecs();
    gate.meanEffort = thr;
    gate.peakEffort = thr;
    return;
end

thr = local_threshold_for_type(calibration, spec.effortType, prefs);
if ~isfinite(thr)
    error('Threshold is not available for effort type %s.', spec.effortType);
end
barMax = local_compute_task_bar_max(calibration, prefs, thr);
drawInterval = 1 / max(1, local_pref(prefs, 'effortDrawHz', 30));
controlInterval = 1 / max(1, local_pref(prefs, 'effortControlHz', 50));
controlWindowSec = max(controlInterval, local_pref(prefs, 'effortControlWindowSec', 0.10));
dipGraceSec = max(0, local_pref(prefs, 'effortDipGraceMs', 100) / 1000);
controlMethod = upper(string(local_pref(prefs, 'effortControlMethod', 'MEAN')));
abortInterval = local_pref(prefs, 'abortPollIntervalSec', 0.025);
yieldSec = local_pref(prefs, 'effortLoopYieldSec', 0.0);
capacity = max(5000, ceil(prefs.squeezeWindowMax * local_pref(prefs, 'effortMaxExpectedHz', 500) * 2));

barW = min(600, 0.8 * window.screenX);
barH = 40;
barRect = CenterRectOnPoint([0 0 barW barH], window.centerX, window.centerY + 80);

t_trial = nan(capacity, 1);
v_trial = nan(capacity, 1);
actualSamples = 0;
firstAboveTime = NaN;
belowSince = NaN;
latestEff = 0;
controlEff = 0;
displayEff = 0;
sumEff = 0;
maxEff = -Inf;
freezeCount = 0;
lastRaw = NaN;
controlHist = [];
controlHistTime = [];
bucketSum = 0;
bucketN = 0;

zeroOffset = local_zero_offset(calibration);
t0 = GetSecs();
tEnd = t0 + prefs.squeezeWindowMax;
lastDraw = -inf;
nextAbort = t0;
nextControl = t0 + controlInterval;

local_draw_effort_screen(window, prefs, spec.effortType, displayEff, thr, barMax, context, barRect);

while GetSecs() < tEnd && ~gate.success
    nowT = GetSecs();
    if nowT >= nextAbort
        local_abort_guard(abortKey);
        nextAbort = nowT + abortInterval;
    end

    raw = mergedTask_readEffortVolt(prefs);
    nowT = GetSecs();
    eff = max(0, raw - zeroOffset);
    latestEff = eff;

    actualSamples = actualSamples + 1;
    if actualSamples > numel(t_trial)
        t_trial = [t_trial; nan(capacity, 1)]; %#ok<AGROW>
        v_trial = [v_trial; nan(capacity, 1)]; %#ok<AGROW>
    end
    t_trial(actualSamples) = nowT - t0;
    v_trial(actualSamples) = eff;

    sumEff = sumEff + eff;
    if eff > maxEff
        maxEff = eff;
    end

    bucketSum = bucketSum + eff;
    bucketN = bucketN + 1;

    if isequaln(raw, lastRaw)
        freezeCount = freezeCount + 1;
        if freezeCount == prefs.freezeWarnRepeats
            fprintf('[BIOPAC warning] repeated identical value %d times at %.6f V\n', freezeCount, raw);
        end
    else
        freezeCount = 0;
        lastRaw = raw;
    end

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

        if displayEff >= thr
            if isnan(firstAboveTime)
                firstAboveTime = nowT;
                belowSince = NaN;
                gate.thresholdOnset = nowT;
                thrCode = mergedTask_eventCode(prefs, 'THRESHOLD_CROSS', spec.effortType, spec.subblockType);
                thrLabel = sprintf('THRESHOLD_%s_%s', upper(spec.effortType), upper(spec.subblockType));
                gate.triggerRows = [gate.triggerRows; mergedTask_sendTrigger(ioObj, devices, prefs, thrCode, thrLabel)]; %#ok<AGROW>
                % Play sound immediately at threshold cross
                gate.nSoundsPlayed = gate.nSoundsPlayed + 1;
                [gate.soundOnset, gate.soundLabel, gate.resolvedKeyIdx] = mergedTask_playKeySound(devices, prefs, plannedKeyIdx, 'note');
                sndCode = mergedTask_eventCode(prefs, 'SOUND_ONSET', spec.effortType, spec.subblockType);
                sndRow  = mergedTask_sendTrigger(ioObj, devices, prefs, sndCode, sprintf('SOUND_ONSET_%s_%s', upper(spec.effortType), upper(spec.subblockType)));
                sndRow.timestamp = gate.soundOnset;
                gate.triggerRows = [gate.triggerRows; sndRow];
            else
                belowSince = NaN;
            end

            if ((nowT - firstAboveTime) * 1000) >= prefs.holdMs
                gate.success = true;
                gate.gateEnd = GetSecs();
                % Show release screen
                Screen('FillRect', window.onScreen, prefs.bgColor);
                Screen('TextSize', window.onScreen, local_pref(prefs.effortCue, 'releaseTextSize', 56));
                DrawFormattedText(window.onScreen, 'Let go -- Good job!', 'center', 'center', prefs.releaseTextColor);
                Screen('Flip', window.onScreen);
                [rel_t, rel_v] = mergedTask_waitAndSampleEffort(prefs.releaseScreenSec, abortKey, prefs, zeroOffset);
                gate.releaseTrace.t_abs = rel_t;
                gate.releaseTrace.v     = rel_v;
                break;
            end
        else
            if ~isnan(firstAboveTime)
                if isnan(belowSince)
                    belowSince = nowT;
                elseif (nowT - belowSince) >= dipGraceSec
                    firstAboveTime = NaN;
                    belowSince = NaN;
                end
            end
        end
    end

    if ~prefs.minimalDisplay && (nowT - lastDraw) >= drawInterval
        local_draw_effort_screen(window, prefs, spec.effortType, displayEff, thr, barMax, context, barRect);
        lastDraw = nowT;
    end

    if yieldSec > 0
        WaitSecs('YieldSecs', yieldSec);
    end
end

gate.trace.t_trial = t_trial(1:actualSamples);
gate.trace.v = v_trial(1:actualSamples);
gate.trace.t_abs0 = t0;
gate.meanEffort = sumEff / max(actualSamples, 1);
gate.peakEffort = max(maxEff, 0);

if ~gate.success
    gate.failureReason = "THRESHOLD_NOT_REACHED";
    gate.gateEnd = GetSecs();
end
end

function thr = local_threshold_for_type(calibration, effortType, prefs)
thr = NaN;
switch upper(effortType)
    case 'LOW_EFFORT'
        if isstruct(calibration)
            if isfield(calibration, 'lowThr') && isfinite(calibration.lowThr)
                thr = calibration.lowThr;
            elseif isfield(calibration, 'lowThreshold') && isfinite(calibration.lowThreshold)
                thr = calibration.lowThreshold;
            end
        end
        if ~isfinite(thr) && ~prefs.useHandgrip && prefs.simulateEffortWhenNoHandgrip
            thr = local_fallback_threshold(prefs, 'LOW_EFFORT');
        end
    case 'HIGH_EFFORT'
        if isstruct(calibration)
            if isfield(calibration, 'highThr') && isfinite(calibration.highThr)
                thr = calibration.highThr;
            elseif isfield(calibration, 'highThreshold') && isfinite(calibration.highThreshold)
                thr = calibration.highThreshold;
            end
        end
        if ~isfinite(thr) && ~prefs.useHandgrip && prefs.simulateEffortWhenNoHandgrip
            thr = local_fallback_threshold(prefs, 'HIGH_EFFORT');
        end
end
end

function thr = local_fallback_threshold(prefs, effortType)
fallbackPeak = max([local_pref(prefs, 'taskBarMaxFixed', prefs.barMaxScale), local_pref(prefs, 'barMaxScale', 0.3), local_pref(prefs, 'taskBarMaxMinimum', 0.05), 0.05]);
switch upper(effortType)
    case 'LOW_EFFORT'
        thr = max(prefs.minThresholdVolts, prefs.lowThresholdPctOfMVC * fallbackPeak);
    case 'HIGH_EFFORT'
        thr = max(prefs.minThresholdVolts, prefs.highThresholdPctOfMVC * fallbackPeak);
    otherwise
        thr = NaN;
end
end

function zeroOffset = local_zero_offset(calibration)
zeroOffset = 0;
if isstruct(calibration) && isfield(calibration, 'zeroOffset') && isfinite(calibration.zeroOffset)
    zeroOffset = calibration.zeroOffset;
end
end

function local_draw_effort_screen(window, prefs, effortType, eff, thr, barMax, context, barRect)
if nargin < 8 || isempty(barRect)
    barW = min(600, 0.8 * window.screenX);
    barH = 40;
    barRect = CenterRectOnPoint([0 0 barW barH], window.centerX, window.centerY + 80);
end

Screen('FillRect', window.onScreen, prefs.bgColor);
local_draw_status_footer(window, prefs, context);

txtCol = local_text_color(prefs);
Screen('TextSize', window.onScreen, prefs.effortCue.titleTextSize);
DrawFormattedText(window.onScreen, sprintf('%s', strrep(upper(effortType), '_', ' ')), 'center', window.centerY - 190, txtCol);
Screen('TextSize', window.onScreen, prefs.effortCue.instructionTextSize);
DrawFormattedText(window.onScreen, 'Squeeze to the threshold, then let go and find your partner''s note', 'center', window.centerY - 110, txtCol);
local_draw_task_bar(window, prefs, eff, thr, barMax, barRect);
Screen('Flip', window.onScreen);
end

function local_draw_status_footer(window, prefs, context)
statusText = sprintf('Trial %d', context.soundTrialIndex);
Screen('TextStyle', window.onScreen, 0);
Screen('TextSize', window.onScreen, prefs.effortCue.statusTextSize);
Screen('TextFont', window.onScreen, prefs.instructions.textFont);
DrawFormattedText(window.onScreen, statusText, prefs.instructions.subtleStatusX, ...
    window.screenY - prefs.instructions.subtleStatusBottomMargin, prefs.effortCue.statusColor);
end

function local_draw_task_bar(window, prefs, eff, thr, barMax, barRect)
barMax = max(barMax, 1e-6);
effClipped = min(max(eff, 0), barMax);
frac = effClipped / barMax;

Screen('FillRect', window.onScreen, prefs.barBackColor, barRect);
Screen('FrameRect', window.onScreen, prefs.barFrameColor, barRect, 2);
w = barRect(3) - barRect(1);
wFill = round(max(1, frac * w));
Screen('FillRect', window.onScreen, prefs.barFillColor, [barRect(1), barRect(2), barRect(1) + wFill, barRect(4)]);
txtCol = local_text_color(prefs);
DrawFormattedText(window.onScreen, '0', barRect(1) - 10, barRect(4) + 50, txtCol);
DrawFormattedText(window.onScreen, sprintf('%.3fV', barMax), barRect(3) - 60, barRect(4) + 50, txtCol);
if local_pref(prefs.effortCue, 'showEffortReadout', true)
    DrawFormattedText(window.onScreen, sprintf('Effort: %.4fV', eff), 'center', barRect(2) - 35, txtCol);
end
if isfinite(thr) && thr > 0
    xThr = barRect(1) + min(1, thr / barMax) * w;
    Screen('DrawLine', window.onScreen, prefs.thrLineColor, xThr, barRect(2) - 6, xThr, barRect(4) + 6, 3);
end
end

function barMax = local_compute_task_bar_max(calibration, prefs, thr)
mode = upper(string(local_pref(prefs, 'taskBarMaxMode', 'CALIBRATION_MAX')));
switch mode
    case "FIXED"
        barMax = local_pref(prefs, 'taskBarMaxFixed', prefs.barMaxScale);
    case "THRESHOLD_HEADROOM"
        barMax = max(local_pref(prefs, 'taskBarMaxMinimum', 0.05), thr * (1 + prefs.barHeadroomFrac));
        barMax = min(barMax, local_pref(prefs, 'taskBarMaxFixed', prefs.barMaxScale));
    otherwise
        if isfield(calibration, 'mvcReferencePeak') && isfinite(calibration.mvcReferencePeak) && calibration.mvcReferencePeak > 0
            barMax = calibration.mvcReferencePeak * local_pref(prefs, 'taskBarMaxMultiplier', 1.0);
        else
            barMax = local_pref(prefs, 'taskBarMaxFixed', prefs.barMaxScale);
        end
end
barMax = max(barMax, local_pref(prefs, 'taskBarMaxMinimum', 0.05));
end

function c = local_text_color(prefs)
% Text colour of the squeeze screen: prefs.effortCue.textColor (matched grey) when defined, else prefs.txtColor.
if isfield(prefs, 'effortCue') && isfield(prefs.effortCue, 'textColor') && ~isempty(prefs.effortCue.textColor)
    c = prefs.effortCue.textColor;
else
    c = prefs.txtColor;
end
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
