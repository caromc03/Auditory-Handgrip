function sim_renderScene(window, prefs, layout, sim, p, whenTime)
% sim_renderScene  Compose and flip one explainer frame from a params struct p (whenTime, optional:
% flip for that GetSecs time instead of at once, used to line a lit key up with its scheduled tone):
%   p.narr        narration line at the top
%   p.centerSemi  passage centre (semitones) -> pointer above the keys; [] = none
%   p.litKey      key index currently sounding (drawn filled); [] = none
%   p.litColor    [R G B] for the lit key instead of the usual grey (the stray note of the oddball animation)
%   p.lastDotColor  [R G B] for the LAST dot of p.dots instead of the usual grey (the stray's dot)
%   p.dots        semitones of the lingering note dots; p.dotAlphas (0..1) fades each one
%   p.curveMu     bell curve centre (semitones); p.curveFrac (0..1) sweeps it in from the left
%   p.arrow       struct('from', semi, 'to', semi, 'label', str, 'grow', 0..1); [] = none
% Draw order: keyboard (back) -> curve -> dots -> arrow -> pointer -> narration (front).
win = window.onScreen;
sc = layout.scale;

state = struct('labels', true, 'confirm', struct('show', false, 'enabled', false, 'hover', false));
prefsK = prefs;
if isfield(p, 'litKey') && ~isempty(p.litKey)
    state.fillIdx = p.litKey;
    if isfield(p, 'litColor') && numel(p.litColor) == 3
        prefsK.keyboard.fillColor = p.litColor(:)';
    end
end
mergedTask_drawKeyboard(window, prefsK, layout, state);

if isfield(p, 'curveMu') && ~isempty(p.curveMu)
    frac = 1;
    if isfield(p, 'curveFrac') && ~isempty(p.curveFrac), frac = p.curveFrac; end
    sim_gaussianCurve(win, layout, prefs, p.curveMu, sim.sigma, sim.curveColor, ...
                      max(1, round(sim.curveThickness * sc)), frac);
end

if isfield(p, 'dots') && ~isempty(p.dots)
    n = numel(p.dots);
    alphas = ones(1, n);
    if isfield(p, 'dotAlphas') && numel(p.dotAlphas) == n
        alphas = min(max(p.dotAlphas, 0), 1);
    end
    r = max(3, round(sim.dotSize * sc) / 2);
    for i = 1:n
        x = sim_semiX(layout, prefs, p.dots(i));
        y = layout.dotBandY;
        col = sim.dotColor * alphas(i);          % fade = darken toward the black background (no alpha blending needed)
        if i == n && isfield(p, 'lastDotColor') && numel(p.lastDotColor) == 3
            col = p.lastDotColor(:)' * alphas(i);
        end
        Screen('FillOval', win, col, [x - r, y - r, x + r, y + r]);
    end
end

if isfield(p, 'arrow') && ~isempty(p.arrow)
    grow = 1;
    if isfield(p.arrow, 'grow') && ~isempty(p.arrow.grow), grow = p.arrow.grow; end
    lbl = '';
    if isfield(p.arrow, 'label'), lbl = p.arrow.label; end
    sim_stepArrow(win, layout, prefs, p.arrow.from, p.arrow.to, sim.arrowColor, ...
                  max(1, round(sim.arrowThickness * sc)), round(sim.arrowHead * sc), lbl, ...
                  max(12, round((sim.narrSize - 6) * sc)), grow);
end

if isfield(p, 'centerSemi') && ~isempty(p.centerSemi)
    x = sim_semiX(layout, prefs, p.centerSemi);
    w = max(10, round(sim.pointerWidth * sc));
    h = max(8, round(sim.pointerHeight * sc));
    tipY = layout.pointerY;
    Screen('FillPoly', win, sim.pointerColor, [x, tipY; x - w / 2, tipY - h; x + w / 2, tipY - h]);
end

if isfield(p, 'narr') && ~isempty(p.narr)
    oldSz = Screen('TextSize', win, max(12, round(sim.narrSize * sc)));
    DrawFormattedText(win, p.narr, 'center', round(window.screenY * 0.055), ...
                      prefs.txtColor, sim.wrapChars, [], [], 1.3);
    Screen('TextSize', win, oldSz);
end

if nargin >= 6 && ~isempty(whenTime)
    Screen('Flip', win, whenTime);
else
    Screen('Flip', win);
end
end
