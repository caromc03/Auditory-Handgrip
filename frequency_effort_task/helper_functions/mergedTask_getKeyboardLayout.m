function layout = mergedTask_getKeyboardLayout(window, prefs)
% mergedTask_getKeyboardLayout
% Pixel geometry of the response keyboard: one row of prefs.pitch.nKeys keys (lowest on the left),
% the LOW / HIGH labels, the instruction line, the CONFIRM button, and the rows above the keys that
% the explainer uses (pointer, lingering dots, bell curve). Replaces mergedTask_getArcLayout.
% Every screen that shows the keyboard (response, feedback, scale, explainer) calls this, so the
% keys are always in the same place.
%
% SCREEN SCALING. The pixel values in prefs.keyboard are designed for prefs.keyboard.refScreen
% (1920 x 1080, the lab monitor). On any other screen they are multiplied by
% layout.scale = min(screenX / 1920, screenY / 1080), text sizes included, so the keyboard looks the
% same on the Mac (1440 x 900 -> 0.75) and on the lab computer (1.0).
%
% layout.keyRects   4 x nKeys  [left top right bottom] of every key, keyIdx order (1 = lowest)
% layout.keyCenterX 1 x nKeys  horizontal centre of every key
% Other fields are documented inline.

kb = prefs.keyboard;
nKeys = prefs.pitch.nKeys;

ref = [1920 1080];
if isfield(kb, 'refScreen') && numel(kb.refScreen) == 2
    ref = kb.refScreen;
end
sc = min(window.screenX / ref(1), window.screenY / ref(2));
px = @(v) round(v * sc);

sideMargin = px(kb.sideMargin);
gap = max(1, px(kb.keyGapPx));
usableW = window.screenX - 2 * sideMargin;
keyW = floor((usableW - (nKeys - 1) * gap) / nKeys);
keyW = max(keyW, 6);
totalW = nKeys * keyW + (nKeys - 1) * gap;
x0 = round(window.centerX - totalW / 2);

keyH = px(kb.keyHeight);
yCenter = round(window.screenY * kb.yCenterFrac);
yTop = round(yCenter - keyH / 2);
yBottom = yTop + keyH;

keyRects = zeros(4, nKeys);
keyCenterX = zeros(1, nKeys);
for k = 1:nKeys
    left = x0 + (k - 1) * (keyW + gap);
    keyRects(:, k) = [left; yTop; left + keyW; yBottom];
    keyCenterX(k) = left + keyW / 2;
end

layout = struct();
layout.scale = sc;
layout.nKeys = nKeys;
layout.keyRects = keyRects;
layout.keyCenterX = keyCenterX;
layout.keyWidth = keyW;
layout.keyHeight = keyH;
layout.keyGap = gap;
layout.keyTop = yTop;
layout.keyBottom = yBottom;
layout.yCenter = yCenter;
layout.leftEdge = keyRects(1, 1);
layout.rightEdge = keyRects(3, end);
layout.keysRect = [layout.leftEdge, yTop, layout.rightEdge, yBottom];   % bounding box of the whole row
layout.keyboardCenterX = (layout.leftEdge + layout.rightEdge) / 2;

% Line widths and pointer
layout.outlinePx = max(1, px(kb.outlinePx));
layout.hoverPx = max(layout.outlinePx + 1, px(kb.hoverPx));
layout.pointerSize = max(6, px(kb.pointerSize));

% Text rows
layout.instructionY = px(kb.instructionY);             % top of the instruction line
layout.labelY = yBottom + px(kb.labelPad);             % top of the LOW / HIGH labels (below the key ends)
layout.labelTextSize = max(12, px(kb.labelTextSize));
layout.textSize = max(12, px(kb.textSize));
layout.textFont = kb.textFont;

% CONFIRM button, centred on the key row itself, below the labels
cw = px(kb.confirm.width);
ch = px(kb.confirm.height);
cy = yBottom + px(kb.confirm.offsetY);
layout.confirmRect = round([layout.keyboardCenterX - cw / 2, cy, layout.keyboardCenterX + cw / 2, cy + ch]);
layout.confirmTextSize = max(12, px(kb.confirm.textSize));

% Rows above the keys used by the explainer / reminders (nothing is drawn there during a trial)
layout.pointerY = yTop - px(kb.pointerGap);            % tip of the passage-centre pointer
layout.dotBandY = yTop - px(kb.dotBandGap);            % centre line of the lingering note dots
layout.curveBaseY = layout.dotBandY - px(kb.curveGap); % baseline of the bell curve
layout.curveHeight = px(kb.curveHeight);               % peak height of the bell curve (px)
layout.arrowY = layout.curveBaseY - layout.curveHeight - px(kb.arrowGap);   % shift / drift arrows

% Where the pointer starts on a response screen (just below the keys, so no key is highlighted
% before the participant moves): see mergedTask_collectKeyResponse
layout.startY = yBottom + px(kb.startBelowKeysPx);
end
