function mergedTask_drawKeyboard(window, prefs, layout, state)
% mergedTask_drawKeyboard
% Draws one frame of the keyboard screen into the back buffer (no Flip): background, the key row,
% the LOW / HIGH labels, an instruction line, the CONFIRM button and the bottom-left status text.
% The caller adds anything else (pointer dot, explainer dots) and flips.
%
% state fields (all optional):
%   .fillIdx       key indices drawn filled (the selected / sounding key)        colour prefs.keyboard.fillColor
%   .hoverIdx      key under the pointer: thicker outline                         prefs.keyboard.hoverPx
%   .markIdx       key with a thick coloured outline (feedback: the true key)     colour state.markColor, width state.markPx
%   .markColor     [r g b] for .markIdx (default prefs.fdbk.correctArc)
%   .markPx        outline width for .markIdx (default prefs.fdbk.trueOutlinePx)
%   .instruction   text drawn at layout.instructionY (default '')
%   .counter       small line under the instruction, e.g. 'Tries left: 2' (default '' = not drawn)
%   .labels        true (default) = draw LOW / HIGH under the ends of the keyboard
%   .confirm       struct('show', false, 'enabled', false, 'hover', false)
%   .statusText    bottom-left subtle status line (default '')
%   .bgColor       background (default prefs.bgColor)
%
% Colours: only photometer-matched values from auditoryTaskprefs are used (key outline = the old arc
% colour, fill = the old response marker, feedback outlines = the old correct / incorrect arcs, text in
% the usual text grey). Add any new element to colorLumCheck.m before changing a colour here.

if nargin < 4 || isempty(state)
    state = struct();
end
win = window.onScreen;
kb = prefs.keyboard;

fillIdx = local_field(state, 'fillIdx', []);
hoverIdx = local_field(state, 'hoverIdx', NaN);
markIdx = local_field(state, 'markIdx', []);
markColor = local_field(state, 'markColor', prefs.fdbk.correctArc);
markPx = local_field(state, 'markPx', max(2, round(prefs.fdbk.trueOutlinePx * layout.scale)));
instruction = local_field(state, 'instruction', '');
counter = local_field(state, 'counter', '');
drawLabels = local_field(state, 'labels', true);
confirm = local_field(state, 'confirm', struct('show', false, 'enabled', false, 'hover', false));
statusText = local_field(state, 'statusText', '');
bgColor = local_field(state, 'bgColor', prefs.bgColor);

Screen('FillRect', win, bgColor);

% Filled keys first, outlines on top so the frame is never covered
fillIdx = fillIdx(isfinite(fillIdx) & fillIdx >= 1 & fillIdx <= layout.nKeys);
if ~isempty(fillIdx)
    Screen('FillRect', win, kb.fillColor, layout.keyRects(:, fillIdx));
end
Screen('FrameRect', win, kb.outlineColor, layout.keyRects, layout.outlinePx);
if isfinite(hoverIdx) && hoverIdx >= 1 && hoverIdx <= layout.nKeys
    Screen('FrameRect', win, kb.outlineColor, layout.keyRects(:, hoverIdx), layout.hoverPx);
end
markIdx = markIdx(isfinite(markIdx) & markIdx >= 1 & markIdx <= layout.nKeys);
if ~isempty(markIdx)
    Screen('FrameRect', win, markColor, layout.keyRects(:, markIdx), markPx);
end

Screen('TextStyle', win, 0);
Screen('TextFont', win, layout.textFont);

% LOW / HIGH under the two ends
if drawLabels
    Screen('TextSize', win, layout.labelTextSize);
    DrawFormattedText(win, kb.lowLabel, layout.leftEdge, layout.labelY, prefs.txtColor);
    b = Screen('TextBounds', win, kb.highLabel);
    DrawFormattedText(win, kb.highLabel, layout.rightEdge - (b(3) - b(1)), layout.labelY, prefs.txtColor);
end

% Instruction line
if ~isempty(instruction)
    Screen('TextSize', win, layout.textSize);
    DrawFormattedText(win, instruction, 'center', layout.instructionY, prefs.txtColor);
end

% Tries line under the instruction (same place and size as in the online version: 1.6 text heights
% below the top of the instruction, 0.8 x its size, normal text colour)
if ~isempty(counter)
    Screen('TextSize', win, max(11, round(0.8 * layout.textSize)));
    DrawFormattedText(win, counter, 'center', layout.instructionY + round(1.6 * layout.textSize), prefs.txtColor);
end

% CONFIRM button: outline in the key colour, thicker when hovered; the text is dimmed until a key
% has been played (the button does nothing before that).
if isstruct(confirm) && local_field(confirm, 'show', false)
    pen = layout.outlinePx;
    if local_field(confirm, 'hover', false) && local_field(confirm, 'enabled', false)
        pen = layout.hoverPx;
    end
    Screen('FrameRect', win, kb.outlineColor, layout.confirmRect, pen);
    if local_field(confirm, 'enabled', false)
        tc = prefs.txtColor;
    else
        tc = prefs.instructions.subtleStatusColor;
    end
    Screen('TextSize', win, layout.confirmTextSize);
    % Centred inside the button by DrawFormattedText itself (its winRect argument), which handles
    % the platform's text-baseline convention. It centres the font's line box (ascender + descender
    % space), not the capital letters, so the label is nudged by confirm.textNudgeY x text size.
    nudge = 0;
    if isfield(kb.confirm, 'textNudgeY') && ~isempty(kb.confirm.textNudgeY)
        nudge = round(kb.confirm.textNudgeY * layout.confirmTextSize);
    end
    centreRect = layout.confirmRect + [0 nudge 0 nudge];
    DrawFormattedText(win, kb.confirm.label, 'center', 'center', tc, [], [], [], [], [], centreRect);
end

% Bottom-left status (effort type | subblock | trial), same place and style as the arc screens
if ~isempty(statusText)
    Screen('TextStyle', win, 0);
    Screen('TextSize', win, prefs.instructions.subtleStatusSize);
    Screen('TextFont', win, prefs.instructions.textFont);
    DrawFormattedText(win, statusText, prefs.instructions.subtleStatusX, ...
        window.screenY - prefs.instructions.subtleStatusBottomMargin, prefs.instructions.subtleStatusColor);
end
end

function v = local_field(s, name, default)
if isstruct(s) && isfield(s, name) && ~isempty(s.(name))
    v = s.(name);
else
    v = default;
end
end

