function stats = mergedTask_probeBiopacRate(prefs, durationSec)
% mergedTask_probeBiopacRate
% Simple read-only BIOPAC benchmark with no screen drawing.
%
% Usage:
%   prefs = auditoryTaskprefs(paths, HRTF, subjectID);
%   stats = mergedTask_probeBiopacRate(prefs, 5);
%
% This helps separate BIOPAC read speed from task/screen overhead.

if nargin < 2 || isempty(durationSec)
    durationSec = 5;
end
if ~isfield(prefs,'biopacLib') || ~isfield(prefs,'biopacSampleMs')
    error('prefs must contain biopacLib and biopacSampleMs.');
end
if ~libisloaded(prefs.biopacLib)
    error('BIOPAC library %s is not loaded. Run SetupBiopac / StartAcquisition first.', prefs.biopacLib);
end

fprintf('\n=== BIOPAC read-only benchmark ===\n');
fprintf('Duration: %.2f s\n', durationSec);
fprintf('Requested read interval from prefs.biopacSampleMs: %.3f s (%.1f Hz target)\n', ...
    prefs.biopacSampleMs/1000, 1000/prefs.biopacSampleMs);

readInterval = prefs.biopacSampleMs / 1000;
maxSamples = max(10, ceil(durationSec / max(readInterval, 1e-4)) * 3);
tAbs = nan(maxSamples,1);
v = nan(maxSamples,1);

n = 0;
t0 = GetSecs();
nextRead = t0;
while (GetSecs() - t0) < durationSec && n < maxSamples
    nowT = GetSecs();
    if nowT >= nextRead
        n = n + 1;
        tBefore = GetSecs();
        v(n) = mergedTask_readEffortVolt(prefs);
        tAbs(n) = GetSecs(); %#ok<AGROW>

        if isfield(prefs, 'biopacFixedCadence') && prefs.biopacFixedCadence
            nextRead = nextRead + readInterval;
            while nextRead <= tAbs(n)
                nextRead = nextRead + readInterval;
            end
        else
            nextRead = tAbs(n) + readInterval;
        end
    else
        WaitSecs('YieldSecs', min(0.001, max(0, nextRead - nowT)));
    end
end

tAbs = tAbs(1:n);
v = v(1:n);
dt = diff(tAbs);
dt = dt(isfinite(dt) & dt > 0 & dt < 0.5);

stats = struct();
stats.nSamples = n;
stats.tAbs = tAbs;
stats.v = v;
stats.medianDt = median(dt,'omitnan');
stats.meanDt = mean(dt,'omitnan');
stats.medianHz = 1 / stats.medianDt;
stats.meanHz = 1 / stats.meanDt;
stats.minDt = min(dt);
stats.maxDt = max(dt);

fprintf('Samples read: %d\n', n);
fprintf('Median dt: %.5f s (%.1f Hz)\n', stats.medianDt, stats.medianHz);
fprintf('Mean   dt: %.5f s (%.1f Hz)\n', stats.meanDt, stats.meanHz);
fprintf('Min dt: %.5f s | Max dt: %.5f s\n', stats.minDt, stats.maxDt);
fprintf('===============================\n\n');
end
