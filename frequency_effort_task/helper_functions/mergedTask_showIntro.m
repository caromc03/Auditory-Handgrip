function mergedTask_showIntro(window, prefs, abortKey, textures)
% mergedTask_showIntro
% Multi-page instructions for the pianist-duet pitch task. Each page is a list of text segments,
% each drawn at an explicit vertical position (fraction of screen height, or 'center' for a
% vertically-centered text block). Long text wraps to the window width. No pictures.
%
% Shown in the TRAINING run only. On purpose it says nothing about the two passage styles
% (Changepoint / Oddball): those are introduced by simulation_auditoryTask right after the
% practice blocks. Wording lives here; edit the strings below.

if nargin < 4 || ~isstruct(textures)
    textures = struct(); %#ok<NASGU>
end

adv = prefs.task.advanceKeyName;
nPredPractice = 0;
if isfield(prefs, 'training') && isfield(prefs.training, 'nPredictTrialsLastBlock') && ~isempty(prefs.training.nPredictTrialsLastBlock)
    nPredPractice = round(prefs.training.nPredictTrialsLastBlock);
end
if nPredPractice > 0
    predLine = sprintf('In the last %d practice rounds you will also try the second part: predicting the next note.', nPredPractice);
else
    predLine = 'The prediction part comes later, in the main sessions.';
end

% Page 3 wording depends on the limit on keys played while reproducing (prefs.keyboard.maxKeysReproduce;
% 0 or missing = no limit). The limited wording is the online version's (2026-12-11b). Nothing is said
% about tries when predicting.
maxKeysRep = 0;
if isfield(prefs, 'keyboard') && isfield(prefs.keyboard, 'maxKeysReproduce') && ~isempty(prefs.keyboard.maxKeysReproduce) ...
        && isfinite(prefs.keyboard.maxKeysReproduce)
    maxKeysRep = max(0, round(prefs.keyboard.maxKeysReproduce));
end
if maxKeysRep > 0
    keysLine = sprintf(['Click a key to hear it. To find your partner''s note you have %d tries. Every key you play counts as one try, ' ...
        'even if you play the same key again. The last key you played is your answer. ' ...
        'Press CONFIRM when you are happy with it; you do not have to use all %d tries.'], maxKeysRep, maxKeysRep);
else
    keysLine = 'Click as many keys as you need to find the one that matches your partner''s note, then press CONFIRM.';
end

pages = {
    % Page 1: the story and the two jobs.
    { local_seg_text(sprintf(['You are a pianist rehearsing a duet for an upcoming concert. Your partner plays one note at a time.\n\n' ...
             'On each round you will first press the handgrip to play your part, then hear your partner''s note.\n\n' ...
             'Your job: 1) find that note on your keyboard, and 2) predict which note your partner will play next.\n\n' ...
             'Press %s to continue.'], adv), 'center') }, ...
    % Page 2: the effort requirement.
    { local_seg_text(sprintf(['Some passages are gentle, others take more effort.\n\n' ...
             'Each round cues a LOW or HIGH squeeze. Squeeze above the cued threshold and hold for about 600 ms until you see "Good job!" on the screen.\n\n' ...
             'While you hold the grip, your partner plays their note.\n\n' ...
             'IMPORTANT: let go when you see "Good job", NOT when you hear the note.\n\n' ...
             'Press %s to continue.'], adv), 'center') }, ...
    % Page 3: the keyboard.
    { local_seg_text(sprintf(['Your keyboard runs from LOW pitch on the left to HIGH pitch on the right..\n\n' ...
             '%s\n\n' ...
             'You will use the same keyboard to predict the next note.\n\n' ...
             'Press %s to continue.'], keysLine, adv), 'center') }, ...
    % Page 4: points and bonus (scoring in mergedTask_computeScore: random guessing = 50, perfect = 100).
    { local_seg_text(sprintf(['You earn points on every round.\n\n' ...
             'The closer your key is to the note your partner played, the more points: the exact key earns full points, a key or two off earns most points, far away almost nothing. Predicting the next note earns points the same way.\n\n' ...
             'You will receive a bonus based on your points AFTER the training.\n\n' ...
             'Press %s to continue.'], adv), 'center') }, ...
    % Page 5: practice only (the two passage styles come later, in simulation_auditoryTask).
    { local_seg_text(sprintf(['You will now do two practice blocks with feedback: after each note you will see which key it really was.\n\n' ...
             '%s\n\n' ...
             'First, listen to the keys from low to high.\n\n' ...
             'Press %s to begin.'], predLine, adv), 'center') } };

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
