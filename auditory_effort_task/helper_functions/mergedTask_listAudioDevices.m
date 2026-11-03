function devs = mergedTask_listAudioDevices()
% mergedTask_listAudioDevices
% Print PsychPortAudio playback-capable devices.
InitializePsychSound(0);
devs = PsychPortAudio('GetDevices');
for i = 1:numel(devs)
    if isfield(devs(i), 'NrOutputChannels') && devs(i).NrOutputChannels > 0
        fprintf('%3d | Out=%d | Fs=%.0f | API=%s | %s\n', ...
            devs(i).DeviceIndex, devs(i).NrOutputChannels, devs(i).DefaultSampleRate, ...
            devs(i).HostAudioAPIName, devs(i).DeviceName);
    end
end
end
