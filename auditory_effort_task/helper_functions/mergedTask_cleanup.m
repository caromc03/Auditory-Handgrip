function cleanupInfo = mergedTask_cleanup(devices, prefs, window)
% mergedTask_cleanup
cleanupInfo = struct();
cleanupInfo.edfReceived = false;
cleanupInfo.edfPath = '';

%% EyeLink
if isfield(devices, 'useEL') && devices.useEL
    try, Eyelink('StopRecording'); catch, end
    try, Eyelink('SetOfflineMode'); catch, end
    try, Eyelink('WaitForModeReady', 500); catch, end
    try
        if ~isempty(devices.edfFile)
            Eyelink('CloseFile');
        end
    catch
    end

    if isfield(prefs, 'eyelinkReceiveFile') && prefs.eyelinkReceiveFile && ~isempty(devices.edfFile)
        try
            % Destination set at init (paths.eyelinkDataDir); fall back to pwd/eyelinkData.
            if isfield(devices, 'edfOutDir') && ~isempty(devices.edfOutDir)
                outDir = devices.edfOutDir;
            else
                outDir = fullfile(pwd, 'eyelinkData');
            end
            if ~exist(outDir, 'dir')
                mkdir(outDir);
            end
            % Receive to temp path using the short tracker filename
            tempEdfPath = fullfile(outDir, devices.edfFile);
            status = Eyelink('ReceiveFile', devices.edfFile, tempEdfPath); %#ok<NASGU>
            % Rename to full descriptive name if available
            if isfield(prefs, 'edfFullName') && ~isempty(prefs.edfFullName)
                finalEdfPath = fullfile(outDir, prefs.edfFullName);
            else
                finalEdfPath = tempEdfPath;
            end
            if exist(tempEdfPath, 'file') && ~strcmp(tempEdfPath, finalEdfPath)
                movefile(tempEdfPath, finalEdfPath);
            end
            if exist(finalEdfPath, 'file')
                cleanupInfo.edfReceived = true;
                cleanupInfo.edfPath = finalEdfPath;
            end
        catch ME
            fprintf('[Cleanup warning] EyeLink ReceiveFile failed: %s\n', ME.message);
        end
    end

    try, Eyelink('Shutdown'); catch, end
end

%% Audio
if isfield(devices, 'pah') && ~isempty(devices.pah)
    try
        PsychPortAudio('Close', devices.pah);
    catch ME
        fprintf('[Cleanup warning] Audio close failed: %s\n', ME.message);
    end
end

%% BIOPAC
if prefs.useHandgrip && prefs.biopacStopOnCleanup && libisloaded(prefs.biopacLib)
    try, calllib(prefs.biopacLib, 'stopAcquisition'); catch, end
    try, calllib(prefs.biopacLib, 'disconnectMPDev'); catch, end
    try, unloadlibrary(prefs.biopacLib); catch, end
end

%% Screen / keyboard
try
    if ~isempty(window) && isfield(window, 'onScreen') && ~isempty(window.onScreen)
        Screen('CloseAll');
    end
catch ME
    fprintf('[Cleanup warning] Screen close failed: %s\n', ME.message);
end
try
    ShowCursor;
catch
end
try
    ListenChar(0);
catch
end

if exist('loadLinearGammaTable', 'file') == 2
    try
        loadLinearGammaTable;
    catch
    end
end
end
