function sim_baseScene(window, prefs, layout, sim, picnicTex)
% sim_baseScene  Paint the persistent backdrop shared by both animations:
% black background, the front arc (NO angle labels, per the demo spec), and the
% picnic basket at the arc centre (= "you", same as the task). Does NOT flip --
% the caller adds bees/hive/curve/narration on top, then flips.
win = window.onScreen;

Screen('FillRect', win, prefs.bgColor);

r = layout.radius;
arcRect = [layout.centerX - r, layout.centerY - r, layout.centerX + r, layout.centerY + r];
% Top semicircle (front arc), identical to the task's FrameArc call.
Screen('FrameArc', win, sim.arcColor, arcRect, 270, 180, sim.arcThickness);

% Picnic basket at the centre.
basketSize = round(sim.basketScale * layout.headSize);
sim_drawSprite(win, picnicTex, layout.centerX, layout.centerY, basketSize, 0, 1);
end
