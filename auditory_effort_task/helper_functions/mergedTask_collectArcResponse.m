function resp = mergedTask_collectArcResponse(window, prefs, modeName, spec, trialLabel, abortKey, headTexture, swatterTex)
% mergedTask_collectArcResponse
% modeName = 'LOCALIZE' or 'PREDICT'
%
% Mac/internal-display fix:
% On macOS built-in Retina/scaled displays, repeated SetMouse() warping can
% trap the cursor in part of the arc. Keep the original Windows behavior,
% but disable mouse warping on macOS and instead draw a clamped marker on
% the arc from the current mouse position.

modeName = upper(modeName);
if nargin < 8, swatterTex = []; end
resp = struct('angleDeg', NaN, 'clickTime', NaN, 'rt', NaN, 'mouseX', NaN, 'mouseY', NaN, 'startAngleDeg', NaN);

layout = mergedTask_getArcLayout(window, prefs, modeName);
centerX = layout.centerX;
centerY = layout.centerY;
radius = layout.radius;

animatedTheme = isfield(prefs, 'animated') && prefs.animated;
if strcmpi(modeName, 'PREDICT')
    arcColor = prefs.prediction.arc_color;
    arcThickness = prefs.prediction.arcThickness;
    textSize = prefs.prediction.textSize;
    textFont = prefs.prediction.textFont;
    if animatedTheme
        instructionText = 'Predict where the next bee sound will come from';
    else
        instructionText = 'Using your cursor, predict where the NEXT sound will come from';
    end
else
    arcColor = prefs.localization.arc_color;
    arcThickness = prefs.fdbk.arcThickness;
    textSize = prefs.localization.textSize;
    textFont = prefs.localization.textFont;
    if animatedTheme
        instructionText = 'Using your swatter, show where the bee sound came from';
    else
        instructionText = 'Using your cursor, estimate where the sound came from';
    end
end

[~, ~, buttonsAtStart] = GetMouse(window.onScreen);
buttonWasDownAtStart = any(buttonsAtStart);

% Keep original warp behavior on Windows/lab machine.
% Disable it on macOS because Retina/scaled displays can make SetMouse()
% coordinates behave inconsistently.
useMouseWarp = ~ismac;

% Cursor start. 'random' (default): a fresh uniform random point on the arc for every response
% window (localization and prediction drawn independently), kept startMarginDeg away from the arc
% ends, so reports are not anchored to the front. 'top': the old fixed start at 0 deg front.
% Internal angle convention here: 0 = right end, 90 = front (top), 180 = left end.
startMode   = 'random';
startMargin = 10;
if isfield(prefs, 'responseArc')
    if isfield(prefs.responseArc, 'startMode') && ~isempty(prefs.responseArc.startMode)
        startMode = char(prefs.responseArc.startMode);
    end
    if isfield(prefs.responseArc, 'startMarginDeg') && ~isempty(prefs.responseArc.startMarginDeg)
        startMargin = min(max(double(prefs.responseArc.startMarginDeg), 0), 89);
    end
end
if strcmpi(startMode, 'random')
    startAngle = startMargin + rand() * (180 - 2 * startMargin);
else
    startAngle = 90; % top of the arc in this coordinate system
end
startX = centerX + radius * cosd(startAngle);
startY = centerY - radius * sind(startAngle);
% One warp to the start point on every platform (the per-frame warp inside the loop stays
% Windows-only). resp.startAngleDeg records where the marker actually appeared on the first frame.
SetMouse(startX, startY, window.onScreen);

statusText = sprintf('%s | %s | %s', strrep(spec.effortType, '_', ' '), strrep(spec.subblockType, '_', ' '), trialLabel);
startResp = GetSecs();

instructionY = layout.instructionY;
headSize = layout.headSize;

% For the no-warp path, initialize marker at the start point until the first read.
clampedMouseX = startX;
clampedMouseY = startY;
angle = startAngle;
firstRead = true;

restoreCursor = false;
if ismac
    try
        HideCursor(window.onScreen);
        restoreCursor = prefs.task.debug;
    catch
    end
end

cleanupObj = onCleanup(@() local_restore_cursor(restoreCursor)); 

while true
    local_abort_guard(abortKey);
    [mouseX, mouseY, buttons] = GetMouse(window.onScreen);

    angle = atan2d(centerY - mouseY, mouseX - centerX);
    % Valid arc is the upper semicircle: 0=right, 90=top, 180=left. atan2d returns
    % (-180,180]; fold the lower half-plane to the nearer arc END rather than letting
    % min(max(.,0),180) snap BOTH lower quadrants to 0 (which would jump a lower-left
    % cursor across to the right end). Disabling SetMouse warping on macOS makes this
    % path reachable, so the directional clamp matters there.
    if angle < -90
        angle = 180;            % lower-left  -> left end
    elseif angle < 0
        angle = 0;              % lower-right -> right end
    end
    angle = min(max(angle, 0), 180);
    clampedMouseX = centerX + radius * cosd(angle);
    clampedMouseY = centerY - radius * sind(angle);
    if firstRead
        resp.startAngleDeg = 270 - angle;   % where the marker started, same convention as resp.angleDeg
        firstRead = false;
    end

    if useMouseWarp
        SetMouse(clampedMouseX, clampedMouseY, window.onScreen);
    end

    Screen('FillRect', window.onScreen, prefs.bgColor);
    Screen('FrameArc', window.onScreen, arcColor, [centerX - radius, centerY - radius, centerX + radius, centerY + radius], 270, 180, arcThickness);
    if ~isempty(headTexture)
        headDraw = headSize;
        if isfield(prefs, 'animated') && prefs.animated && isfield(prefs, 'anim') && isfield(prefs.anim, 'basketScale')
            headDraw = round(headSize * prefs.anim.basketScale);
        end
        Screen('DrawTexture', window.onScreen, headTexture, [], CenterRectOnPoint([0 0 headDraw headDraw], centerX, centerY));
    end

    Screen('TextStyle', window.onScreen, 0);
    Screen('TextColor', window.onScreen, prefs.txtColor);
    Screen('TextSize', window.onScreen, textSize);
    Screen('TextFont', window.onScreen, textFont);
    DrawFormattedText(window.onScreen, instructionText, 'center', instructionY, prefs.txtColor);

    dotSize = local_get_dot_size(prefs, modeName);
    if isfield(prefs, 'animated') && prefs.animated && ~isempty(swatterTex) && ~strcmpi(modeName, 'PREDICT')
        swRot = (90 - angle) + prefs.anim.swatterRotOffset;  % point the swatter outward along the arc
        swR = radius;
        if isfield(prefs.anim, 'swatterOffset') && ~isempty(prefs.anim.swatterOffset)
            swR = radius + prefs.anim.swatterOffset;         % lift the swatter outward (cosmetic; angle unchanged)
        end
        swatterX = centerX + swR * cosd(angle);
        swatterY = centerY - swR * sind(angle);
        mergedTask_drawMarker(window.onScreen, swatterX, swatterY, prefs.anim.swatterSize, [], swatterTex, swRot);
    else
        markerColor = window.white;
        if isfield(prefs, 'responseMarkerColor') && ~isempty(prefs.responseMarkerColor)
            markerColor = prefs.responseMarkerColor;   % isoluminant dot (prediction phase, classic theme)
        end
        mergedTask_drawMarker(window.onScreen, clampedMouseX, clampedMouseY, dotSize, markerColor);
    end

    Screen('TextSize', window.onScreen, layout.labelTextSize);
    deg = char(176);   % degree sign, independent of the file's text encoding
    DrawFormattedText(window.onScreen, ['0' deg ' front'], 'center', layout.frontLabelY, prefs.txtColor);
    DrawFormattedText(window.onScreen, ['-90' deg ' left'], layout.leftLabelX, layout.sideLabelY, prefs.txtColor);
    DrawFormattedText(window.onScreen, ['+90' deg ' right'], layout.rightLabelX, layout.sideLabelY, prefs.txtColor);

    Screen('TextStyle', window.onScreen, 0);
    Screen('TextSize', window.onScreen, prefs.instructions.subtleStatusSize);
    Screen('TextFont', window.onScreen, prefs.instructions.textFont);
    DrawFormattedText(window.onScreen, statusText, prefs.instructions.subtleStatusX, ...
        window.screenY - prefs.instructions.subtleStatusBottomMargin, prefs.instructions.subtleStatusColor);

    Screen('Flip', window.onScreen);

    if buttonWasDownAtStart
        if ~any(buttons)
            buttonWasDownAtStart = false;
        end
    elseif any(buttons)
        resp.angleDeg = 270 - angle; % keep original front-plane convention
        resp.clickTime = GetSecs();
        resp.rt = resp.clickTime - startResp;
        resp.mouseX = clampedMouseX;
        resp.mouseY = clampedMouseY;
        break;
    end
end
end


function dotSize = local_get_dot_size(prefs, modeName)
% Prediction dotSize existed in the original auditory prefs, but some merged
% prefs versions omit it. Fall back to localization dotSize so prediction
% never crashes on a missing field.
if strcmpi(modeName, 'PREDICT') && isfield(prefs, 'prediction') && isfield(prefs.prediction, 'dotSize') && ~isempty(prefs.prediction.dotSize)
    dotSize = prefs.prediction.dotSize;
elseif isfield(prefs, 'localization') && isfield(prefs.localization, 'dotSize') && ~isempty(prefs.localization.dotSize)
    dotSize = prefs.localization.dotSize;
else
    dotSize = 20;
end
end

function local_abort_guard(abortKey)
[kd, ~, kc] = KbCheck(-1);
if kd && kc(abortKey)
    error('User:Abort', 'Aborted by user.');
end
end

function local_restore_cursor(doRestore)
if doRestore
    try
        ShowCursor('Arrow');
    catch
    end
end
end
