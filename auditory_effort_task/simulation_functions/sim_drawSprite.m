function sim_drawSprite(win, tex, x, y, sizePx, rotDeg, alpha)
% sim_drawSprite  Draw a texture centred at (x,y), aspect-preserved, with an
% optional rotation and global alpha (0..1) so sprites can fade in/out.
% (mergedTask_drawMarker has no alpha argument, hence this local version.)
if nargin < 6 || isempty(rotDeg), rotDeg = 0; end
if nargin < 7 || isempty(alpha),  alpha  = 1; end
alpha = max(0, min(1, alpha));

tr = Screen('Rect', tex);
tw = tr(3) - tr(1);
th = tr(4) - tr(2);
if tw <= 0 || th <= 0
    w = sizePx; h = sizePx;
elseif tw >= th
    w = sizePx; h = sizePx * th / tw;
else
    h = sizePx; w = sizePx * tw / th;
end
dst = CenterRectOnPoint([0 0 w h], x, y);

% globalAlpha is in the window's colour range. The task opens with
% PsychDefaultSetup(1) -> 0..255 range, so scale alpha to 0..255.
Screen('DrawTexture', win, tex, [], dst, rotDeg, [], round(alpha * 255));
end
