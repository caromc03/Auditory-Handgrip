function sim_stepArrow(win, layout, fromAngle, toAngle, arrowOffset, color, thickness, labelStr, labelSize, growFrac, labelRadius, headGap)
% sim_stepArrow  Draw a curved arrow that follows the arc from fromAngle toward
% toAngle (DISPLAY degrees) at radius+arrowOffset, with an arrowhead and a text
% label (direction + step size).
%
% The arrow STOPS SHORT of toAngle by `headGap` degrees so its head sits in the
% open gap before the hive (which is drawn at toAngle, further out) instead of
% disappearing into the hive sprite. headGap is clamped to half the step so a
% small drift step still shows a visible arrow. growFrac (0..1) grows the arrow
% for animation; the head + label appear once it is (nearly) full. labelRadius
% (optional) places the number outside the hive sprite.
if nargin < 10 || isempty(growFrac),  growFrac  = 1; end
if nargin < 12 || isempty(headGap),   headGap   = 0; end

rr = layout.radius + arrowOffset;

% End the drawn path short of the destination so the head clears the hive.
signSpan = sign(toAngle - fromAngle);
if signSpan == 0, signSpan = 1; end
gap      = min(abs(headGap), 0.5 * abs(toAngle - fromAngle));
endAngle = toAngle - signSpan * gap;

nPts   = max(2, round(abs(endAngle - fromAngle)) + 1);
angles = linspace(fromAngle, endAngle, nPts);
X = zeros(1, nPts); Y = zeros(1, nPts);
for k = 1:nPts
    [X(k), Y(k)] = sim_angleXY(layout, angles(k), rr);
end

nShow = max(2, round(growFrac * nPts));
nShow = min(nShow, nPts);
for k = 1:(nShow - 1)
    Screen('DrawLine', win, color, X(k), Y(k), X(k+1), Y(k+1), thickness);
end

if growFrac >= 0.999
    % Arrowhead at the (shortened) end, oriented along the final tangent.
    ex = X(end); ey = Y(end);
    dx = X(end) - X(end-1);
    dy = Y(end) - Y(end-1);
    L  = hypot(dx, dy);
    if L < 1e-6, dx = 1; dy = 0; L = 1; end
    ux = dx / L; uy = dy / L;            % forward unit vector
    px = -uy;    py = ux;                % perpendicular
    hLen = 20; hWid = 12;
    p1 = [ex, ey];
    p2 = [ex - hLen*ux + hWid*px, ey - hLen*uy + hWid*py];
    p3 = [ex - hLen*ux - hWid*px, ey - hLen*uy - hWid*py];
    Screen('FillPoly', win, color, [p1; p2; p3]);

    % Label near the midpoint, outside the hive sprite.
    if ~isempty(labelStr)
        if nargin < 11 || isempty(labelRadius)
            labelRadius = rr + 34;
        end
        midAng = (fromAngle + toAngle) / 2;
        [lx, ly] = sim_angleXY(layout, midAng, labelRadius);
        oldSize = Screen('TextSize', win, labelSize);
        DrawFormattedText(win, labelStr, lx - 10*numel(labelStr)/2, ly, color);
        Screen('TextSize', win, oldSize);
    end
end
end
