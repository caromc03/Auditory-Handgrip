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
% LIMIT ON KEYS PLAYED (same rule as the online version, 2026-12-11). prefs.keyboard.maxKeysReproduce
% (REPRODUCE) and prefs.keyboard.maxKeysPredict (PREDICT) give the most keys that can be played on one
% response screen; 0, empty or a missing field = no limit (the task as it was). Every click on a key
% counts as one try, also a click on the same key again. The last key played is the answer and CONFIRM
% can be pressed after any number of keys. Once the limit is reached, clicks on keys do nothing (no
% sound, no highlight, the answer stays) and are only counted in resp.nBlockedKeyClicks. A small line
% under the instruction shows "Tries left: N", then "No tries left. Press CONFIRM."
% (prefs.keyboard.text.triesLeft / triesNone). With no limit that line is not drawn.
%
% resp fields
%   keyIdx        confirmed key index 1..nKeys     semi / hz   its semitone coordinate and frequency
%   clickTime     GetSecs of the CONFIRM click     rt          clickTime - windowOnset (first flip)
%   windowOnset   first Flip of the keyboard screen
%   firstKeyTime  GetSecs of the first key click   firstKeyIdx  which key that was
%   nKeysPlayed   number of key clicks             keysPlayed   their key indices, in order (row vector)
%   keyClickTimes GetSecs of every key click       startKeyIdx  column where the pointer started
%   mouseX/Y      pointer position at CONFIRM
%   maxKeys       the limit used on this screen (0 = none)
%   nBlockedKeyClicks  clicks on keys after the limit was reached (never played, never the answer)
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
    'keyClickTimes', zeros(1, 0), 'startKeyIdx', NaN, 'mouseX', NaN, 'mouseY', NaN, ...
    'maxKeys', 0, 'nBlockedKeyClicks', 0);

layout = mergedTask_getKeyboardLayout(window, prefs);

switch modeName
    case 'PREDICT'
        instructionText = kb.text.predict;
    case 'REPRODUCE'
        instructionText = kb.text.reproduce;
    otherwise
        error('mergedTask_collectKeyResponse: modeName must be REPRODUCE or PREDICT (got %s).', modeName);
end

% Limit on the number of keys that can be played on this screen (0 = no limit).
if strcmp(modeName, 'PREDICT')
    maxKeys = local_limit(kb, 'maxKeysPredict');
else
    maxKeys = local_limit(kb, 'maxKeysReproduce');
end
resp.maxKeys = maxKeys;
minKeysToConfirm = kb.minKeysBeforeConfirm;
if maxKeys > 0
    minKeysToConfirm = min(minKeysToConfirm, maxKeys);   % CONFIRM must stay reachable under the limit
end
triesLeftFormat = local_text(kb, 'triesLeft', 'Tries left: %d');
triesNoneText = local_text(kb, 'triesNone', 'No tries left. Press CONFIRM.');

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
nBlocked = 0;
windowOnset = NaN;

while true
    local_abort_guard(abortKey);
    [mouseX, mouseY, buttons] = GetMouse(window.onScreen);
    isDown = any(buttons);

    hoverKey = local_key_at(layout, mouseX, mouseY);
    hoverConfirm = IsInRect(mouseX, mouseY, layout.confirmRect);
    canConfirm = isfinite(selected) && numel(keysPlayed) >= minKeysToConfirm;
    limitReached = maxKeys > 0 && numel(keysPlayed) >= maxKeys;

    % A click is the moment the button goes down (edge), never a held button.
    if isDown && ~prevDown
        if isfinite(hoverKey) && limitReached
            nBlocked = nBlocked + 1;         % no tries left: no sound, the answer stays the last key played
        elseif isfinite(hoverKey)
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

    % Tries line and key highlight for this frame (after the click above, so the count is current)
    counterText = '';
    hoverShown = hoverKey;
    if maxKeys > 0
        triesLeft = max(0, maxKeys - numel(keysPlayed));
        if triesLeft > 0
            counterText = sprintf(triesLeftFormat, triesLeft);
        else
            counterText = triesNoneText;
            hoverShown = NaN;                % keys can no longer be played: no outline under the pointer
        end
    end

    state = struct();
    state.fillIdx = selected;
    state.hoverIdx = hoverShown;
    state.instruction = instructionText;
    state.counter = counterText;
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
resp.nBlockedKeyClicks = nBlocked;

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

function n = local_limit(kb, fieldName)
% Limit on keys played from prefs.keyboard; 0 (no limit) if the field is missing, empty or not a number.
n = 0;
if isfield(kb, fieldName) && ~isempty(kb.(fieldName)) && isnumeric(kb.(fieldName)) && isfinite(kb.(fieldName)(1))
    n = max(0, round(kb.(fieldName)(1)));
end
end

function t = local_text(kb, fieldName, default)
% Wording from prefs.keyboard.text, with a default so an older prefs file still runs.
t = default;
if isfield(kb, 'text') && isfield(kb.text, fieldName) && ~isempty(kb.text.(fieldName))
    t = kb.text.(fieldName);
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
