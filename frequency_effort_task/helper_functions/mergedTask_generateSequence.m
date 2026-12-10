function seq = mergedTask_generateSequence(subblockType, nTrials, prefs, fixedKeyIdxList)
% mergedTask_generateSequence  (pitch version)
% Generates the sequence of notes for one subblock on the key grid of prefs.pitch. Same skeleton as
% the localization version (floor / cap on the run length between events, compensated coin so the
% realized event rate centres on prefs.task.hazardRate, quality check with retries), new rules below.
%
% UNITS. keyIdx = integer key index 1..nKeys over the RESPONSE keyboard (1 = lowest key, -2 semitones
% with the defaults). semi = semitone coordinate of a key (0 = prefs.pitch.fLoHz). Notes are only ever
% drawn from the PRESENTED keys prefs.pitch.stimKeyIdx (semi 0..24); the outer response keys exist for
% answers only. Every parameter below is in semitones; the sequence is returned in both units (and Hz).
%
% GENERATIVE RULES (prefs.task.*; the analysis model must use the same ones)
%   latentRangeSemi  [lo hi]  the latent mean Mu lives on the presented keys with lo <= semi <= hi in BOTH
%                             conditions (default [4 20]: the central 16 semitones of the presented range)
%   minJumpSemi               CHANGEPOINT: minimum |new mean - old mean| at a changepoint
%   sigmaNoiseSemi            CHANGEPOINT: SD of the notes around the mean
%   sigmaWalkSemi             ODDBALL: SD of one random-walk step of the mean
%   minStraySemi              ODDBALL: minimum |stray note - mean| at an oddball
%
% CHANGEPOINT
%   Mu(1) ~ uniform over the latent keys.
%   On a changepoint trial: Mu(t) ~ uniform over the latent keys at least minJumpSemi from Mu(t-1).
%   Otherwise Mu(t) = Mu(t-1).
%   Note X(t) ~ discrete Gaussian over the PRESENTED keys: P(k) proportional to exp(-(semi_k - Mu(t))^2 / (2 sigmaNoise^2)),
%   normalised over the presented range (truncated at 0 and 24 and rescaled). Every trial, events included.
% ODDBALL
%   Mu(1) ~ uniform over the latent keys; X(1) = Mu(1).
%   Ordinary trial: Mu(t) = reflect(snap(Mu(t-1) + sigmaWalk * randn)), snap = nearest key, reflect =
%                   mirror back into the latent range at its two ends; X(t) = Mu(t) (the note IS the mean).
%   Oddball trial:  Mu(t) = Mu(t-1) (the mean does not move); X(t) ~ uniform over the PRESENTED keys at
%                   least minStraySemi from Mu(t). The next trial steps on from Mu(t).
%   (Old table: generativeMeanDeg on an oddball trial was the stray itself. Here latentMeanSemi stays
%   the hidden mean and the stray is only in soundSemi; isOddball marks the trial.)
% RANDOM (practice blocks)
%   fixedKeyIdxList (from mergedTask_buildSchedule: stratified over the presented range, snapped to
%   keys, shuffled) in that order; without a list, uniform over the presented keys. latentMeanSemi =
%   the note itself.
%
% Output (column vectors, length nTrials): soundKeyIdx, soundSemi, soundHz, latentMeanSemi,
% latentMeanKeyIdx, hazardTrue (event on this trial), isChangePoint, isOddball, trialType
% ("Random" | "ChangePointModel" | "Initial" | "Step" | "Oddball"), isRandom; plus isFixedPitch
% (scalar) and seq.rules (the parameter values used).

if nargin < 4, fixedKeyIdxList = []; end

subblockType = upper(subblockType);
keysSemi = prefs.pitch.keysSemi(:)';
keysHz = prefs.pitch.keysHz(:)';
nKeys = numel(keysSemi);
stepSemi = prefs.pitch.stepSemi;
if isfield(prefs.pitch, 'stimKeyIdx') && ~isempty(prefs.pitch.stimKeyIdx)
    stimKeys = prefs.pitch.stimKeyIdx(:)';
else
    stimKeys = 1:nKeys;
end

haz = prefs.task.hazardRate;
sigmaNoise = local_seq_pref(prefs, 'sigmaNoiseSemi', 2);
sigmaWalk = local_seq_pref(prefs, 'sigmaWalkSemi', 2);
minJump = local_seq_pref(prefs, 'minJumpSemi', 4);
minStray = local_seq_pref(prefs, 'minStraySemi', 6);
latentRange = local_seq_pref(prefs, 'latentRangeSemi', [4 20]);

% Snap the range ends to keys so "within the range" is a set of keys; keep it inside the presented range.
latentRange = local_snap_semi(latentRange, keysSemi);
latentKeys = stimKeys(keysSemi(stimKeys) >= latentRange(1) - 1e-9 & keysSemi(stimKeys) <= latentRange(2) + 1e-9);
if isempty(latentKeys)
    error('mergedTask_generateSequence: latentRangeSemi [%g %g] contains no presented key.', latentRange);
end
stimSemi = keysSemi(stimKeys);

% Inter-event run-length bounds (number of non-event notes between consecutive events).
minRun = max(0, round(local_seq_pref(prefs, 'minSoundsBetweenEvents', 2)));
maxRun = max(minRun + 1, round(local_seq_pref(prefs, 'maxSoundsBetweenEvents', round(2 / haz))));
pFree = local_solve_free_hazard(haz, minRun, maxRun);

seq = struct();
seq.subblockType = subblockType;
seq.soundKeyIdx = nan(nTrials, 1);
seq.soundSemi = nan(nTrials, 1);
seq.soundHz = nan(nTrials, 1);
seq.latentMeanSemi = nan(nTrials, 1);
seq.latentMeanKeyIdx = nan(nTrials, 1);
seq.hazardTrue = false(nTrials, 1);
seq.isChangePoint = false(nTrials, 1);
seq.isOddball = false(nTrials, 1);
seq.trialType = strings(nTrials, 1);
seq.isRandom = false(nTrials, 1);
seq.isFixedPitch = false;
seq.rules = struct('stepSemi', stepSemi, 'nKeys', nKeys, 'fLoHz', prefs.pitch.fLoHz, ...
    'presentedSemi', [stimSemi(1) stimSemi(end)], 'hazardRate', haz, ...
    'sigmaNoiseSemi', sigmaNoise, 'sigmaWalkSemi', sigmaWalk, 'minJumpSemi', minJump, 'minStraySemi', minStray, ...
    'latentRangeSemi', latentRange, 'minSoundsBetweenEvents', minRun, 'maxSoundsBetweenEvents', maxRun, 'pFree', pFree);

switch subblockType
    case 'RANDOM'
        if ~isempty(fixedKeyIdxList)
            fixedKeyIdxList = round(fixedKeyIdxList(:));
            if numel(fixedKeyIdxList) ~= nTrials
                error('mergedTask_generateSequence: fixed key list has %d entries, nTrials is %d.', numel(fixedKeyIdxList), nTrials);
            end
            if any(~ismember(fixedKeyIdxList, stimKeys))
                error('mergedTask_generateSequence: fixed key list contains keys outside the presented range.');
            end
            K = fixedKeyIdxList;
            seq.isFixedPitch = true;
        else
            K = stimKeys(randi(numel(stimKeys), nTrials, 1))';
        end
        seq.soundKeyIdx = K;
        seq.latentMeanKeyIdx = K;
        seq.hazardTrue(:) = false;
        seq.trialType(:) = "Random";
        seq.isRandom(:) = true;

    case 'CHANGEPOINT'
        maxTries = 1000;
        for genTry = 1:maxTries
            MuK = nan(nTrials, 1);       % latent mean as key index
            K = nan(nTrials, 1);         % note as key index
            S = false(nTrials, 1);
            sinceEvent = 0;
            for t = 1:nTrials
                if t == 1
                    S(t) = false;
                elseif sinceEvent < minRun
                    S(t) = false;
                elseif sinceEvent >= maxRun
                    S(t) = true;
                else
                    S(t) = rand < pFree;
                end
                if t == 1
                    MuK(t) = latentKeys(randi(numel(latentKeys)));
                elseif S(t)
                    MuK(t) = local_draw_far_key(latentKeys, keysSemi, keysSemi(MuK(t - 1)), minJump);
                else
                    MuK(t) = MuK(t - 1);
                end
                K(t) = local_draw_discrete_gaussian(stimKeys, keysSemi, keysSemi(MuK(t)), sigmaNoise);
                if S(t) || t == 1
                    sinceEvent = 0;
                else
                    sinceEvent = sinceEvent + 1;
                end
            end
            seq.soundKeyIdx = K;
            seq.latentMeanKeyIdx = MuK;
            seq.hazardTrue = S;
            seq.isChangePoint = S;
            seq.trialType(:) = "ChangePointModel";
            seq.isRandom(:) = false;
            if local_check_criteria(seq, keysSemi, minJump, minStray, haz, prefs)
                break;
            end
            if genTry == maxTries
                warning('mergedTask_generateSequence: CHANGEPOINT quality criteria not met after %d attempts. Using last sequence.', maxTries);
            end
        end

    case 'ODDBALL'
        maxTries = 1000;
        for genTry = 1:maxTries
            MuK = nan(nTrials, 1);
            K = nan(nTrials, 1);
            S = false(nTrials, 1);
            trialType = strings(nTrials, 1);
            sinceEvent = 0;
            for t = 1:nTrials
                if t == 1
                    S(t) = false;
                elseif sinceEvent < minRun
                    S(t) = false;
                elseif sinceEvent >= maxRun
                    S(t) = true;
                else
                    S(t) = rand < pFree;
                end
                if t == 1
                    MuK(t) = latentKeys(randi(numel(latentKeys)));
                    K(t) = MuK(t);
                    trialType(t) = "Initial";
                elseif S(t)
                    MuK(t) = MuK(t - 1);                                    % the mean does not move on an oddball
                    K(t) = local_draw_far_key(stimKeys, keysSemi, keysSemi(MuK(t)), minStray);   % the stray note, anywhere in the presented range
                    trialType(t) = "Oddball";
                else
                    stepped = keysSemi(MuK(t - 1)) + sigmaWalk * randn;      % one step of the walk, in semitones
                    stepped = local_reflect(stepped, latentRange);
                    MuK(t) = local_nearest_key(keysSemi, stepped);
                    MuK(t) = min(max(MuK(t), latentKeys(1)), latentKeys(end));
                    K(t) = MuK(t);
                    trialType(t) = "Step";
                end
                if S(t) || t == 1
                    sinceEvent = 0;
                else
                    sinceEvent = sinceEvent + 1;
                end
            end
            seq.soundKeyIdx = K;
            seq.latentMeanKeyIdx = MuK;
            seq.hazardTrue = S;
            seq.isOddball = S;
            seq.trialType = trialType;
            seq.isRandom(:) = false;
            if local_check_criteria(seq, keysSemi, minJump, minStray, haz, prefs)
                break;
            end
            if genTry == maxTries
                warning('mergedTask_generateSequence: ODDBALL quality criteria not met after %d attempts. Using last sequence.', maxTries);
            end
        end

    otherwise
        error('Unknown subblock type: %s', subblockType);
end

seq.soundSemi = keysSemi(seq.soundKeyIdx)';
seq.soundHz = keysHz(seq.soundKeyIdx)';
seq.latentMeanSemi = keysSemi(seq.latentMeanKeyIdx)';
end

%% ---------------------------------------------------------------------------------------------
function k = local_draw_discrete_gaussian(candidateKeys, keysSemi, muSemi, sigma)
% One key drawn from P(k) proportional to exp(-(semi_k - mu)^2 / (2 sigma^2)), normalised over candidateKeys.
w = exp(-0.5 * ((keysSemi(candidateKeys) - muSemi) / sigma) .^ 2);
w = w / sum(w);
c = cumsum(w);
i = find(rand <= c, 1, 'first');
if isempty(i)
    i = numel(candidateKeys);
end
k = candidateKeys(i);
end

function k = local_draw_far_key(candidateKeys, keysSemi, fromSemi, minDistSemi)
% Uniform draw from candidateKeys restricted to keys at least minDistSemi (semitones) from fromSemi.
far = candidateKeys(abs(keysSemi(candidateKeys) - fromSemi) >= minDistSemi - 1e-9);
if isempty(far)
    far = candidateKeys;   % cannot be honoured: fall back to the whole candidate set
end
k = far(randi(numel(far)));
end

function k = local_nearest_key(keysSemi, semi)
[~, k] = min(abs(keysSemi - semi));
end

function s = local_snap_semi(s, keysSemi)
for i = 1:numel(s)
    s(i) = keysSemi(local_nearest_key(keysSemi, s(i)));
end
end

function v = local_reflect(v, range)
% Mirror v back into [range(1) range(2)] (semitones).
lo = range(1);
hi = range(2);
for it = 1:20
    if v < lo
        v = 2 * lo - v;
    elseif v > hi
        v = 2 * hi - v;
    else
        break;
    end
end
v = min(max(v, lo), hi);
end

function ok = local_check_criteria(seq, keysSemi, minJump, minStray, haz, prefs)
% Event count within the tolerance band; every event at least the minimum size (changepoint: jump
% of the mean >= minJump; oddball: distance of the stray from the mean >= minStray).
nTrials = numel(seq.hazardTrue);
tol = local_seq_pref(prefs, 'eventCountTolerance', 0.05);
minCount = max(1, round((haz - tol) * nTrials));
maxCount = max(minCount + 1, round((haz + tol) * nTrials));
nEvents = sum(seq.hazardTrue);
if nEvents < minCount || nEvents > maxCount
    ok = false;
    return;
end
Mu = keysSemi(seq.latentMeanKeyIdx);
X = keysSemi(seq.soundKeyIdx);
S = seq.hazardTrue;
for t = 2:nTrials
    if S(t)
        if strcmp(seq.subblockType, 'CHANGEPOINT') && abs(Mu(t) - Mu(t - 1)) < minJump - 1e-9
            ok = false;
            return;
        end
        if strcmp(seq.subblockType, 'ODDBALL') && abs(X(t) - Mu(t)) < minStray - 1e-9
            ok = false;
            return;
        end
    end
end
ok = true;
end

function v = local_seq_pref(prefs, fieldName, defaultVal)
if isstruct(prefs) && isfield(prefs, 'task') && isfield(prefs.task, fieldName) && ~isempty(prefs.task.(fieldName))
    v = prefs.task.(fieldName);
else
    v = defaultVal;
end
end

function pFree = local_solve_free_hazard(targetRate, minRun, maxRun)
% Free-phase event probability so that the expected inter-event gap equals 1/targetRate under the
% floor (minRun forced non-events after each event) and cap (forced event at maxRun). Unchanged.
if targetRate <= 0
    pFree = 0;
    return;
end
if targetRate >= 1
    pFree = 1;
    return;
end
targetGap = 1 / targetRate;
if targetGap <= local_expected_gap(1, minRun, maxRun)
    pFree = 1;
    return;
end
if targetGap >= local_expected_gap(1e-9, minRun, maxRun)
    pFree = 0;
    return;
end
lo = 0;
hi = 1;
for it = 1:60
    mid = 0.5 * (lo + hi);
    if local_expected_gap(mid, minRun, maxRun) > targetGap
        lo = mid;
    else
        hi = mid;
    end
end
pFree = 0.5 * (lo + hi);
end

function g = local_expected_gap(p, minRun, maxRun)
q = 1 - p;
nFree = maxRun - minRun;
g = 0;
for j = 0:(nFree - 1)
    g = g + (minRun + 1 + j) * (q^j) * p;
end
g = g + (maxRun + 1) * (q^nFree);
end
