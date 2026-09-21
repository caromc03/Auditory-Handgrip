function d = mergedTask_circdiffDeg(a, b)
% mergedTask_circdiffDeg
% Signed circular difference in degrees, in [-180, 180).
d = mod((a - b) + 180, 360) - 180;
end
