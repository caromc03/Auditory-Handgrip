function bank = mergedTask_loadSoundBank(soundDir, prefs)
% mergedTask_loadSoundBank
% Preload wav files and map FRONT azimuth angles only.
% Requested playback is restricted to 90..270 degrees.

bank = struct();
bank.entries = struct('name', {}, 'fullpath', {}, 'y', {}, 'candidates', {});
bank.requestedFrontAngles = 90:270;
bank.angleToIndex = containers.Map('KeyType', 'char', 'ValueType', 'double');
bank.availableFrontAngles = [];

if ~exist(soundDir, 'dir')
    error('Sound directory not found: %s', soundDir);
end

D = dir(fullfile(soundDir, '*.wav'));
if isempty(D)
    error('No wav files found in %s', soundDir);
end

targetFs = [];
if isfield(prefs, 'audio') && isfield(prefs.audio, 'sampleRate') && ~isempty(prefs.audio.sampleRate)
    targetFs = double(prefs.audio.sampleRate);
end

targetCh = 2;
if isfield(prefs, 'audio') && isfield(prefs.audio, 'channels') && ~isempty(prefs.audio.channels)
    targetCh = max(1, round(double(prefs.audio.channels)));
end

for i = 1:numel(D)
    fullpath = fullfile(D(i).folder, D(i).name);
    [y, fs] = audioread(fullpath);
    if isempty(targetFs)
        targetFs = double(fs);
    end
    y = double(y);
    y(~isfinite(y)) = 0;
    if abs(double(fs) - double(targetFs)) > 1e-9
        y = local_resample_audio(y, fs, targetFs, fullpath);
    end
    y = local_match_channels(y, targetCh);

    volumeScale = 1;
    if isfield(prefs, 'audio') && isfield(prefs.audio, 'volumeScale') && ~isempty(prefs.audio.volumeScale)
        volumeScale = double(prefs.audio.volumeScale);
    elseif isfield(prefs, 'task') && isfield(prefs.task, 'Volume') && ~isempty(prefs.task.Volume)
        volumeScale = double(prefs.task.Volume);
    end
    y = y .* volumeScale;
    y = max(min(y, 1), -1);

    bank.entries(i).name = D(i).name;
    bank.entries(i).fullpath = fullpath;
    bank.entries(i).y = y';
    bank.entries(i).candidates = local_parse_angle_candidates(D(i).name); 
end

for a = bank.requestedFrontAngles
    idx = local_find_best_index_for_angle(bank.entries, a);
    if ~isempty(idx)
        bank.angleToIndex(num2str(a)) = idx(1);
        bank.availableFrontAngles(end+1) = a;
    end
end
bank.availableFrontAngles = unique(bank.availableFrontAngles);

if isempty(bank.availableFrontAngles)
    error('No front-plane wav files could be mapped from %s.', soundDir);
end

missingAngles = setdiff(bank.requestedFrontAngles, bank.availableFrontAngles);
if ~isempty(missingAngles)
    fprintf('[SoundBank] Missing exact front-angle mappings for %d angles.\n', numel(missingAngles));
end
local_warn_if_edge_mapping_suspicious(bank);
fprintf('[SoundBank] Using front-plane playback only: %d mapped angles from 90..270 at %.0f Hz with %d channel(s).\n', ...
    numel(bank.availableFrontAngles), targetFs, targetCh);
end

function idx = local_find_best_index_for_angle(entries, desiredAngle)
idx = [];
for i = 1:numel(entries)
    if any(entries(i).candidates == desiredAngle)
        idx(end+1) = i; %#ok<AGROW>
    end
end
end

function candidates = local_parse_angle_candidates(filename)
% Supports filenames that encode either front-plane 90..270 angles directly
% or conventional azimuth values that need +180 remapping.
%
% IMPORTANT: If a filename already contains a direct front-plane angle
% (e.g. 90, 180, 270), we DO NOT also reinterpret that same number as a
% conventional azimuth to be remapped. Otherwise a file named with 90 could
% wrongly become a candidate for 270 (90 + 180), which is exactly the kind
% of edge mix-up we want to avoid.

azMatch = regexp(filename, 'az_([+-]\d+)', 'tokens', 'once');
if ~isempty(azMatch)
    azVal = str2double(azMatch{1});
    if ~isnan(azVal)
        mapped = mod(round(azVal) + 180, 360);
        if mapped >= 90 && mapped <= 270
            candidates = mapped;
            return;
        end
    end
end

numStrings = regexp(filename, '-?\d+', 'match');
directFront = [];
mappedFromConventional = [];

for i = 1:numel(numStrings)
    val = str2double(numStrings{i});
    if isnan(val)
        continue;
    end

    % Direct front-plane angle encoding.
    if val >= 90 && val <= 270
        directFront(end+1) = round(val); %#ok<AGROW>
    end

    % Conventional azimuth encoding mapped onto the task's 90..270 scheme.
    if val >= -180 && val <= 180
        mapped = mod(round(val) + 180, 360);
        if mapped >= 90 && mapped <= 270
            mappedFromConventional(end+1) = mapped; %#ok<AGROW>
        end
    end
end

% Legacy parser from earlier task versions.
try
    if numel(filename) >= 19
        legacyVal = str2double(filename(10:end-9));
        if ~isnan(legacyVal)
            if legacyVal >= 90 && legacyVal <= 270
                directFront(end+1) = round(legacyVal); %#ok<AGROW>
            else
                mapped = mod(round(legacyVal) + 180, 360);
                if mapped >= 90 && mapped <= 270
                    mappedFromConventional(end+1) = mapped; %#ok<AGROW>
                end
            end
        end
    end
catch
end

directFront = unique(directFront);
mappedFromConventional = unique(mappedFromConventional);

if ~isempty(directFront)
    candidates = directFront;
else
    candidates = mappedFromConventional;
end
end

function local_warn_if_edge_mapping_suspicious(bank)
checkAngles = [90 270];
for a = checkAngles
    key = num2str(a);
    if isKey(bank.angleToIndex, key)
        idx = bank.angleToIndex(key);
        fprintf('[SoundBank] %3d deg -> %s\n', a, bank.entries(idx).name);
    end
end
if isKey(bank.angleToIndex, '90') && isKey(bank.angleToIndex, '270')
    i90 = bank.angleToIndex('90');
    i270 = bank.angleToIndex('270');
    if i90 == i270
        warning('90 and 270 map to the same wav file (%s). Check filenames in the sound folder.', bank.entries(i90).name);
    end
end
end

function y = local_match_channels(y, targetCh)
if size(y, 2) == targetCh
    return;
end

if targetCh == 1
    if size(y, 2) > 1
        y = mean(y, 2);
    end
    return;
end

if size(y, 2) == 1 && targetCh >= 2
    y = repmat(y, 1, targetCh);
    return;
end

if size(y, 2) > targetCh
    y = y(:, 1:targetCh);
    return;
end

if size(y, 2) < targetCh
    pad = repmat(y(:, end), 1, targetCh - size(y, 2));
    y = [y pad];
end
end

function yOut = local_resample_audio(yIn, fsIn, fsOut, fullpath)
% Linear resampling without Signal Processing Toolbox.
% This is intentionally simple and compatible with MATLAB 2019b/2020.
if abs(double(fsIn) - double(fsOut)) <= 1e-9 || isempty(yIn)
    yOut = yIn;
    return;
end

nIn = size(yIn, 1);
if nIn < 2
    yOut = yIn;
    return;
end

fprintf('[SoundBank] Converting %s: %.0f Hz -> %.0f Hz using interp1.\n', fullpath, fsIn, fsOut);

nOut = max(1, round(nIn * double(fsOut) / double(fsIn)));
tIn = (0:nIn-1)' ./ double(fsIn);
tOut = (0:nOut-1)' ./ double(fsOut);
tOut(tOut > tIn(end)) = tIn(end);

yOut = interp1(tIn, double(yIn), tOut, 'linear');
yOut(~isfinite(yOut)) = 0;
end
