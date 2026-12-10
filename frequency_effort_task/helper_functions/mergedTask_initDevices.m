function [devices, prefs, ioObj] = mergedTask_initDevices(paths, prefs, window)
% mergedTask_initDevices

if nargin < 3 
    window = [];
end

devices = struct();
devices.useEL = false;
devices.edfFile = '';
devices.pah = [];
devices.toneBank = [];
devices.audioDeviceInfo = struct();
% Destination for the received EyeLink EDF on cleanup: the dedicated eyelinkData
% folder defined in auditory_paths (was previously pwd/edf_out). The EDF filename
% (prefs.edfFullName) encodes subject + session, so one shared folder is collision-free.
if isfield(paths, 'eyelinkDataDir') && ~isempty(paths.eyelinkDataDir)
    devices.edfOutDir = paths.eyelinkDataDir;
else
    devices.edfOutDir = fullfile(pwd, 'eyelinkData');
end

%% Parallel port
ioObj = [];
if prefs.useParallelPort
    try
        ioObj = io64;
        status = io64(ioObj);
        if status ~= 0
            warning('Parallel-port init failed (io64 status %d). Disabling parallel port.', status);
            prefs.useParallelPort = false;
            ioObj = [];
        end
    catch ME
        warning('Parallel-port init failed: %s. Disabling parallel port.', ME.message);
        prefs.useParallelPort = false;
        ioObj = [];
    end
end

%% Audio
InitializePsychSound(0);
[devices.pah, audioInfo, prefs] = local_open_audio_device(prefs);
devices.audioDeviceInfo = audioInfo;

% Every key of the response keyboard is synthesized once, matched to the stream just opened
% (prefs.audio.sampleRate / channels were updated by local_open_audio_device). No files are read.
devices.toneBank = mergedTask_buildToneBank(prefs);

%% EyeLink
if prefs.useEyeLink
    try
        el = EyelinkInitDefaults(window.onScreen); 
        ok = EyelinkInit(prefs.eyelinkDummyMode, prefs.eyelinkEnableCallbacks);
        if ok <= 0
            error('EyelinkInit returned %d', ok);
        end

        try
            Eyelink('Command', 'calibration_type = %s', prefs.eyelinkCalType);
        catch
        end
        try
            Eyelink('Command', 'screen_pixel_coords = %ld %ld %ld %ld', 0, 0, window.screenX - 1, window.screenY - 1);
        catch
        end

        edfBase = regexprep(upper(char(prefs.edfBase)), '[^A-Z0-9_]', '');
        if isempty(edfBase)
            edfBase = 'AUDTASK';
        end
        edfBase = edfBase(1:min(8, numel(edfBase)));
        devices.edfFile = [edfBase '.edf'];
        rc = Eyelink('Openfile', devices.edfFile);
        if rc ~= 0
            error('Could not open EDF file %s (rc=%d).', devices.edfFile, rc);
        end

        if prefs.doEyelinkCal
            EyelinkDoTrackerSetup(el);
        end

        Eyelink('StartRecording');
        WaitSecs(0.2);
        err = Eyelink('CheckRecording');
        if err ~= 0
            error('CheckRecording failed with code %d.', err);
        end
        devices.useEL = true;
    catch ME
        warning('EyeLink initialization failed: %s. Continuing without EyeLink.', ME.message);
        try, Eyelink('StopRecording'); catch, end
        try, Eyelink('SetOfflineMode'); catch, end
        try, Eyelink('CloseFile'); catch, end
        try, Eyelink('Shutdown'); catch, end
        prefs.useEyeLink = false;
        prefs.sendEyelinkMsgs = false;
        devices.useEL = false;
        devices.edfFile = '';
    end
end

%% BIOPAC
if prefs.useHandgrip
    if ~libisloaded(prefs.biopacLib)
        error(['BIOPAC library is not loaded. Run SetupBiopac first. ' ...
               sprintf('Recommended: SetupBiopac(1,%g); StartAcquisitionNoDaemon();', prefs.biopacRecommendedSetupMs)]);
    end

    if prefs.biopacStartInsideTask
        rc = calllib(prefs.biopacLib, 'startAcquisition');
        fprintf('BIOPAC startAcquisition: %s\n', local_rc_to_str(rc));
    end

    for i = 1:3
        v = mergedTask_readEffortVolt(prefs); %#ok<NASGU>
        WaitSecs(0.01);
    end
end
end

function [pah, info, prefs] = local_open_audio_device(prefs)
info = struct('DeviceIndex', [], 'DeviceName', '', 'HostAudioAPIName', '', ...
              'DefaultSampleRate', [], 'NrOutputChannels', []);
pah = [];

allDevs = PsychPortAudio('GetDevices');
outMask = arrayfun(@(d) isfield(d, 'NrOutputChannels') && d.NrOutputChannels > 0, allDevs);
outDevs = allDevs(outMask);
if isempty(outDevs)
    error('PsychPortAudio found no playback-capable output devices.');
end

if isfield(prefs, 'audio') && isfield(prefs.audio, 'debugListDevices') && prefs.audio.debugListDevices
    fprintf('\n[PTB audio output devices]\n');
    for i = 1:numel(outDevs)
        fprintf('  DeviceIndex=%d | Out=%d | DefaultRate=%g | API=%s | %s\n', ...
            outDevs(i).DeviceIndex, outDevs(i).NrOutputChannels, outDevs(i).DefaultSampleRate, ...
            outDevs(i).HostAudioAPIName, outDevs(i).DeviceName);
    end
    fprintf('\n');
end

requestedDevice = [];
requestedInfo = [];
if isnumeric(prefs.audio.device) && isscalar(prefs.audio.device) && ~isempty(prefs.audio.device)
    idx = find([outDevs.DeviceIndex] == prefs.audio.device, 1, 'first');
    if ~isempty(idx)
        requestedDevice = outDevs(idx).DeviceIndex; %#ok<NASGU>
        requestedInfo = outDevs(idx);
    else
        warning('Requested PsychPortAudio device index %g was not found among output devices. Falling back to auto-selection.', prefs.audio.device);
        prefs.audio.device = [];
    end
elseif isfield(prefs.audio, 'preferredDeviceName') && ischar(prefs.audio.preferredDeviceName) && ~isempty(strtrim(prefs.audio.preferredDeviceName))
    idx = find(contains(lower({outDevs.DeviceName}), lower(strtrim(prefs.audio.preferredDeviceName))), 1, 'first');
    if ~isempty(idx)
        requestedInfo = outDevs(idx);
    else
        warning('No PTB audio output device matched preferredDeviceName="%s". Falling back to auto-selection.', prefs.audio.preferredDeviceName);
    end
end

candidateInfos = {};
if ~isempty(requestedInfo)
    candidateInfos{end+1} = requestedInfo; %#ok<AGROW>
end
candidateInfos{end+1} = []; %#ok<AGROW>

lastErr = '';
for c = 1:numel(candidateInfos)
    devInfo = candidateInfos{c};
    if isempty(devInfo)
        devIndex = [];
        devName = '<default output device>';
        devRate = [];
        devOutCh = max(1, prefs.audio.channels);
    else
        devIndex = devInfo.DeviceIndex;
        devName = devInfo.DeviceName;
        devRate = devInfo.DefaultSampleRate;
        devOutCh = devInfo.NrOutputChannels;
    end

    chCandidates = unique([prefs.audio.channels 2 1], 'stable');
    if isfield(prefs.audio, 'allowChannelFallback') && ~prefs.audio.allowChannelFallback
        chCandidates = prefs.audio.channels;
    else
        chCandidates = unique([prefs.audio.channels min(max(1, devOutCh), 2) 2 1], 'stable');
    end

    fsCandidates = local_fs_candidates(prefs.audio.sampleRate, devRate, prefs.audio);
    latCandidates = local_lat_candidates(prefs.audio.latencyClass, prefs.audio);

    for lat = latCandidates
        for ch = chCandidates
            for r = 1:numel(fsCandidates)
                fs = fsCandidates{r};
                try
                    pah = PsychPortAudio('Open', devIndex, 1, lat, fs, ch);
                    status = PsychPortAudio('GetStatus', pah);
                    actualInfo = local_lookup_device(allDevs, status.OutDeviceIndex);

                    info.DeviceIndex = actualInfo.DeviceIndex;
                    info.DeviceName = actualInfo.DeviceName;
                    info.HostAudioAPIName = actualInfo.HostAudioAPIName;
                    info.DefaultSampleRate = actualInfo.DefaultSampleRate;
                    info.NrOutputChannels = actualInfo.NrOutputChannels;

                    prefs.audio.device = status.OutDeviceIndex;
                    prefs.audio.sampleRate = status.SampleRate;
                    prefs.audio.channels = ch;
                    prefs.audio.actualLatencyClass = lat;

                    fprintf('[Audio] Opened PTB device %d: %s | API=%s | Fs=%.0f | channels=%d | latencyClass=%d\n', ...
                        info.DeviceIndex, info.DeviceName, info.HostAudioAPIName, prefs.audio.sampleRate, prefs.audio.channels, lat);
                    return;
                catch ME
                    lastErr = sprintf('device=%s, fs=%s, ch=%d, latencyClass=%d -> %s', ...
                        devName, local_val_to_str(fs), ch, lat, ME.message);
                end
            end
        end
    end
end

fprintf('\n[PTB audio output devices available when open failed]\n');
for i = 1:numel(outDevs)
    fprintf('  DeviceIndex=%d | Out=%d | DefaultRate=%g | API=%s | %s\n', ...
        outDevs(i).DeviceIndex, outDevs(i).NrOutputChannels, outDevs(i).DefaultSampleRate, ...
        outDevs(i).HostAudioAPIName, outDevs(i).DeviceName);
end
fprintf('\n');

error(['Could not open any PsychPortAudio playback device. Last failure: %s\n' ...
       'This is usually a Windows output-device issue (sample rate / channels / exclusive mode), not a wav-file path issue.\n' ...
       'Use PsychPortAudio(''GetDevices'') to inspect PTB output devices; MATLAB audiodevinfo does not give PTB device indices.'], lastErr);
end

function candidates = local_fs_candidates(requestedFs, devRate, audioPrefs)
if nargin < 3
    audioPrefs = struct();
end
vals = {};
vals{end+1} = requestedFs; 
if isfield(audioPrefs, 'forceDeviceDefaultRate') && audioPrefs.forceDeviceDefaultRate
    vals{end+1} = devRate; 
end
vals{end+1} = []; 

candidates = {};
for i = 1:numel(vals)
    v = vals{i};
    if isempty(v)
        if ~local_contains_empty(candidates)
            candidates{end+1} = []; %#ok<AGROW>
        end
    elseif isnumeric(v) && isscalar(v) && isfinite(v)
        if ~local_contains_numeric(candidates, v)
            candidates{end+1} = v; %#ok<AGROW>
        end
    end
end

if isempty(candidates)
    candidates = {[]};
end
end

function candidates = local_lat_candidates(requestedLat, audioPrefs)
candidates = requestedLat;
if ~(isfield(audioPrefs, 'fallbackToLatencyClass0') && ~audioPrefs.fallbackToLatencyClass0)
    candidates = unique([requestedLat 0], 'stable');
end
end

function tf = local_contains_empty(candidates)
tf = false;
for i = 1:numel(candidates)
    if isempty(candidates{i})
        tf = true;
        return;
    end
end
end

function tf = local_contains_numeric(candidates, v)
tf = false;
for i = 1:numel(candidates)
    if isnumeric(candidates{i}) && isscalar(candidates{i}) && isequal(candidates{i}, v)
        tf = true;
        return;
    end
end
end

function dev = local_lookup_device(allDevs, outIdx)
idx = find(arrayfun(@(d) isequal(d.DeviceIndex, outIdx), allDevs), 1, 'first');
if isempty(idx)
    dev = struct('DeviceIndex', outIdx, 'DeviceName', '<unknown>', 'HostAudioAPIName', '<unknown>', ...
                 'DefaultSampleRate', NaN, 'NrOutputChannels', NaN);
else
    dev = allDevs(idx);
end
end

function s = local_rc_to_str(rc)
if isnumeric(rc)
    s = num2str(rc);
elseif isstring(rc)
    s = char(rc);
elseif ischar(rc)
    s = rc;
else
    s = '<unknown>';
end
end

function s = local_val_to_str(v)
if isempty(v)
    s = '[]';
elseif isnumeric(v) && isscalar(v)
    s = num2str(v);
else
    s = '<value>';
end
end
