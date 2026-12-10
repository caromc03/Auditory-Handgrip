function [soundOnset, soundLabel, resolvedKeyIdx] = mergedTask_playKeySound(devices, prefs, keyIdx, kind, whenTime)
% mergedTask_playKeySound
% Plays one key of the pre-built tone bank (devices.toneBank) through PsychPortAudio.
% Replaces mergedTask_playAngleSound: same FillBuffer / Start sequence, same repetitions and
% waitForStart prefs, same onset timestamp (the value PsychPortAudio('Start') returns, or GetSecs
% when the driver gives none), so the SOUND_ONSET trigger and the trial timing are unchanged.
%
%   keyIdx    integer key index 1..nKeys (NOT the semitone coordinate; see mergedTask_buildToneBank)
%   kind      'note'  the partner's note (prefs.pitch.noteSec)          [default]
%             'key'   a clicked key on the response keyboard (prefs.pitch.keyClickSec)
%             'scale' one step of the low-to-high scale (prefs.pitch.scaleKeySec)
%   whenTime  optional GetSecs time at which the tone should START. Given, the start is scheduled
%             and the call returns at once with soundOnset = whenTime (the screen that goes with the
%             tone is then flipped for the same moment, so light and sound coincide: scale, feedback).
%             Omitted, the tone starts now and the call waits for the true onset (the partner's note
%             at the threshold cross, a clicked key).
%
% A tone that is still sounding (a key clicked quickly after another) is stopped at once first,
% because the buffer cannot be refilled while the device plays.
%
% Returns the onset time, a text label of what was played (key index, semitones, Hz) that goes into
% the trial table in place of the old wav filename, and the key index actually played (keyIdx
% rounded and clamped to the keyboard, with a one-time warning if it had to be changed).

persistent warnedKeys
if isempty(warnedKeys)
    warnedKeys = [];
end
if nargin < 4 || isempty(kind)
    kind = 'note';
end
if nargin < 5
    whenTime = [];
end

soundOnset = NaN;
soundLabel = '';
resolvedKeyIdx = NaN;

if ~isfield(devices, 'pah') || isempty(devices.pah)
    error('PsychPortAudio handle devices.pah is missing or empty.');
end
if ~isfield(devices, 'toneBank') || isempty(devices.toneBank) || ~isfield(devices.toneBank, 'nKeys')
    error('Tone bank is missing. Run mergedTask_buildToneBank during device init.');
end
bank = devices.toneBank;

requested = round(double(keyIdx));
resolvedKeyIdx = min(max(requested, 1), bank.nKeys);
if resolvedKeyIdx ~= requested && ~ismember(requested, warnedKeys)
    fprintf('[Audio] Key index %g is off the keyboard (1..%d). Playing key %d instead.\n', keyIdx, bank.nKeys, resolvedKeyIdx);
    warnedKeys(end+1) = requested; %#ok<AGROW>
end

switch lower(kind)
    case 'note'
        wavedata = bank.note{resolvedKeyIdx};
    case 'key'
        wavedata = bank.key{resolvedKeyIdx};
    case 'scale'
        wavedata = bank.scale{resolvedKeyIdx};
    otherwise
        error('mergedTask_playKeySound: unknown kind "%s" (note | key | scale).', kind);
end
soundLabel = sprintf('%s_%s', bank.label{resolvedKeyIdx}, lower(kind));

% Stop whatever is still sounding (a previous clicked key) so the buffer can be refilled.
try
    st = PsychPortAudio('GetStatus', devices.pah);
    if st.Active
        PsychPortAudio('Stop', devices.pah, 0, 1);
    end
catch
end

PsychPortAudio('FillBuffer', devices.pah, wavedata);

reps = 1;
if isfield(prefs, 'audio') && isfield(prefs.audio, 'repetitions') && ~isempty(prefs.audio.repetitions)
    reps = prefs.audio.repetitions;
end
waitForStart = 1;
if isfield(prefs, 'audio') && isfield(prefs.audio, 'waitForStart') && ~isempty(prefs.audio.waitForStart)
    waitForStart = prefs.audio.waitForStart;
end

if ~isempty(whenTime)
    PsychPortAudio('Start', devices.pah, reps, whenTime, 0);
    soundOnset = whenTime;
    return;
end

soundOnset = PsychPortAudio('Start', devices.pah, reps, 0, waitForStart);
if isempty(soundOnset) || ~isfinite(soundOnset) || soundOnset <= 0
    soundOnset = GetSecs();
end
end
