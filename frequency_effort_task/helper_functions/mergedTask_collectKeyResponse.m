function resp = mergedTask_collectKeyResponse(window, devices, prefs, modeName, spec, trialLabel, abortKey)
% mergedTask_collectKeyResponse
% The keyboard response screen. Replaces mergedTask_collectArcResponse for both reports:
%   modeName = 'REPRODUCE'  find the note the partner just played   (was 'LOCALIZE')
%   modeName = 'PREDICT'    choose the note the partner will play next
%
% Mouse only. The participant clicks keys to hear them (each click plays that key through the tone
% bank, cutting off the previous one), the clicked key stays filled as the current choice, the key
% under the pointer gets a thicker outline, and CONFIRM (a click on the button) ends the response.
% CONFIRM does nothing until at least prefs.keyboard.minKeysBeforeConfirm keys have been played.
% The pointer starts just below the keyboard at a random key column (prefs.keyboard.startMode
% 'random'; 'center' = the middle key), so the first key heard is not anchored to one spot.
%
% resp fields
%   keyIdx        confirmed key index 1..nKeys     semi / hz   its semitone coordinate and frequency
%   clickTime     GetSecs of the CONFIRM click     rt          clickTime - windowOnset (first flip)
%   windowOnset   first Flip of the keyboard screen
%   firstKeyTime  GetSecs of the first key click   firstKeyIdx  which key that was
%   nKeysPlayed   number of key clicks             keysPlayed   their key indices, in order (row vector)
%   keyClickTimes GetSecs of every key click       startKeyIdx  column where the pointer started
%   mouseX/Y      pointer position at CONFIRM
% The trial table stores keysPlayed as text (mat2str) because its length varies from trial to trial.
%
% Triggers are sent by the caller (LOCALIZATION_/PREDICTION_ONSET before, _CLICK after), exactly as
% for the arc, so the event codes are unchanged.

modeName = upper(modeName);
if nargin < 7 || isempty(abortKey)
    abortKey = KbName(prefs.task.abortKeyName);
end
kb = prefs.keyboard;
nKeys = prefs.pitch.nKeys;

resp = struct('keyIdx', NaN, 'semi', NaN, 'hz', NaN, 'clickTime', NaN, 'rt', NaN, 'windowOnset', NaN, ...
    'firstKeyTime', NaN, 'firstKeyIdx', NaN, 'nKeysPlayed', 0, 'keysPlayed', zeros(1, 0), ...
    'keyClickTimes', zeros(1, 0), 'startKeyIdx', NaN, 'mouseX', NaN, 'mouseY', NaN);

layout = mergedTask_getKeyboardLayout(window, prefs);

switch modeName
    case 'PREDICT'
        instructionText = kb.text.predict;
    case 'REPRODUCE'
        instructionText = kb.text.reproduce;
    otherwise
        error('mergedTask_collectKeyResponse: modeName must be REPRODUCE or PREDICT (got %s).', modeName);
end

statusText = sprintf('%s | %s | %s', strrep(spec.effortType, '_', ' '), strrep(spec.subblockType, '_', ' '), trialLabel);

% Pointer start: random key column (kept startMarginKeys away from the ends) or the centre key.
if strcmpi(kb.startMode, 'random')
    m = min(max(round(kb.startMarginKeys), 0), floor((nKeys - 1) / 2));
    startKeyIdx = randi([1 + m, nKeys - m]);
else
    startKeyIdx = round((nKeys + 1) / 2);
end
resp.startKeyIdx = startKeyIdx;
SetMouse(round(layout.keyCenterX(startKeyIdx)), round(layout.startY), window.onScreen);

[~, ~, buttonsAtStart] = GetMouse(window.onScreen);
prevDown = any(buttonsAtStart);      % a button already held when the screen opens is not a click

restoreCursor = false;
if ismac
    try
        HideCursor(window.onScreen);
        restoreCursor = prefs.task.debug;
    catch
    end
end
cleanupObj = onCleanup(@() local_restore_cursor(restoreCursor)); %#ok<NASGU>

selected = NaN;
keysPlayed = zeros(1, 0);
keyClickTimes = zeros(1, 0);
windowOnset = NaN;

while true
    local_abort_guard(abortKey);
    [mouseX, mouseY, buttons] = GetMouse(window.onScreen);
    isDown = any(buttons);

    hoverKey = local_key_at(layout, mouseX, mouseY);
    hoverConfirm = IsInRect(mouseX, mouseY, layout.confirmRect);
    canConfirm = isfinite(selected) && numel(keysPlayed) >= kb.minKeysBeforeConfirm;

    % A click is the moment the button goes down (edge), never a held button.
    if isDown && ~prevDown
        if isfinite(hoverKey)
            selected = hoverKey;
            keysPlayed(end + 1) = hoverKey; %#ok<AGROW>
            tClick = mergedTask_playKeySound(devices, prefs, hoverKey, 'key');
            keyClickTimes(end + 1) = tClick; %#ok<AGROW>
            if ~isfinite(resp.firstKeyTime)
                resp.firstKeyTime = tClick;
                resp.firstKeyIdx = hoverKey;
            end
        elseif hoverConfirm && canConfirm
            resp.clickTime = GetSecs();
            resp.rt = resp.clickTime - windowOnset;
            resp.mouseX = mouseX;
            resp.mouseY = mouseY;
            break;
        end
    end
    prevDown = isDown;

    state = struct();
    state.fillIdx = selected;
    state.hoverIdx = hoverKey;
    state.instruction = instructionText;
    state.labels = true;
    state.confirm = struct('show', true, 'enabled', canConfirm, 'hover', hoverConfirm);
    state.statusText = statusText;
    mergedTask_drawKeyboard(window, prefs, layout, state);

    % Pointer dot (the system cursor is hidden outside debug mode)
    r = layout.pointerSize / 2;
    Screen('FillOval', window.onScreen, kb.pointerColor, [mouseX - r, mouseY - r, mouseX + r, mouseY + r]);

    vbl = Screen('Flip', window.onScreen);
    if ~isfinite(windowOnset)
        windowOnset = vbl;
    end
end

resp.windowOnset = windowOnset;
resp.keyIdx = selected;
resp.semi = prefs.pitch.keysSemi(selected);
resp.hz = prefs.pitch.keysHz(selected);
resp.nKeysPlayed = numel(keysPlayed);
resp.keysPlayed = keysPlayed;
resp.keyClickTimes = keyClickTimes;

% Let the last clicked key finish (<= keyClickSec) so the tone is not cut with a click; the response
% time was already taken at the CONFIRM click.
if kb.finishSoundOnConfirm
    try
        PsychPortAudio('Stop', devices.pah, 1, 0);
    catch
    end
end
end

function k = local_key_at(layout, x, y)
% Index of the key under (x, y), NaN if the pointer is not on a key.
k = NaN;
if y < layout.keyTop || y > layout.keyBottom || x < layout.leftEdge || x > layout.rightEdge
    return;
end
pitch = layout.keyWidth + layout.keyGap;
cand = floor((x - layout.leftEdge) / pitch) + 1;
cand = min(max(cand, 1), layout.nKeys);
if IsInRect(x, y, layout.keyRects(:, cand)')
    k = cand;
end
end

function local_abort_guard(abortKey)
[kd, ~, kc] = KbCheck(-1);
if kd && kc(abortKey)
    error('User:Abort', 'Aborted by user.');
end
end

function local_restore_cursor(doRestore)
if doRestore
    try
        ShowCursor('Arrow');
    catch
    end
end
end
