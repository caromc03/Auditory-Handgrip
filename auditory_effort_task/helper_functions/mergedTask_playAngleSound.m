function [soundOnset, soundFile, resolvedAngle] = mergedTask_playAngleSound(devices, prefs, angleDeg)
% mergedTask_playAngleSound
% Plays a preloaded angle sound from devices.soundBank using PsychPortAudio.
% No audioread/psychwavread/sound()/resample() calls happen here.

persistent warnedAngles
if isempty(warnedAngles)
    warnedAngles = [];
end

soundOnset = NaN;
soundFile = '';
resolvedAngle = NaN;

if ~isfield(devices, 'pah') || isempty(devices.pah)
    error('PsychPortAudio handle devices.pah is missing or empty.');
end
if ~isfield(devices, 'soundBank') || isempty(devices.soundBank) || ~isfield(devices.soundBank, 'angleToIndex')
    error('Sound bank is missing. Run mergedTask_loadSoundBank during device init.');
end

requestedAngle = round(double(angleDeg));
requestedAngle = min(max(requestedAngle, 90), 270);  % stay front-plane safe

available = devices.soundBank.availableFrontAngles(:)';
if isempty(available)
    error('Sound bank has no available front-plane angles.');
end

resolvedAngle = requestedAngle;
key = num2str(resolvedAngle);
if ~isKey(devices.soundBank.angleToIndex, key)
    allowFallback = true;
    if isfield(prefs, 'audio') && isfield(prefs.audio, 'allowNearestAngleFallback')
        allowFallback = logical(prefs.audio.allowNearestAngleFallback);
    end

    if ~allowFallback
        error('No sound file mapped for requested angle %d.', requestedAngle);
    end

    [~, ii] = min(abs(available - requestedAngle));
    resolvedAngle = available(ii);
    key = num2str(resolvedAngle);

    if ~ismember(requestedAngle, warnedAngles)
        fprintf('[Audio] No exact wav for %d deg. Using nearest %d deg.\n', requestedAngle, resolvedAngle);
        warnedAngles(end+1) = requestedAngle; %#ok<AGROW>
    end
end

idx = devices.soundBank.angleToIndex(key);
entry = devices.soundBank.entries(idx);
soundFile = entry.fullpath;
wavedata = entry.y;

% wavedata is already channel-matched to the open PTB stream at load time:
% mergedTask_loadSoundBank converts every clip to prefs.audio.channels, which is
% the channel count the stream was opened with. No GetStatus recheck is needed
% (the previous code read a non-existent field, st.OutDeviceChannels, and silently
% fell back to this same size in a try/catch).

try
    PsychPortAudio('Stop', devices.pah, 1, 0);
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

soundOnset = PsychPortAudio('Start', devices.pah, reps, 0, waitForStart);
if isempty(soundOnset) || ~isfinite(soundOnset) || soundOnset <= 0
    soundOnset = GetSecs();
end
end

function y = local_match_channels_ch_by_samples(y, nCh) %#ok<DEFNU>
% Retained helper (no longer called from this file) in case a caller needs to
% force a clip to nCh channels-by-samples after manual editing.
if size(y, 1) == nCh
    return;
end
if nCh == 1
    y = mean(y, 1);
elseif size(y, 1) == 1
    y = repmat(y, nCh, 1);
elseif size(y, 1) > nCh
    y = y(1:nCh, :);
else
    y = [y; repmat(y(end, :), nCh - size(y, 1), 1)];
end
end
