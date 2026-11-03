function mergedTask_drawMarker(win, x, y, dotSize, color, texture, rotationDeg)
% mergedTask_drawMarker
% Cross-platform marker drawing. Draws a filled oval by default, or a
% (optionally rotated) texture when one is supplied (animated-theme swatter).
if nargin < 4 || isempty(dotSize), dotSize = 20; end
if nargin < 5 || isempty(color), color = [255 255 255]; end
if nargin < 6, texture = []; end
if nargin < 7 || isempty(rotationDeg), rotationDeg = 0; end
if ~isempty(texture)
    % Preserve the sprite's aspect ratio; scale so the larger side equals dotSize.
    tr = Screen('Rect', texture);
    tw = tr(3) - tr(1);
    th = tr(4) - tr(2);
    if tw <= 0 || th <= 0
        w = dotSize; h = dotSize;
    elseif tw >= th
        w = dotSize; h = dotSize * th / tw;
    else
        h = dotSize; w = dotSize * tw / th;
    end
    dst = CenterRectOnPoint([0 0 w h], x, y);
    Screen('DrawTexture', win, texture, [], dst, rotationDeg);
else
    r = dotSize / 2;
    Screen('FillOval', win, color, [x-r, y-r, x+r, y+r]);
end
end
