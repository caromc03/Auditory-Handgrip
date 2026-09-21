function sim_renderScene(window, prefs, layout, sim, tex, p)
% sim_renderScene  Compose and flip one animation frame from a params struct p
% (fields: narr, hiveAngle, bees, fadeBee, fadeAlpha, curveMu, curveFrac, arrow).
% Draw order = arc/basket (back) -> curve -> bees -> arrow -> hive (front) -> narration.
win = window.onScreen;

sim_baseScene(window, prefs, layout, sim, tex.picnic);

if isfield(p, 'curveMu') && ~isempty(p.curveMu)
    sim_gaussianCurve(win, layout, p.curveMu, sim.sigma, sim.curveColor, ...
                      sim.curveBase, sim.curveAmp, sim.curveThickness, p.curveFrac);
end

if isfield(p, 'bees') && ~isempty(p.bees)
    hasAlphas = isfield(p, 'beeAlphas') && numel(p.beeAlphas) == numel(p.bees);
    for i = 1:numel(p.bees)
        [bx, by] = sim_angleXY(layout, p.bees(i), layout.radius + sim.beeOffset);
        a = 1;
        if hasAlphas, a = p.beeAlphas(i); end
        sim_drawSprite(win, tex.bee, bx, by, sim.beeSize, 0, a);
    end
end

if isfield(p, 'fadeBee') && ~isempty(p.fadeBee)
    [bx, by] = sim_angleXY(layout, p.fadeBee, layout.radius + sim.beeOffset);
    sim_drawSprite(win, tex.bee, bx, by, sim.beeSize, 0, p.fadeAlpha);
end

if isfield(p, 'hiveAngle') && ~isempty(p.hiveAngle)
    [hx, hy] = sim_angleXY(layout, p.hiveAngle, layout.radius + sim.hiveOffset);
    sim_drawSprite(win, tex.hive, hx, hy, sim.hiveSize, 0, 1);
end

% Step arrow LAST -- on top of the hive. Routed by direction so it stays clear
% of the bee (which sits at the hive): counterclockwise (decreasing angle) ->
% ABOVE the hive (outer radius); clockwise (increasing angle) -> BELOW it.
if isfield(p, 'arrow') && ~isempty(p.arrow)
    labelR = layout.radius + sim.hiveOffset + round(sim.hiveSize * 0.5) + 18;
    side = 'auto';
    if isfield(p.arrow, 'side') && ~isempty(p.arrow.side), side = p.arrow.side; end
    useOuter = strcmp(side, 'above') || (strcmp(side, 'auto') && (p.arrow.to - p.arrow.from) < 0);
    if useOuter
        aOff    = sim.arrowAboveOffset;   % above / outside the hive (clear space)
        headGap = 0;
    else
        aOff    = sim.arrowOffset;        % below the hive
        headGap = (sim.hiveSize * 0.5 + 14) / (layout.radius + aOff) * (180 / pi);
    end
    sim_stepArrow(win, layout, p.arrow.from, p.arrow.to, aOff, ...
                  sim.arrowColor, 4, p.arrow.label, sim.narrSize - 6, p.arrow.grow, labelR, headGap);
end

if isfield(p, 'narr') && ~isempty(p.narr)
    oldSz = Screen('TextSize', win, sim.narrSize);
    DrawFormattedText(win, p.narr, 'center', round(window.screenY * 0.055), ...
                      prefs.txtColor, sim.wrapChars, [], [], 1.3);
    Screen('TextSize', win, oldSz);
end

Screen('Flip', win);
end
