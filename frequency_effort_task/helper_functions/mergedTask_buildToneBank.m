function bank = mergedTask_buildToneBank(prefs)
% mergedTask_buildToneBank
% Synthesizes every key of the pitch keyboard once, at device init, and returns them as a bank that
% mergedTask_playKeySound plays through PsychPortAudio. Replaces mergedTask_loadSoundBank (the HRTF
% wav bank of the localization task): no files are read, nothing is loaded at trial time.
%
% Pitch space (prefs.pitch): keyIdx 1..nKeys counts the keys of the RESPONSE keyboard from the lowest;
% the semitone coordinate of a key is keysSemi(keyIdx) (0 = fLoHz), its frequency fLoHz * 2^(semi/12).
% With the defaults the presented range is 0..24 semitones (220-880 Hz, 49 keys) and the response
% keyboard adds 2 semitones on each side: -2..26, 196-988 Hz, 57 keys. The outer keys are built like
% the others (they can be clicked) but the generator never presents them. Keep the three units apart
% in the data: keyIdx (integer, 1-based), semi (steps of stepSemi), Hz.
%
% Three versions of every key are built, identical except for duration:
%   bank.note{k}   the partner's note (prefs.pitch.noteSec), played at the threshold cross
%   bank.key{k}    a clicked key on the response keyboard (prefs.pitch.keyClickSec)
%   bank.scale{k}  one step of the low-to-high scale (prefs.pitch.scaleKeySec)
% Each is a channels x samples double matrix, already matched to the open PTB stream (sample rate
% and channel count from prefs.audio after mergedTask_initDevices opened the device), scaled by
% prefs.pitch.level and prefs.audio.volumeScale and clipped to [-1 1], ready for FillBuffer.
%
% Timbre: harmonic complex (fundamental + harmonics weighted by prefs.pitch.harmonics), raised-cosine
% on/off ramps of prefs.pitch.rampMs, peak-normalised per tone so every key has the same peak level.
% Same synthesis as selftest_pitch.m (local_tone), so the task sounds like the pilot.

p = prefs.pitch;

fs = 44100;
if isfield(prefs, 'audio') && isfield(prefs.audio, 'sampleRate') && ~isempty(prefs.audio.sampleRate)
    fs = double(prefs.audio.sampleRate);
end
nCh = 2;
if isfield(prefs, 'audio') && isfield(prefs.audio, 'channels') && ~isempty(prefs.audio.channels)
    nCh = max(1, round(double(prefs.audio.channels)));
end
volumeScale = 1;
if isfield(prefs, 'audio') && isfield(prefs.audio, 'volumeScale') && ~isempty(prefs.audio.volumeScale)
    volumeScale = double(prefs.audio.volumeScale);
end

keysSemi = p.keysSemi(:)';
nKeys = numel(keysSemi);
keysHz = p.fLoHz * 2 .^ (keysSemi / 12);

bank = struct();
bank.keysSemi   = keysSemi;
bank.keysHz     = keysHz;
bank.nKeys      = nKeys;
bank.stepSemi   = p.stepSemi;
bank.fs         = fs;
bank.channels   = nCh;
bank.noteSec    = p.noteSec;
bank.keyClickSec = p.keyClickSec;
bank.scaleKeySec = p.scaleKeySec;
bank.note  = cell(1, nKeys);
bank.key   = cell(1, nKeys);
bank.scale = cell(1, nKeys);
bank.label = cell(1, nKeys);

for k = 1:nKeys
    bank.note{k}  = local_tone(keysHz(k), p.noteSec, p, fs, nCh, volumeScale);
    bank.key{k}   = local_tone(keysHz(k), p.keyClickSec, p, fs, nCh, volumeScale);
    bank.scale{k} = local_tone(keysHz(k), p.scaleKeySec, p, fs, nCh, volumeScale);
    bank.label{k} = sprintf('key%02d_%.1fst_%.1fHz', k, keysSemi(k), keysHz(k));
end

fprintf('[ToneBank] %d keys, %.0f-%.0f Hz, %.2g-semitone steps, note %.0f ms / key click %.0f ms / scale step %.0f ms, %.0f Hz, %d channel(s).\n', ...
    nKeys, keysHz(1), keysHz(end), p.stepSemi, 1000 * p.noteSec, 1000 * p.keyClickSec, 1000 * p.scaleKeySec, fs, nCh);
end

function y = local_tone(fHz, durSec, p, fs, nCh, volumeScale)
% Harmonic complex, ramped, peak-normalised to p.level, then the global volume scale. Returns
% channels x samples (the orientation PsychPortAudio('FillBuffer') expects).
n = max(2, round(durSec * fs));
t = (0:n - 1) / fs;
y = zeros(1, n);
for h = 1:numel(p.harmonics)
    if h * fHz < fs / 2
        y = y + p.harmonics(h) * sin(2 * pi * h * fHz * t);
    end
end
nr = round(p.rampMs / 1000 * fs);
nr = max(1, min(nr, floor(n / 2)));
ramp = (1 - cos(pi * (0:nr - 1) / nr)) / 2;          % raised-cosine on/off ramps
y(1:nr) = y(1:nr) .* ramp;
y(end - nr + 1:end) = y(end - nr + 1:end) .* fliplr(ramp);
y = p.level * y / max(abs(y));
y = y .* volumeScale;
y = max(min(y, 1), -1);
y = repmat(y, nCh, 1);                                % same signal in every channel (diotic)
end
