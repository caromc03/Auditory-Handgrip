function sim_stepArrow(win, layout, prefs, fromSemi, toSemi, color, thickness, headLen, labelStr, labelSize, growFrac)
% sim_stepArrow  Horizontal arrow at layout.arrowY from fromSemi toward toSemi (semitones), with an
% arrowhead and an optional label above its middle. growFrac (0..1) grows it for animation; the
% head and label appear once it is (nearly) full.
if nargin < 11 || isempty(growFrac), growFrac = 1; end
y = layout.arrowY;
x0 = sim_semiX(layout, prefs, fromSemi);
x1 = sim_semiX(layout, prefs, toSemi);
if abs(x1 - x0) < 2
    return;
end
xe = x0 + (x1 - x0) * min(max(growFrac, 0), 1);
Screen('DrawLine', win, color, x0, y, xe, y, thickness);

if growFrac >= 0.999
    dirSign = sign(x1 - x0);
    hLen = min(headLen, abs(x1 - x0) / 2);
    hWid = hLen * 0.6;
    p1 = [x1, y];
    p2 = [x1 - dirSign * hLen, y - hWid];
    p3 = [x1 - dirSign * hLen, y + hWid];
    Screen('FillPoly', win, color, [p1; p2; p3]);
    if ~isempty(labelStr)
        oldSize = Screen('TextSize', win, labelSize);
        b = Screen('TextBounds', win, labelStr);
        lx = (x0 + x1) / 2 - (b(3) - b(1)) / 2;
        ly = y - hWid - (b(4) - b(2)) - 8;
        DrawFormattedText(win, labelStr, lx, ly, color);
        Screen('TextSize', win, oldSize);
    end
end
end
