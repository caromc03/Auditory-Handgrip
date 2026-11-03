function [x, y] = sim_angleXY(layout, dispAngle, radius)
% sim_angleXY  Convert a DISPLAY angle (-90 = left, 0 = front/top, +90 = right)
% to screen coordinates at the given radius from the arc centre.
%
% Matches the task's convention: front = top of the arc, left = screen-left.
%   internal = dispAngle + 180 ;  cartDeg = 270 - internal = 90 - dispAngle
cartDeg = 90 - dispAngle;
x = layout.centerX + radius * cosd(cartDeg);
y = layout.centerY - radius * sind(cartDeg);
end
