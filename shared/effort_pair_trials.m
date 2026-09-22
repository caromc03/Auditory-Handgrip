function [P, T] = effort_pair_trials(data, opts)
% effort_pair_trials  MAIN-trial selection + (prediction on sound i-1) -> (percept on sound i) pairs.
%
%   [P, T] = effort_pair_trials(data)          data = merged struct from merge_sessions
%   [P, T] = effort_pair_trials(data, opts)    opts.requireSingleSound (default true): keep trials
%                                              whose gate played the sound once (nSoundsPlayed <= 1)
%
% T : the analysed MAIN trials (successful, sound played, finite report), sorted by
%     sessionNum -> globalSubblockIndex -> plannedSoundTrialIndex.
% P : one row per CONSECUTIVE pair of delivered sounds inside a subblock: the prediction made after
%     sound i-1 (prev) and the perceptual report on sound i (cur). Pairs are only formed when
%       - prev and cur are in the same session and the same (unique) subblock,
%       - cur.plannedSoundTrialIndex == prev.plannedSoundTrialIndex + 1  (no excluded trial between),
%       - a prediction was asked and answered after prev.
%     Errors use the task convention (true - response, wrapped to [-180, 180)):
%       predictionError = prev.predictionTargetAngleDeg - prev.predictedNextDeg
%       perceptualError = cur.soundAngleDeg - cur.perceptualReportDeg
%     isSurprise = cur.hazardTrue (changepoint / oddball event on the perceived sound).
%
% Needs the merged file's unique globalSubblockIndex (merge_sessions v2); with per-run indices the
% two sessions would be mixed.

if nargin < 2, opts = struct(); end
if ~isfield(opts, 'requireSingleSound'), opts.requireSingleSound = true; end

T = data.trials;
vn = T.Properties.VariableNames;
keep = true(height(T), 1);
if ismember('phase', vn),        keep = keep & strcmpi(cellstr(string(T.phase)), 'MAIN'); end
if ismember('success', vn),      keep = keep & logical(T.success); end
if ismember('soundPlayed', vn),  keep = keep & logical(T.soundPlayed); end
if opts.requireSingleSound && ismember('nSoundsPlayed', vn)
    keep = keep & (double(T.nSoundsPlayed) <= 1);
end
keep = keep & isfinite(double(T.soundAngleDeg)) & isfinite(double(T.perceptualReportDeg));
T = T(keep, :);

if ~ismember('sessionNum', vn)
    T.sessionNum = ones(height(T), 1);
end
assert(ismember('globalSubblockIndex', vn), 'effort_pair_trials: data.trials needs globalSubblockIndex.');
assert(ismember('plannedSoundTrialIndex', vn), 'effort_pair_trials: data.trials needs plannedSoundTrialIndex.');
if isfield(data, 'mergeVersion') && data.mergeVersion < 2
    warning('effort_pair_trials:merge', 'Merged file is v%d: globalSubblockIndex may not be unique across sessions. Re-run merge_sessions.', data.mergeVersion);
end

[~, ord] = sortrows([double(T.sessionNum), double(T.globalSubblockIndex), double(T.plannedSoundTrialIndex)]);
T = T(ord, :);

n = height(T);
sess = double(T.sessionNum);
blk  = double(T.globalSubblockIndex);
tix  = double(T.plannedSoundTrialIndex);
predAsked = true(n, 1);
if ismember('predictionAsked', vn), predAsked = logical(T.predictionAsked); end
predNext  = double(T.predictedNextDeg);
predTarg  = double(T.predictionTargetAngleDeg);
snd       = double(T.soundAngleDeg);
rep       = double(T.perceptualReportDeg);
haz       = local_hazard(T.hazardTrue);

ok = false(n, 1);
for i = 2:n
    ok(i) = sess(i) == sess(i-1) && blk(i) == blk(i-1) && tix(i) == tix(i-1) + 1 && ...
            predAsked(i-1) && isfinite(predNext(i-1)) && isfinite(predTarg(i-1));
end
cur  = find(ok);
prev = cur - 1;

predErr = local_wrap(predTarg(prev) - predNext(prev));
percErr = local_wrap(snd(cur) - rep(cur));

P = table(upper(string(T.subblockType(cur))), upper(string(T.effortType(cur))), sess(cur), blk(cur), tix(cur), ...
          haz(cur), predErr, percErr, snd(cur), rep(cur), predNext(prev), ...
          'VariableNames', {'subblockType', 'effortType', 'sessionNum', 'globalSubblockIndex', 'soundTrialIndex', ...
                            'isSurprise', 'predictionError', 'perceptualError', 'soundAngleDeg', 'perceptualReportDeg', 'predictedDeg'});
end

function h = local_hazard(x)
if isnumeric(x) || islogical(x)
    h = double(x) == 1;
else
    s = upper(string(x));
    h = (s == "1") | (s == "TRUE");
end
h = logical(h(:));
end

function d = local_wrap(d)
d = mod(d + 180, 360) - 180;
end
