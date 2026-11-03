function seq = mergedTask_generateSequence(subblockType, nTrials, prefs)
% mergedTask_generateSequence
% Preserves the original auditory generation logic but removes dependence
% on fixed block numbers.
%
% Minimum event size (prefs.task.minEventAngleDist): at every changepoint / oddball the new latent
% mean is drawn only from locations at least that far from the current mean, so every event moves
% the mean by a detectable amount. (Before 2026-09-29 the minimum was only checked on the sound
% angles, which carry +/- sigma of noise: two sounds could differ by 15 deg while the mean moved
% 1 deg, and 4 of sub001's 24 changepoints were like that.)

subblockType = upper(subblockType);
frontSoundDeg = prefs.task.frontSoundDeg(:)';
haz = prefs.task.hazardRate;
sigma_x = prefs.task.sigma;
minDist = local_seq_pref(prefs, 'minEventAngleDist', 15);   % min |new mean - old mean| at an event (deg)

% Inter-event run-length bounds (number of non-event sounds between consecutive events).
minRun = max(0, round(local_seq_pref(prefs, 'minSoundsBetweenEvents', 2)));
maxRun = max(minRun + 1, round(local_seq_pref(prefs, 'maxSoundsBetweenEvents', round(2 / haz))));

% The floor injects minRun guaranteed non-event sounds after every event, which would dilute the
% event rate below haz; the cap trims long runs, nudging it back up. Solve for the free-phase coin
% probability pFree so the EXPECTED inter-event gap = 1/haz, i.e. the realized event rate centers on
% haz regardless of how minRun/maxRun are tuned. hazardRate stays the labelled/target rate; only this
% internal coin changes (used in the free phase of the CHANGEPOINT and ODDBALL loops below).
pFree = local_solve_free_hazard(haz, minRun, maxRun);

seq = struct();
seq.subblockType = subblockType;
seq.soundAnglesDeg = nan(nTrials, 1);
seq.generativeMeanDeg = nan(nTrials, 1);
seq.hazardTrue = false(nTrials, 1);
seq.trialType = strings(nTrials, 1);
seq.isRandom = false(nTrials, 1);

switch subblockType
    case 'RANDOM'
        idx = randi(numel(frontSoundDeg), nTrials, 1);
        seq.soundAnglesDeg = frontSoundDeg(idx(:));
        seq.generativeMeanDeg = seq.soundAnglesDeg;
        seq.hazardTrue(:) = false;
        seq.trialType(:) = "Random";
        seq.isRandom(:) = true;

    case 'CHANGEPOINT'
        maxTries = 1000;
        for genTry = 1:maxTries
            Mu = nan(nTrials, 1);
            X = nan(nTrials, 1);
            S = false(nTrials, 1);
            sinceEvent = 0;   % non-event sounds since the last event (or sequence start)
            for t = 1:nTrials
                % Decide whether a changepoint fires, honoring the run-length bounds.
                if t == 1
                    S(t) = false;            % first trial is always the initial state
                elseif sinceEvent < minRun
                    S(t) = false;            % floor: too soon after the previous event
                elseif sinceEvent >= maxRun
                    S(t) = true;             % cap: force an event after a long event-free run
                else
                    S(t) = rand < pFree;     % free phase: compensated coin (centers rate on haz)
                end
                if t == 1
                    Mu(t) = frontSoundDeg(randi(numel(frontSoundDeg)));
                elseif S(t)
                    Mu(t) = local_draw_new_mean(frontSoundDeg, Mu(t - 1), minDist);   % jump >= minDist
                else
                    Mu(t) = Mu(t - 1);
                end
                X(t) = round(Mu(t) + sigma_x * randn);
                X(t) = local_reflect_front_azimuth(X(t));
                if S(t) || t == 1
                    sinceEvent = 0;          % reset run at events and at the initial state
                else
                    sinceEvent = sinceEvent + 1;
                end
            end
            seq.soundAnglesDeg = X;
            seq.generativeMeanDeg = Mu;
            seq.hazardTrue = S;
            seq.trialType(:) = "ChangePointModel";
            seq.isRandom(:) = false;
            if local_check_criteria(seq, prefs)
                break;
            end
            if genTry == maxTries
                warning('mergedTask_generateSequence: CHANGEPOINT quality criteria not met after %d attempts. Using last sequence.', maxTries);
            end
        end

    case 'ODDBALL'
        maxTries = 1000;
        for genTry = 1:maxTries
            Mu = nan(nTrials, 1);
            X = nan(nTrials, 1);
            S = false(nTrials, 1);
            trialType = strings(nTrials, 1);
            sinceEvent = 0;   % non-event sounds since the last oddball (or sequence start)
            for t = 1:nTrials
                % Decide whether an oddball fires, honoring the run-length bounds.
                if t == 1
                    S(t) = false;            % first trial is always the initial state
                elseif sinceEvent < minRun
                    S(t) = false;            % floor: too soon after the previous oddball
                elseif sinceEvent >= maxRun
                    S(t) = true;             % cap: force an oddball after a long event-free run
                else
                    S(t) = rand < pFree;     % free phase: compensated coin (centers rate on haz)
                end

                if t == 1
                    Mu(t) = frontSoundDeg(randi(numel(frontSoundDeg)));
                    X(t) = Mu(t);
                    trialType(t) = "Initial";
                elseif S(t)
                    Mu(t) = local_draw_new_mean(frontSoundDeg, Mu(t - 1), minDist);   % outlier >= minDist away
                    X(t) = Mu(t);
                    trialType(t) = "Oddball";
                else
                    Mu(t) = round(Mu(t - 1) + sigma_x * randn);
                    X(t) = Mu(t);
                    trialType(t) = "Step";
                end

                % Oddball is a single-trial outlier: the trial after an oddball reverts the
                % latent mean toward its pre-oddball value. With minSoundsBetweenEvents >= 1 the
                % floor already keeps S(t) false here; the reversion still applies.
                if t > 1 && S(t - 1)
                    S(t) = false;
                    if t == 2
                        baseMu = Mu(1);
                    else
                        baseMu = Mu(t - 2);
                    end
                    Mu(t) = round(baseMu + sigma_x * randn);
                    X(t) = Mu(t);
                    trialType(t) = "Step";
                end

                X(t) = local_reflect_front_azimuth(X(t));
                Mu(t) = local_reflect_front_azimuth(Mu(t));

                if S(t) || t == 1
                    sinceEvent = 0;          % reset run at oddballs and at the initial state
                else
                    sinceEvent = sinceEvent + 1;
                end
            end
            seq.soundAnglesDeg = X;
            seq.generativeMeanDeg = Mu;
            seq.hazardTrue = S;
            seq.trialType = trialType;
            seq.isRandom(:) = false;
            if local_check_criteria(seq, prefs)
                break;
            end
            if genTry == maxTries
                warning('mergedTask_generateSequence: ODDBALL quality criteria not met after %d attempts. Using last sequence.', maxTries);
            end
        end

    otherwise
        error('Unknown subblock type: %s', subblockType);
end
end

function mu = local_draw_new_mean(frontSoundDeg, prevMu, minDist)
% Uniform draw from the front range, restricted to locations at least minDist from the current mean.
candidates = frontSoundDeg(abs(frontSoundDeg - prevMu) >= minDist);
if isempty(candidates)
    candidates = frontSoundDeg;   % minDist larger than the range: cannot be honoured, fall back
end
mu = candidates(randi(numel(candidates)));
end

function out = local_reflect_front_azimuth(x)
out = round(x);
while out < 90 || out > 270
    if out < 90
        out = 90 + (90 - out);
    elseif out > 270
        out = 270 - (out - 270);
    end
end
end

function ok = local_check_criteria(seq, prefs)
% Check sequence quality criteria for CHANGEPOINT and ODDBALL sequences.
% Returns true if the sequence passes all criteria; false otherwise.
minDist  = local_seq_pref(prefs, 'minEventAngleDist', 15);
nTrials  = numel(seq.hazardTrue);
haz      = local_seq_pref_task(prefs, 'hazardRate', 0.15);
tol      = local_seq_pref_task(prefs, 'eventCountTolerance', 0.05);
minCount = max(1, round((haz - tol) * nTrials));
maxCount = max(minCount + 1, round((haz + tol) * nTrials));

nEvents = sum(seq.hazardTrue);
if nEvents < minCount || nEvents > maxCount
    ok = false;
    return;
end

% Event size is judged on the latent MEAN, not on the sounds: sounds carry +/- sigma of noise, so
% a sound-to-sound difference says nothing about whether the mean actually moved.
Mu = seq.generativeMeanDeg;
S  = seq.hazardTrue;
for t = 2:numel(Mu)
    if S(t) && abs(Mu(t) - Mu(t-1)) < minDist
        ok = false;
        return;
    end
end
ok = true;
end

function v = local_seq_pref(prefs, fieldName, defaultVal)
% Read prefs.task.<fieldName> with a safe fallback.
if isstruct(prefs) && isfield(prefs, 'task') && isfield(prefs.task, fieldName)
    v = prefs.task.(fieldName);
else
    v = defaultVal;
end
end

function v = local_seq_pref_task(prefs, fieldName, defaultVal)
% Read prefs.task.<fieldName> with a safe fallback (alias for readability).
if isstruct(prefs) && isfield(prefs, 'task') && isfield(prefs.task, fieldName)
    v = prefs.task.(fieldName);
else
    v = defaultVal;
end
end

function pFree = local_solve_free_hazard(targetRate, minRun, maxRun)
% Find the free-phase event probability so that the expected inter-event gap equals 1/targetRate
% under the floor (minRun forced non-events after each event) and cap (forced event at maxRun).
% For free-coin probability p (q = 1 - p), with free coins at sinceEvent = minRun..maxRun-1:
%   P(gap = minRun + 1 + j) = q^j * p,   j = 0..(maxRun-minRun-1)
%   P(gap = maxRun + 1)     = q^(maxRun-minRun)            (forced by the cap)
% E[gap] decreases monotonically in p, so bisect. hazardRate is unchanged; this only sets the coin.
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
    pFree = 1;            % even the highest rate cannot make the gap this short
    return;
end
if targetGap >= local_expected_gap(1e-9, minRun, maxRun)
    pFree = 0;            % even the lowest rate cannot make the gap this long
    return;
end
lo = 0;
hi = 1;
for it = 1:60
    mid = 0.5 * (lo + hi);
    if local_expected_gap(mid, minRun, maxRun) > targetGap
        lo = mid;         % gap too long -> need a larger p
    else
        hi = mid;         % gap too short -> need a smaller p
    end
end
pFree = 0.5 * (lo + hi);
end

function g = local_expected_gap(p, minRun, maxRun)
% Expected inter-event gap (in trials) under the floor/cap scheme for free-coin probability p.
q = 1 - p;
nFree = maxRun - minRun;
g = 0;
for j = 0:(nFree - 1)
    g = g + (minRun + 1 + j) * (q^j) * p;
end
g = g + (maxRun + 1) * (q^nFree);
end
