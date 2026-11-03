function mapping = mergedTask_checkSoundMapping(soundDir, prefs, anglesToCheck)
% mergedTask_checkSoundMapping
% Quick sanity check for the current task convention.
%
% Current internal convention, preserved from the uploaded working files:
%   internal 90  = displayed -90 = left  = wav az_-090
%   internal 180 = displayed   0 = front = wav az_+000
%   internal 270 = displayed +90 = right = wav az_+090
%
% Usage:
%   mapping = mergedTask_checkSoundMapping(prefs.subjPaths.Sounds, prefs)

if nargin < 3 || isempty(anglesToCheck)
    anglesToCheck = [90 120 150 180 210 240 270];
end

bank = mergedTask_loadSoundBank(soundDir, prefs);
mapping = table();

fprintf('\n=== Sound mapping sanity check ===\n');
fprintf('Internal  Display  Expected wav direction       File\n');
fprintf('--------  -------  -----------------------      -----------------------------\n');

for i = 1:numel(anglesToCheck)
    internalAngle = round(double(anglesToCheck(i)));
    displayAngle = internalAngle - 180;  % -90..+90 display convention

    key = num2str(internalAngle);
    if isKey(bank.angleToIndex, key)
        idx = bank.angleToIndex(key);
        fname = string(bank.entries(idx).name);
    else
        fname = "<missing>";
    end

    if displayAngle < 0
        expected = sprintf('left az_%+04d', displayAngle);
    elseif displayAngle > 0
        expected = sprintf('right az_%+04d', displayAngle);
    else
        expected = 'front az_+000';
    end

    fprintf('%8d  %+7d  %-23s      %s\n', internalAngle, displayAngle, expected, fname);

    mapping = [mapping; table(internalAngle, displayAngle, string(expected), fname, ...
        'VariableNames', {'internalAngle','displayAngle','expectedDirection','fileName'})]; %#ok<AGROW>
end
fprintf('==================================\n\n');
end
