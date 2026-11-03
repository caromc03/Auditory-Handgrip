function mergedTask_showIntro(window, prefs, abortKey, textures)
% mergedTask_showIntro
% Multi-page instructions. Each page is a list of segments (text or image),
% each drawn at an explicit vertical position (fraction of screen height, or
% 'center' for a vertically-centered text block). Long text wraps to the
% window width. Themed (animated) pages place small illustrations (bee,
% picnic basket) directly after the line they belong to.
%
% Shown in the TRAINING run only. On purpose it says nothing about the two bee
% environments (Changepoint / Oddball) or the beehive: those are introduced by
% simulation_auditoryTask right after the practice blocks.

if nargin < 4 || ~isstruct(textures)
    textures = struct();
end

adv = prefs.task.advanceKeyName;
imgSize = 150;
deg = char(176);   % degree sign, independent of the file's text encoding

if isfield(prefs, 'animated') && prefs.animated
    beeTex    = local_intro_tex(textures, 'bee');
    basketTex = local_intro_tex(textures, 'head');   % picnic basket (head slot)
    pages = {
        % Page 1: opening line near the top, then a bee, then the rest.
        { local_seg_text('You are enjoying a picnic outdoors, but bees keep buzzing in!', 0.15), ...
          local_seg_image(beeTex, imgSize, 0.34), ...
          local_seg_text(sprintf(['On each round you will first use the handgrip to ready your swatter, then hear a bee buzz from somewhere in front of you.\n\n' ...
                 'Your job: 1) show where the bee came from, and 2) predict where the next bee will appear.\n\n' ...
                 'Press %s to continue.'], adv), 0.50) }, ...
        % Page 2: effort requirement (centered).
        { local_seg_text(sprintf(['Before each bee you must ready your swatter with the handgrip.\n\n' ...
                 'Each round cues a LOW or HIGH effort level. Squeeze above the cued threshold and hold for about 600 ms until you see "Good job!" on the screen.\n\n' ...
                 'While you hold the grip a bee will buzz. You then show where it came from and predict where the next bee will appear.\n\n' ...
                 'IMPORTANT: Let go when see "Good job" cue NOT when you hear the sound. \n\n'... 
                 'Press %s to continue.'], adv), 'center') }, ...
        % Page 3: azimuth plane (centered).
        { local_seg_text(sprintf(['The bees always approach from the FRONT azimuth plane.\n\n' ...
                 ['0' deg ' is a bee directly in front of you\n\n-90' deg ' is a bee on your Left Side\n\n+90' deg ' is a bee on your Right Side\n\n'] ...
                 'Move your swatter along the arc to point at the bee.\n\n' ...
                 'Press %s to continue.'], adv), 'center') }, ...
        % Page 4: points and bonus (scoring in mergedTask_computeScore: random guessing = 50, perfect = 100).
        { local_seg_text(sprintf(['You earn points on every round.\n\n' ...
                 'The closer your swatter is to where the bee really was, the more points you get: a direct hit earns the full point, a near miss about half, and far away almost nothing. Predicting the next bee earns points the same way.\n\n' ...
                 'You will receive a bonus based on your points AFTER the training.\n\n' ...
                 'Press %s to continue.'], adv), 'center') }, ...
        % Page 5: practice only (the two environments come later, in simulation_auditoryTask),
        { local_seg_text('You will now do two practice rounds with feedback: after each bee you will see where it really came from.', 0.24), ...
          local_seg_text('Protect your basket!', 0.40), ...
          local_seg_image(basketTex, imgSize, 0.56), ...
          local_seg_text(sprintf('Press %s to begin.', adv), 0.80) } };
else
    pages = {
        { local_seg_text(sprintf(['In this task you will first use a handgrip to satisfy an effort requirement.\n\n' ...
                 'You will then hear a sound from a location in front of you, and report\n\n' ...
                 '1) where the sound came from, and 2) predict the location of the next sound\n\n' ...
                 'Press %s to continue.'], adv), 'center') }, ...
        { local_seg_text(sprintf(['On every trial you must first reach an effort target with the handgrip.\n\n' ...
                 'Each trial cues a LOW or HIGH effort level. Squeeze above the cued threshold and hold for about 500 ms to earn a success cue.\n\n' ...
                 'While you hold the grip the sound will play. You then report where it came from and predict the next one.\n\n' ...
                 'Press %s to continue.'], adv), 'center') }, ...
        { local_seg_text(sprintf(['The sound will always come from the FRONT azimuth plane.\n\n' ...
                 ['0' deg ' corresponds to a sound directly in front of you\n\n-90' deg ' to a sound on your Left Side\n\n+90' deg ' to a sound on your Right Side\n\n'] ...
                 'Press %s to continue.'], adv), 'center') }, ...
        { local_seg_text(sprintf(['You earn points on every trial.\n\n' ...
                 'The closer your report is to where the sound really came from, the more points you get: a direct hit earns the full point, a near miss about half, and far away almost nothing. Predicting the next sound earns points the same way.\n\n' ...
                 'You will receive a bonus based on your points, do your best on every trial!\n\n' ...
                 'Press %s to continue.'], adv), 'center') }, ...
        { local_seg_text(sprintf(['You will now do two practice blocks with feedback.\n\n' ...
                 'Press %s to begin.'], adv), 'center') } };
end

% Wrap width (characters) so long lines stay within ~82% of the window width.
wrapat = max(28, floor(0.82 * window.screenX / (0.55 * prefs.instructions.textSize)));

for p = 1:numel(pages)
    local_render_intro_page(window, prefs, abortKey, pages{p}, wrapat);
end
end

function seg = local_seg_text(str, yspec)
% yspec: a fraction of screen height (0..1, top-anchored) or 'center'.
seg = struct('type', 'text', 'text', str, 'tex', [], 'size', 0, 'yspec', yspec);
end

function seg = local_seg_image(tex, sz, yfrac)
% yfrac: fraction of screen height for the image CENTER.
seg = struct('type', 'image', 'text', '', 'tex', tex, 'size', sz, 'yspec', yfrac);
end

function local_render_intro_page(window, prefs, abortKey, segs, wrapat)
% Draw a page of segments at explicit positions (no off-screen measurement).
Screen('FillRect', window.onScreen, prefs.bgColor);
Screen('TextStyle', window.onScreen, 0);
Screen('TextSize', window.onScreen, prefs.instructions.textSize);
Screen('TextFont', window.onScreen, prefs.instructions.textFont);

for i = 1:numel(segs)
    seg = segs{i};
    if strcmp(seg.type, 'image')
        if isempty(seg.tex)
            continue;   % gracefully skip a missing illustration
        end
        yc = round(seg.yspec * window.screenY);
        ir = Screen('Rect', seg.tex);
        iw = ir(3) - ir(1);
        ih = ir(4) - ir(2);
        if iw >= ih
            dW = seg.size; dH = seg.size * ih / max(1, iw);
        else
            dH = seg.size; dW = seg.size * iw / max(1, ih);
        end
        Screen('DrawTexture', window.onScreen, seg.tex, [], ...
            CenterRectOnPoint([0 0 dW dH], window.centerX, yc));
    else
        if ischar(seg.yspec) || isstring(seg.yspec)
            sy = seg.yspec;                       % 'center'
        else
            sy = round(seg.yspec * window.screenY);
        end
        DrawFormattedText(window.onScreen, seg.text, 'center', sy, prefs.txtColor, wrapat);
    end
end

Screen('Flip', window.onScreen);
mergedTask_waitForSpace(prefs, abortKey, prefs.instructions.pageMinReadSec);
end

function t = local_intro_tex(textures, name)
% Safely fetch a preloaded texture field, returning [] if missing/empty.
if isstruct(textures) && isfield(textures, name) && ~isempty(textures.(name))
    t = textures.(name);
else
    t = [];
end
end
