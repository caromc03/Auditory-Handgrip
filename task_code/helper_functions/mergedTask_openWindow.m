function window = mergedTask_openWindow(prefs)
% mergedTask_openWindow

PsychDefaultSetup(1);

if prefs.task.skipSyncTests
    Screen('Preference', 'SkipSyncTests', 1);
else
    Screen('Preference', 'SkipSyncTests', 0);
end

window.screenNumber = max(Screen('Screens'));
availableScreens = Screen('Screens');

% Debug transparency + cursor 
if prefs.task.debug
    PsychDebugWindowConfiguration(0, 0.5);  % 50% transparent, may need to change 0.08 fro windows 
end

if isfield(prefs.task, 'fullScreen') && prefs.task.fullScreen
    screenRect = [];
elseif isfield(prefs.task, 'debugRect')
    screenRect = prefs.task.debugRect;
else
    screenRect = [0 0 1200 900];
end

bg = [0 0 0];

try
    [window.onScreen, rect] = Screen('OpenWindow', window.screenNumber, bg, screenRect);
catch ME
    if ismac
        fprintf('[OpenWindow] Initial window open failed on Mac. Retrying alternate screen/display configurations.\n');
        Screen('CloseAll');

        candidateScreens = [window.screenNumber, availableScreens(:)'];
        if ~ismember(0, candidateScreens)
            candidateScreens(end + 1) = 0; %#ok<AGROW>
        end
        candidateScreens = unique(candidateScreens, 'stable');

        openSucceeded = false;
        lastME = ME;

        for iScreen = 1:numel(candidateScreens)
            testScreen = candidateScreens(iScreen);
            rectOptions = {screenRect, []};

            if ~isempty(screenRect)
                try
                    screenBounds = Screen('Rect', testScreen);
                    reqW = screenRect(3) - screenRect(1);
                    reqH = screenRect(4) - screenRect(2);
                    maxW = max(200, screenBounds(3) - 40);
                    maxH = max(200, screenBounds(4) - 80);
                    useW = min(reqW, maxW);
                    useH = min(reqH, maxH);
                    [cx, cy] = RectCenter(screenBounds);
                    rectOptions = {[0 0 useW useH], CenterRectOnPointd([0 0 useW useH], cx, cy), []};
                catch
                    rectOptions = {screenRect, []};
                end
            end

            for iRect = 1:numel(rectOptions)
                try
                    fprintf('[OpenWindow] Retry screen %d with %s mode.\n', testScreen, local_rect_label(rectOptions{iRect}));
                    [window.onScreen, rect] = Screen('OpenWindow', testScreen, bg, rectOptions{iRect});
                    window.screenNumber = testScreen;
                    openSucceeded = true;
                    break;
                catch retryME
                    lastME = retryME;
                    Screen('CloseAll');
                end
            end

            if openSucceeded
                break;
            end
        end

        if ~openSucceeded
            rethrow(lastME);
        end
    else
        rethrow(ME);
    end
end
window.screenRect = rect;

% Identity gamma table. The task colors were photometer-matched (colorLumCheck.m) with this
% table loaded, so the task must show RGB values through the same table. Never load anything
% back afterwards (LoadIdentityClut RETURNS the OLD table -- reloading it would undo this).
% sca / Screen('CloseAll') restores the original table at the end.
useClut = true;
if isfield(prefs, 'task') && isfield(prefs.task, 'useIdentityClut') && ~isempty(prefs.task.useIdentityClut)
    useClut = logical(prefs.task.useIdentityClut);
end
window.identityClutLoaded = false;
if useClut
    try
        LoadIdentityClut(window.onScreen);
        window.identityClutLoaded = true;
    catch clutME
        warning('mergedTask_openWindow:clut', ['LoadIdentityClut failed (%s). The task will run, but colors ' ...
            'may not match the photometer calibration on this machine.'], clutME.message);
    end
end

% cursor 
if prefs.task.debug
    ShowCursor('Arrow');   % always visible in debug
else
    HideCursor(window.onScreen);
end

Screen('BlendFunction', window.onScreen, 'GL_SRC_ALPHA', 'GL_ONE_MINUS_SRC_ALPHA');

window.black    = BlackIndex(window.onScreen);
window.white    = WhiteIndex(window.onScreen);
window.gray     = mean([window.black window.white]);
window.fontsize = 24;
window.bcolor   = window.black;

[window.screenX, window.screenY] = Screen('WindowSize', window.onScreen);
window.centerX = window.screenX * 0.5;
window.centerY = window.screenY * 0.5;
window.centerXL = floor(mean([0 window.centerX]));
window.centerXR = floor(mean([window.centerX window.screenX]));

Screen('TextSize', window.onScreen, window.fontsize);
Screen('TextFont', window.onScreen, 'Arial');

end

function label = local_rect_label(rect)
if isempty(rect)
    label = 'fullscreen';
else
    label = 'windowed';
end
end