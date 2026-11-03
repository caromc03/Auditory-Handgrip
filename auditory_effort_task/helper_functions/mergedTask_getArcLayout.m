function layout = mergedTask_getArcLayout(window, prefs, modeName)
% mergedTask_getArcLayout
% Computes a large front-arc layout that fills and centers within the screen.

modeName = upper(modeName);
centerX = window.centerX;

switch modeName
    case 'FEEDBACK'
        requestedRadius = prefs.fdbk.radius;
    case 'PREDICT'
        requestedRadius = prefs.prediction.radius;
    otherwise
        requestedRadius = prefs.localization.radius;
end

sideMargin = prefs.responseArc.sideMargin;
topMargin = prefs.responseArc.topMargin;
bottomMargin = prefs.responseArc.bottomMargin;

maxRadiusWidth = floor((window.screenX - 2 * sideMargin) / 2);
maxRadiusHeight = floor((window.screenY - topMargin - bottomMargin) / (1 + prefs.responseArc.headScale));
requestedRadius = round(requestedRadius * prefs.responseArc.scale);
radius = min([requestedRadius, maxRadiusWidth, maxRadiusHeight]);
radius = max(radius, prefs.responseArc.minRadius);
radius = min(radius, min(maxRadiusWidth, maxRadiusHeight));

headSize = round(radius * prefs.responseArc.headScale);
headSize = max(prefs.responseArc.minHeadSize, min(prefs.responseArc.maxHeadSize, headSize));

availableTop = topMargin;
availableBottom = window.screenY - bottomMargin;
arcMidY = (availableTop + availableBottom) / 2;
centerYTarget = round(arcMidY + radius / 2);
centerYMax = window.screenY - bottomMargin - ceil(headSize / 2) - 10;
centerY = min(centerYTarget, centerYMax);
centerY = max(centerY, availableTop + radius);

layout = struct();
layout.centerX = centerX;
layout.centerY = centerY;
layout.radius = radius;
layout.topArcY = centerY - radius;
layout.bottomArcY = centerY + round(headSize / 2);
layout.instructionY = prefs.responseArc.instructionY;
layout.labelTextSize = prefs.responseArc.labelTextSize;
layout.labelPadTop = prefs.responseArc.labelPadTop;
layout.labelPadSide = prefs.responseArc.labelPadSide;
layout.headSize = headSize;
layout.leftLabelX = max(20, centerX - radius - 200); %was 80 
layout.rightLabelX = min(window.screenX - 170, centerX + radius + 20); % was 110 
layout.sideLabelY = min(window.screenY - bottomMargin - 20, centerY - 5);
layout.frontLabelY = max(20, centerY - radius - prefs.responseArc.labelPadTop);
end
