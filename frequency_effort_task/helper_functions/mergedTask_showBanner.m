function mergedTask_showBanner(window, prefs, titleText, subtitleText, waitSec, abortKey)
if nargin < 6
    abortKey = [];
end
if nargin < 5 || isempty(waitSec)
    waitSec = prefs.instructions.subblockBannerSec;
end
if nargin < 4
    subtitleText = '';
end
Screen('FillRect', window.onScreen, prefs.bgColor);
Screen('TextStyle', window.onScreen, 1);
Screen('TextSize', window.onScreen, prefs.instructions.box.textSize);
DrawFormattedText(window.onScreen, strrep(titleText, '_', ' '), 'center', window.centerY - 60, prefs.txtColor);
Screen('TextStyle', window.onScreen, 0);
Screen('TextSize', window.onScreen, prefs.instructions.textSize);
if ~isempty(subtitleText)
    DrawFormattedText(window.onScreen, subtitleText, 'center', window.centerY + 30, prefs.txtColor);
end
Screen('Flip', window.onScreen);
mergedTask_waitOrAbort(waitSec, abortKey);
end
