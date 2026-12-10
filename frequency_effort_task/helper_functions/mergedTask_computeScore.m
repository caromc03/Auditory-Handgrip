function S = mergedTask_computeScore(prefs, repAbsErrSemi, predAbsErrSemi)
% mergedTask_computeScore
% -------------------------------------------------------------------------
% Points for the reproduction ("find the note") and prediction reports. Used by the task (per trial,
% and for the score screen after each subblock) and meant to be called by the analysis too, so the
% numbers can never disagree.
%
%   S = mergedTask_computeScore(prefs, repAbsErrSemi, predAbsErrSemi)
%
%   repAbsErrSemi   |report - played note| per trial, semitones (NaN = not scored: failed squeeze)
%   predAbsErrSemi  |prediction - next note| per trial, semitones (NaN = no prediction, e.g. last trial)
%
% Per report, raw points = exp(-err^2 / (2 sigma^2)), sigma = prefs.points.sigmaSemi (default 2, the
% task's own note spread):
%     err:    0     0.5   1     2     3     4   semitones
%     points: 1.00  0.97  0.88  0.61  0.32  0.14          (2 semitones = edge of the "Good job!" zone)
%
% Score (0..100) = mean raw points over the scored trials, mapped so that random clicking = 50 and
% perfect = 100:
%     score = 50 + 50 * (raw - chance) / (1 - chance)    raw >= chance
%     score = 50 * raw / chance                           raw <  chance
% chance = expected raw points of a uniformly random click on the RESPONSE keyboard against a
% uniformly random note on the PRESENTED keys, computed exactly on the key grid (0.164 with the
% defaults). It is the same constant for every subject and subblock.
%
% Output S:
%   .pointsRep, .pointsPred   raw points per input element (NaN where the input was NaN)
%   .nRep, .nPred             number of scored reports
%   .rawRep, .rawPred         mean raw points (NaN when nothing was scored)
%   .chanceRaw, .sigmaSemi
%   .scoreRep, .scorePred     0..100 (NaN when nothing was scored)
% -------------------------------------------------------------------------

if nargin < 2, repAbsErrSemi = []; end
if nargin < 3, predAbsErrSemi = []; end

sigmaSemi = 2;
if isfield(prefs, 'points') && isfield(prefs.points, 'sigmaSemi') && ~isempty(prefs.points.sigmaSemi)
    sigmaSemi = double(prefs.points.sigmaSemi);
elseif isfield(prefs, 'task') && isfield(prefs.task, 'sigmaNoiseSemi') && ~isempty(prefs.task.sigmaNoiseSemi)
    sigmaSemi = double(prefs.task.sigmaNoiseSemi);
end
sigmaSemi = max(sigmaSemi, 1e-6);

% Key grids: responses anywhere on the keyboard, notes only on the presented keys.
respSemi = 0:0.5:24;
stimSemi = respSemi;
if isfield(prefs, 'pitch') && isfield(prefs.pitch, 'keysSemi') && ~isempty(prefs.pitch.keysSemi)
    respSemi = double(prefs.pitch.keysSemi(:)');
    stimSemi = respSemi;
    if isfield(prefs.pitch, 'stimKeyIdx') && ~isempty(prefs.pitch.stimKeyIdx)
        stimSemi = respSemi(prefs.pitch.stimKeyIdx);
    end
end

kernel = @(e) exp(-(double(e) .^ 2) ./ (2 * sigmaSemi ^ 2));

% Chance: uniform random click vs uniform random note, exact on the grids.
d = abs(respSemi(:) - stimSemi(:)');
k = kernel(d);
chanceRaw = mean(k(:));

S = struct();
S.sigmaSemi = sigmaSemi;
S.chanceRaw = chanceRaw;

[S.pointsRep,  S.nRep,  S.rawRep,  S.scoreRep]  = local_score(repAbsErrSemi,  kernel, chanceRaw);
[S.pointsPred, S.nPred, S.rawPred, S.scorePred] = local_score(predAbsErrSemi, kernel, chanceRaw);
end


function [pts, n, raw, score] = local_score(absErr, kernel, chanceRaw)
absErr = double(absErr);
pts = nan(size(absErr));
ok = isfinite(absErr);
pts(ok) = kernel(abs(absErr(ok)));
n = sum(ok);
if n == 0
    raw = NaN; score = NaN;
    return;
end
raw = mean(pts(ok));
if raw >= chanceRaw
    score = 50 + 50 * (raw - chanceRaw) / (1 - chanceRaw);
else
    score = 50 * raw / chanceRaw;
end
score = min(100, max(0, score));
end
