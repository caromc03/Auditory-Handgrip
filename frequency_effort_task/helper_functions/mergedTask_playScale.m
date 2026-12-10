function mergedTask_playScale(window, devices, prefs, abortKey)
% mergedTask_playScale
% Plays the whole response keyboard from LOW to HIGH (outer keys included), lighting each key as it
% sounds, so the participant has a fresh reference of the range. Replaces mergedTask_playSoundSweep.
% Plays one key every prefs.pitch.scaleStepSemi semitones (1 = every other key at half-semitone
% spacing), each for prefs.pitch.scaleKeySec with prefs.pitch.scalePauseSec of silence between keys.
%
% Light and sound coincide: every tone is scheduled for a fixed time (PsychPortAudio 'Start' with a
% start time) and the screen with the lit key is flipped for that same time, instead of flipping
% first and starting the sound afterwards (which left the light ahead of the sound by the audio
% latency).
%
% Called before every practice block and before every main subblock (after the break).

if nargin < 4 || isempty(abortKey)
    abortKey = [];
end
if ~isfield(devices, 'pah') || isempty(devices.pah) || ~isfield(devices, 'toneBank') || isempty(devices.toneBank)
    fprintf('[Scale] Audio device or tone bank unavailable; skipping the scale.\n');
    return;
end

p = prefs.pitch;
layout = mergedTask_getKeyboardLayout(window, prefs);
stepKeys = max(1, round(p.scaleStepSemi / p.stepSemi));
keysToPlay = 1:stepKeys:p.nKeys;
if keysToPlay(end) ~= p.nKeys
    keysToPlay(end + 1) = p.nKeys;      % always end on the top key
end
ifi = Screen('GetFlipInterval', window.onScreen);
lead = prefs.keyboard.scaleLeadSec;      % how far ahead each tone / lit key is scheduled

% Instruction screen with the silent keyboard
state = struct('instruction', prefs.keyboard.text.scaleIntro, 'labels', true);
mergedTask_drawKeyboard(window, prefs, layout, state);
Screen('Flip', window.onScreen);
mergedTask_waitOrAbort(prefs.keyboard.scaleIntroSec, abortKey);

tNext = GetSecs() + lead;
for k = keysToPlay
    local_abort_check(abortKey, devices);
    % previous tone must be over before the buffer is refilled (it is: we waited for it below)
    mergedTask_playKeySound(devices, prefs, k, 'scale', tNext);       % scheduled, returns at once

    state = struct('instruction', prefs.keyboard.text.scalePlaying, 'labels', true, 'fillIdx', k);
    mergedTask_drawKeyboard(window, prefs, layout, state);
    Screen('Flip', window.onScreen, tNext - 0.5 * ifi);                % lit key shown at the tone's start

    % hold the lit key for the tone, then the pause with the keyboard silent and unlit
    local_wait_until(tNext + p.scaleKeySec, abortKey, devices);
    state = struct('instruction', prefs.keyboard.text.scalePlaying, 'labels', true);
    mergedTask_drawKeyboard(window, prefs, layout, state);
    Screen('Flip', window.onScreen);
    local_wait_until(tNext + p.scaleKeySec + p.scalePauseSec - lead, abortKey, devices);
    local_wait_playback_end(devices);                                  % make sure the device is idle
    tNext = GetSecs() + lead;
end

% Keyboard shown silent for a moment, then cleared
state = struct('instruction', '', 'labels', true);
mergedTask_drawKeyboard(window, prefs, layout, state);
Screen('Flip', window.onScreen);
mergedTask_waitOrAbort(prefs.keyboard.scaleEndSec, abortKey);
Screen('FillRect', window.onScreen, prefs.bgColor);
Screen('Flip', window.onScreen);
end

function local_wait_until(tTarget, abortKey, devices)
while GetSecs() < tTarget
    local_abort_check(abortKey, devices);
    WaitSecs(0.004);
end
end

function local_wait_playback_end(devices)
% Block (briefly) until the current tone has finished playing.
try
    st = PsychPortAudio('GetStatus', devices.pah);
    n = 0;
    while st.Active && n < 500
        WaitSecs(0.004);
        st = PsychPortAudio('GetStatus', devices.pah);
        n = n + 1;
    end
catch
end
end

function local_abort_check(abortKey, devices)
if isempty(abortKey)
    return;
end
[kd, ~, kc] = KbCheck(-1);
if kd && kc(abortKey)
    try, PsychPortAudio('Stop', devices.pah, 0, 1); catch, end %#ok<CTCH>
    error('User:Abort', 'Abort key pressed during the scale.');
end
end
