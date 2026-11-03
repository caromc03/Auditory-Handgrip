function [correctFlag, errorDeg] = mergedTask_showFeedback(window, prefs, spec, actualAngleDeg, reportedAngleDeg, headTexture, swatterTex, beeTex)
% mergedTask_showFeedback

if nargin < 7, swatterTex = []; end
if nargin < 8, beeTex = []; end

errorDeg = local_circdiff_deg(actualAngleDeg, reportedAngleDeg);
correctFlag = abs(deg2rad(errorDeg)) < prefs.fdbk.cThresh;

if ~spec.doFeedback
    return;
end

layout = mergedTask_getArcLayout(window, prefs, 'FEEDBACK');
centerX = layout.centerX;
centerY = layout.centerY;
radius = layout.radius;
instructionY = layout.instructionY;
headSize = layout.headSize;

if correctFlag
    actualColor = prefs.fdbk.correctArc;
    instructionText = 'Good job!';
else
    actualColor = prefs.fdbk.incorrectArc;
    instructionText = 'Not quite right.';
end

Screen('FillRect', window.onScreen, prefs.bgColor);
Screen('TextStyle', window.onScreen, 0);
Screen('TextSize', window.onScreen, prefs.fdbk.textSize);
Screen('TextFont', window.onScreen, prefs.fdbk.textFont);
DrawFormattedText(window.onScreen, instructionText, 'center', instructionY, prefs.txtColor);

Screen('FrameArc', window.onScreen, prefs.fdbk.arc_color, ...
    [centerX-radius, centerY-radius, centerX+radius, centerY+radius], ...
    270, 180, prefs.fdbk.arcThickness);

arcAngle = local_frontdeg_to_arcdeg(actualAngleDeg);
errorMargin = prefs.fdbk.errorMargin;

% Clip the acceptable range to the visible front arc only.
boundedLow = max(90, actualAngleDeg - errorMargin);
boundedHigh = min(270, actualAngleDeg + errorMargin);
leftRange = local_frontdeg_to_arcdeg(boundedLow);
spanCorr = max(0, boundedHigh - boundedLow);

Screen('FrameArc', window.onScreen, actualColor, ...
    [centerX-radius, centerY-radius, centerX+radius, centerY+radius], ...
    leftRange, spanCorr, prefs.fdbk.corrThickness);

Screen('FrameArc', window.onScreen, actualColor, ...
    [centerX-radius, centerY-radius, centerX+radius, centerY+radius], ...
    arcAngle - 0.5, 1, prefs.fdbk.corrThickness * 3);

if ~isempty(headTexture)
    headDraw = headSize;
    if isfield(prefs, 'animated') && prefs.animated && isfield(prefs, 'anim') && isfield(prefs.anim, 'basketScale')
        headDraw = round(headSize * prefs.anim.basketScale);
    end
    Screen('DrawTexture', window.onScreen, headTexture, [], ...
        CenterRectOnPoint([0 0 headDraw headDraw], centerX, centerY));
end

% --- ONLY CLAMP REPORTED DOT TO VISIBLE FRONT ARC ---
reportedAngleDeg = min(max(reportedAngleDeg, 90), 270);

reportedArcDeg = local_frontdeg_to_cart(reportedAngleDeg);
mouseX = centerX + radius * cosd(reportedArcDeg);
mouseY = centerY - radius * sind(reportedArcDeg);
if isfield(prefs, 'animated') && prefs.animated && ~isempty(swatterTex)
    swRot = (90 - reportedArcDeg) + prefs.anim.swatterRotOffset;  % point the swatter outward along the arc
    swR = radius;
    if isfield(prefs.anim, 'swatterOffset') && ~isempty(prefs.anim.swatterOffset)
        swR = radius + prefs.anim.swatterOffset;   % match the lifted response swatter
    end
    swatterX = centerX + swR * cosd(reportedArcDeg);
    swatterY = centerY - swR * sind(reportedArcDeg);
    mergedTask_drawMarker(window.onScreen, swatterX, swatterY, prefs.anim.swatterSize, [], swatterTex, swRot);
else
    markerColor = window.white;
    if isfield(prefs, 'responseMarkerColor') && ~isempty(prefs.responseMarkerColor)
        markerColor = prefs.responseMarkerColor;   % isoluminant dot (classic-theme feedback marker)
    end
    mergedTask_drawMarker(window.onScreen, mouseX, mouseY, prefs.fdbk.dotSize, markerColor);
end

Screen('TextSize', window.onScreen, layout.labelTextSize);
DrawFormattedText(window.onScreen, '0° front', 'center', layout.frontLabelY, prefs.txtColor);
DrawFormattedText(window.onScreen, '-90° left', layout.leftLabelX, layout.sideLabelY, prefs.txtColor);
DrawFormattedText(window.onScreen, '+90° right', layout.rightLabelX, layout.sideLabelY, prefs.txtColor);

% Animated theme: hover a bee just outside the arc at the true sound angle (drawn on
% top of the angle markers). The color-keyed PNG has a transparent background, so the
% bee never covers the arc; it appears together with the feedback (single flip).
if isfield(prefs, 'animated') && prefs.animated && ~isempty(beeTex)
    beeArcDeg = local_frontdeg_to_cart(actualAngleDeg);
    beeR = radius + prefs.anim.beeOffset;
    beeX = centerX + beeR * cosd(beeArcDeg);
    beeY = centerY - beeR * sind(beeArcDeg);
    beeRect = Screen('Rect', beeTex);
    bw = beeRect(3) - beeRect(1);
    bh = beeRect(4) - beeRect(2);
    if bw >= bh
        bdW = prefs.anim.beeSize; bdH = prefs.anim.beeSize * bh / max(1, bw);
    else
        bdH = prefs.anim.beeSize; bdW = prefs.anim.beeSize * bw / max(1, bh);
    end
    Screen('DrawTexture', window.onScreen, beeTex, [], CenterRectOnPoint([0 0 bdW bdH], beeX, beeY));
end

Screen('Flip', window.onScreen);

abortKey = KbName(prefs.task.abortKeyName);
mergedTask_waitOrAbort(prefs.fdbk.duration, abortKey);
end

function d = local_circdiff_deg(a, b)
d = mod((a - b) + 180, 360) - 180;
end

function arcDeg = local_frontdeg_to_arcdeg(frontDeg)
arcDeg = mod(frontDeg - 180, 360);
end

function cartDeg = local_frontdeg_to_cart(frontDeg)
cartDeg = 270 - frontDeg;
end
