function [correctFlag, errorSemi] = mergedTask_showKeyFeedback(window, devices, prefs, spec, trueKeyIdx, reportedKeyIdx, abortKey)
% mergedTask_showKeyFeedback
% Scores a reproduction and, when spec.doFeedback is true, shows the keyboard with the chosen key
% filled and the true key outlined (green = within prefs.fdbk.semiThresh semitones, red = not), replays
% the partner's note once (prefs.fdbk.replayTrue) and holds the screen for prefs.fdbk.duration.
% Three messages: "Perfect!" within prefs.fdbk.perfectThresh (the exact key by default), "Good job!"
% within semiThresh, "Not quite right." beyond it. correctFlag = within semiThresh.
% Replaces mergedTask_showFeedback.
%
% errorSemi = reported - true, in semitones: POSITIVE = the participant answered HIGHER than the note.
% (Note the sign: the old arc feedback returned true - reported. Every analysis of the pitch task
% should use report minus true, as here.)

if nargin < 7 || isempty(abortKey)
    abortKey = KbName(prefs.task.abortKeyName);
end
keysSemi = prefs.pitch.keysSemi;
nKeys = prefs.pitch.nKeys;

trueKeyIdx = min(max(round(trueKeyIdx), 1), nKeys);
if ~isfinite(reportedKeyIdx)
    errorSemi = NaN;
    correctFlag = false;
else
    reportedKeyIdx = min(max(round(reportedKeyIdx), 1), nKeys);
    errorSemi = keysSemi(reportedKeyIdx) - keysSemi(trueKeyIdx);
    correctFlag = abs(errorSemi) <= prefs.fdbk.semiThresh + 1e-9;
end

if ~spec.doFeedback
    return;
end

layout = mergedTask_getKeyboardLayout(window, prefs);
perfectThresh = 0;
if isfield(prefs.fdbk, 'perfectThresh') && ~isempty(prefs.fdbk.perfectThresh)
    perfectThresh = prefs.fdbk.perfectThresh;
end
if correctFlag && abs(errorSemi) <= perfectThresh + 1e-9 && isfield(prefs.fdbk.text, 'perfect')
    markColor = prefs.fdbk.correctArc;
    instructionText = prefs.fdbk.text.perfect;
elseif correctFlag
    markColor = prefs.fdbk.correctArc;
    instructionText = prefs.fdbk.text.correct;
else
    markColor = prefs.fdbk.incorrectArc;
    instructionText = prefs.fdbk.text.incorrect;
end

state = struct();
if isfinite(reportedKeyIdx)
    state.fillIdx = reportedKeyIdx;
end
state.markIdx = trueKeyIdx;
state.markColor = markColor;
state.markPx = max(2, round(prefs.fdbk.trueOutlinePx * layout.scale));
state.instruction = instructionText;
state.labels = true;
state.confirm = struct('show', false, 'enabled', false, 'hover', false);
mergedTask_drawKeyboard(window, prefs, layout, state);

% Outline and replayed note appear together: the tone is scheduled for the flip time.
if prefs.fdbk.replayTrue
    ifi = Screen('GetFlipInterval', window.onScreen);
    tShow = GetSecs() + prefs.fdbk.leadSec;
    mergedTask_playKeySound(devices, prefs, trueKeyIdx, 'note', tShow);
    Screen('Flip', window.onScreen, tShow - 0.5 * ifi);
else
    Screen('Flip', window.onScreen);
end
mergedTask_waitOrAbort(prefs.fdbk.duration, abortKey);
end
