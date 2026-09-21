function mergedTask_drawFixation(window, fixationX, fixationY, fixationSize, color)
% mergedTask_drawFixation
% Draws a fixation cross centered at (fixationX, fixationY).
% fixationSize controls the arm length; arm thickness is fixationSize/4.
if nargin < 5 || isempty(color), color = [255 255 255]; end
armLen   = fixationSize;
armThick = max(2, round(fixationSize / 4));
% Horizontal bar
hRect = [fixationX - armLen, fixationY - armThick, ...
         fixationX + armLen, fixationY + armThick];
% Vertical bar
vRect = [fixationX - armThick, fixationY - armLen, ...
         fixationX + armThick, fixationY + armLen];
Screen('FillRect', window.onScreen, color, hRect);
Screen('FillRect', window.onScreen, color, vRect);
end
