function P = pitch_pair_trials(B)
% PITCH_PAIR_TRIALS  Pairs (prediction made on round i-1) -> (answer on round i), main sessions only.
% Pitch-task version of effort_pair_trials.
%
%   P = pitch_pair_trials(B)        B from pitch_load_participant
%
% A pair is formed for two CONSECUTIVE rounds of the same subblock when a prediction was made on
% the first one. P is a struct of M x 1 columns, one row per pair, in session -> subblock -> round
% order. All errors are ANSWER MINUS TRUE NOTE (semitones):
%   predictionError  prediction made the round before  -  the note of this round
%   perceptualError  reproduced note of this round     -  the note of this round
%   firstKeyError    first key clicked on this round   -  the note of this round
% so a POSITIVE slope of perceptualError on predictionError = the answer is pulled toward the
% prediction (0 = no pull, 1 = the answer sits on the prediction).
%   isSurprise       this round's note is a shift (changepoint) or a stray (oddball)
%   lag              rounds since the last surprise in the subblock (0 = the surprise round)
%   predictionMove   this round's new prediction - the previous prediction (NaN if none was made)
%   noteVsPrediction the note of this round - the previous prediction (= -predictionError)
%   style, sessionNum, subblock, trialIndex, soundSemi, reportSemi, firstKeySemi, predictedSemi

idx = find(B.isMain);
n = numel(idx);
ok = false(n, 1);
for j = 2:n
    i = idx(j); p = idx(j - 1);
    ok(j) = B.subblock(i) == B.subblock(p) && B.trialIndex(i) == B.trialIndex(p) + 1 && ...
            B.predAsked(p) && isfinite(B.predSemi(p));
end
cur  = idx(ok);
prev = idx(find(ok) - 1);

P = struct();
P.style      = B.style(cur);
P.sessionNum = B.sessionNum(cur);
P.subblock   = B.subblock(cur);
P.trialIndex = B.trialIndex(cur);
P.isSurprise = logical(B.isEvent(cur));
P.lag        = B.sinceEvent(cur);
P.soundSemi     = B.soundSemi(cur);
P.reportSemi    = B.reportSemi(cur);
P.firstKeySemi  = B.firstKeySemi(cur);
P.predictedSemi = B.predSemi(prev);
P.predictionError = B.predSemi(prev) - B.soundSemi(cur);
P.perceptualError = B.reportSemi(cur) - B.soundSemi(cur);
P.firstKeyError   = B.firstKeySemi(cur) - B.soundSemi(cur);
P.noteVsPrediction = B.soundSemi(cur) - B.predSemi(prev);
P.predictionMove   = B.predSemi(cur) - B.predSemi(prev);
P.predictionMove(~B.predAsked(cur)) = NaN;
P.n = numel(cur);
end
