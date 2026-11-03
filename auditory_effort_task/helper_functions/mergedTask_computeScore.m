function S = mergedTask_computeScore(prefs, locAbsErrDeg, predAbsErrDeg)
% mergedTask_computeScore
% -------------------------------------------------------------------------
% Points for the localization and prediction reports. Used by the task (per trial, and for the
% score screen after each subblock) and meant to be called by the analysis too, so the numbers
% can never disagree.
%
%   S = mergedTask_computeScore(prefs, locAbsErrDeg, predAbsErrDeg)
%
%   locAbsErrDeg   |report - played sound| per trial, degrees (NaN = not scored: failed squeeze)
%   predAbsErrDeg  |prediction - next sound| per trial, degrees (NaN = no prediction, e.g. last trial)
%
% Per report, raw points = exp(-err^2 / (2 sigma^2)), sigma = prefs.points.sigmaDeg (default 15 deg,
% the task's own sound noise):
%     err:    0     5     10    18    25    36 deg
%     points: 1.00  0.95  0.80  0.49  0.25  0.06        (18 deg = edge of the feedback zone = half)
%
% Score (0..100) = mean raw points over the scored trials, mapped so that random clicking = 50 and
% perfect = 100:
%     score = 50 + 50 * (raw - chance) / (1 - chance)    raw >= chance
%     score = 50 * raw / chance                           raw <  chance
% chance = expected raw points of a uniformly random click against a uniformly random sound over
% prefs.task.frontSoundDeg, computed exactly on the 181 x 181 grid (0.194 at sigma = 15). It is the
% same constant for every subject and subblock (the sounds actually played move it by < 1 point).
%
% Reference values (sub001, session 1): localization 80 / 100, prediction 67 / 100; always clicking
% the center 45; predicting the true hive location on every trial 77 (the sound noise caps it).
%
% Output S:
%   .pointsLoc, .pointsPred   raw points per input element (NaN where the input was NaN)
%   .nLoc, .nPred             number of scored reports
%   .rawLoc, .rawPred         mean raw points (NaN when nothing was scored)
%   .chanceRaw, .sigmaDeg
%   .scoreLoc, .scorePred     0..100 (NaN when nothing was scored)
% -------------------------------------------------------------------------

if nargin < 2, locAbsErrDeg = []; end
if nargin < 3, predAbsErrDeg = []; end

sigmaDeg = 15;
if isfield(prefs, 'points') && isfield(prefs.points, 'sigmaDeg') && ~isempty(prefs.points.sigmaDeg)
    sigmaDeg = double(prefs.points.sigmaDeg);
elseif isfield(prefs, 'task') && isfield(prefs.task, 'sigma') && ~isempty(prefs.task.sigma)
    sigmaDeg = double(prefs.task.sigma);
end
sigmaDeg = max(sigmaDeg, 1e-6);

arcDeg = 90:1:270;
if isfield(prefs, 'task') && isfield(prefs.task, 'frontSoundDeg') && ~isempty(prefs.task.frontSoundDeg)
    arcDeg = double(prefs.task.frontSoundDeg(:)');
end

kernel = @(e) exp(-(double(e) .^ 2) ./ (2 * sigmaDeg ^ 2));

% Chance: uniform random click vs uniform random sound, exact on the grid of integer angles.
d = abs(arcDeg(:) - arcDeg(:)');
k = kernel(d);
chanceRaw = mean(k(:));

S = struct();
S.sigmaDeg  = sigmaDeg;
S.chanceRaw = chanceRaw;

[S.pointsLoc,  S.nLoc,  S.rawLoc,  S.scoreLoc]  = local_score(locAbsErrDeg,  kernel, chanceRaw);
[S.pointsPred, S.nPred, S.rawPred, S.scorePred] = local_score(predAbsErrDeg, kernel, chanceRaw);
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
