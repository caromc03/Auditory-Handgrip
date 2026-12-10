function sim_textScreen(window, prefs, sim, titleStr, bodyStr, imgTex, abortKey, subtitleStr, imgSize)
% sim_textScreen  Subject-paced text screen: title, optional subtitle (e.g.
% "(Changepoint)"), wrapped body. Waits for SPACE. (imgTex / imgSize are kept in the signature
% for compatibility; the pitch explainer passes [] and draws no pictures.)
if nargin < 8 || isempty(subtitleStr), subtitleStr = ''; end
if nargin < 9 || isempty(imgSize),     imgSize     = 180; end
win = window.onScreen;
sx  = window.screenX;
sy  = window.screenY;

Screen('FillRect', win, prefs.bgColor);
Screen('TextFont', win, 'Arial');

% Title
Screen('TextSize', win, sim.titleSize);
Screen('TextStyle', win, 1);
DrawFormattedText(win, titleStr, 'center', round(sy * 0.15), prefs.txtColor, sim.wrapChars, [], [], 1.3);
Screen('TextStyle', win, 0);

% Subtitle (technical name in parentheses, just under the title)
bodyY = round(sy * 0.30);
if ~isempty(subtitleStr)
    Screen('TextSize', win, sim.subtitleSize);
    DrawFormattedText(win, subtitleStr, 'center', round(sy * 0.24), prefs.txtColor, sim.wrapChars, [], [], 1.2);
    bodyY = round(sy * 0.34);
end

% Body
Screen('TextSize', win, sim.bodySize);
DrawFormattedText(win, bodyStr, 'center', bodyY, prefs.txtColor, sim.wrapChars, [], [], 1.5);

% (no image in the pitch explainer)
if ~isempty(imgTex) && imgSize > 0
    Screen('DrawTexture', win, imgTex, [], CenterRectOnPoint([0 0 imgSize imgSize], round(sx * 0.5), round(sy * 0.68)));
end

% Prompt
Screen('TextSize', win, sim.promptSize);
DrawFormattedText(win, 'Press SPACE to continue', 'center', round(sy * 0.93), [150 150 150]);

Screen('Flip', win);
mergedTask_waitForSpace(prefs, abortKey, 0.25);
end
