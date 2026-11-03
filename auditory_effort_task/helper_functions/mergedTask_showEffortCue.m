function flipTime = mergedTask_showEffortCue(window, prefs, textures, effortType, context, abortKey)
% mergedTask_showEffortCue
% Dedicated pre-effort cue screen. Draws one full-screen cue image if it
% exists, overlays LOW/HIGH/NO text, flips once, and returns the flip time.
% The caller controls the cue duration and sends the cue trigger.

if nargin < 6
    abortKey = [];
end
if ~isempty(abortKey)
    local_abort_guard(abortKey);
end

[cueText, tex, bgColor, labelColor] = local_effort_cue_text_and_texture(effortType, prefs, textures);

Screen('FillRect', window.onScreen, bgColor);

if ~isempty(tex)
    imgRect = Screen('Rect', tex);
    imgW = imgRect(3) - imgRect(1);
    imgH = imgRect(4) - imgRect(2);
    imgVertOffset = local_pref(prefs.effortCue, 'imageVertOffset', 0.10); % fraction of screen height to shift down from center
    imgCenterY = window.centerY + imgVertOffset * window.screenY;
    scale = min(window.screenX / imgW, window.screenY / imgH) * local_pref(prefs.effortCue, 'imageScale', 0.75);
    destW = imgW * scale;
    destH = imgH * scale;
    destRect = CenterRectOnPoint([0 0 destW destH], window.centerX, imgCenterY);
    Screen('DrawTexture', window.onScreen, tex, [], destRect);
end

% Draw text on top of image
Screen('TextStyle', window.onScreen, 1);
Screen('TextSize', window.onScreen, local_pref(prefs.effortCue, 'imageTextSize', prefs.effortCue.titleTextSize));
Screen('TextFont', window.onScreen, prefs.instructions.textFont);
textY = local_pref(prefs.effortCue, 'textTopMargin', 100);
DrawFormattedText(window.onScreen, cueText, 'center', textY, labelColor);

if nargin >= 5 && isstruct(context)
    statusText = sprintf('Trial %d', context.soundTrialIndex);
    Screen('TextStyle', window.onScreen, 0);
    Screen('TextSize', window.onScreen, prefs.effortCue.statusTextSize);
    DrawFormattedText(window.onScreen, statusText, prefs.instructions.subtleStatusX, ...
        window.screenY - prefs.instructions.subtleStatusBottomMargin, labelColor);
end

flipTime = Screen('Flip', window.onScreen);
end

function [cueText, tex, bgColor, labelColor] = local_effort_cue_text_and_texture(effortType, prefs, textures)
% Colors come entirely from prefs - no pixel sampling.
tex = [];
switch upper(effortType)
    case 'LOW_EFFORT'
        cueText    = 'LOW SQUEEZE';
        bgColor    = prefs.effortCue.lowBgColor;
        labelColor = prefs.effortCue.lowLabelColor;
        if isfield(textures, 'effortCueLow') && ~isempty(textures.effortCueLow)
            tex = textures.effortCueLow;
        elseif isfield(textures, 'squeezeLow') && ~isempty(textures.squeezeLow)
            tex = textures.squeezeLow;
        end
    case 'HIGH_EFFORT'
        cueText    = 'HIGH SQUEEZE';
        bgColor    = prefs.effortCue.highBgColor;
        labelColor = prefs.effortCue.highLabelColor;
        if isfield(textures, 'effortCueHigh') && ~isempty(textures.effortCueHigh)
            tex = textures.effortCueHigh;
        elseif isfield(textures, 'squeezeHigh') && ~isempty(textures.squeezeHigh)
            tex = textures.squeezeHigh;
        end
    otherwise
        cueText    = 'SQUEEZE';
        bgColor    = prefs.bgColor;
        labelColor = prefs.txtColor;
end
end

function v = local_pref(s, fieldName, defaultValue)
if isstruct(s) && isfield(s, fieldName) && ~isempty(s.(fieldName))
    v = s.(fieldName);
else
    v = defaultValue;
end
end

function local_abort_guard(abortKey)
[kd, ~, kc] = KbCheck(-1);
if kd && kc(abortKey)
    error('User:Abort', 'Aborted by user.');
end
end
