function S = pitch_participant_summary(B, opts)
% PITCH_PARTICIPANT_SUMMARY  All summary numbers of one participant (one row of the group table).
%
%   S = pitch_participant_summary(B)                 B from pitch_load_participant
%   S = pitch_participant_summary(B, opts)           opts.minTrialsRegress (default 5), opts.lags (0:4)
%
% Main sessions only, except the practice errors. XX = CP (changepoint), OB (oddball), ALL (both).
% Errors are ANSWER MINUS TRUE NOTE in semitones (see pitch_load_participant).
%   nPractice, practiceAbsErr, practiceAbsErrBlock1, practiceAbsErrBlock2
%   n_XX, absErr_XX, meanErr_XX, sdErr_XX, pctExact_XX, pctWithinHalf_XX, pctWithin2_XX
%   firstKeyAbsErr_XX            first key clicked while reproducing
%   nPred_XX, predAbsErr_XX      predictions
%   biasFinal_XX_all / _normal / _surprise   slope of perceptual error on prediction error
%   biasFirst_XX_all / _normal / _surprise   the same for the first key clicked
%   learn_XX_normal / _surprise  slope of "how far the prediction moved" on "how far the note was
%                                from the previous prediction" (0 = prediction not moved, 1 = moved
%                                all the way to the new note)
%   each slope also has _lo, _hi (95% interval) and _n (rounds)
%   biasFinalPos_XX_* / biasFirstPos_XX_*    the same pull slopes with the NOTE'S POSITION ON THE
%                                KEYBOARD in the fit (pitch_fit_slope_adjusted): a check that the
%                                plain slope is a pull toward the prediction and not answers that
%                                are off for another reason. Also with _lo, _hi, _n.
%   errCenters, errPctFinal, errPctFirst (3 x numel(errCenters): rows CP, OB, ALL): % of rounds on
%   each half-semitone step of the error, final answer and first key (for the spread of the errors);
%   errBeyondFinal, errBeyondFirst (3 x 1): rounds beyond the last step
%   lags, lagFinal, lagFirst (3 x numel(lags): rows CP, OB, ALL), with Lo / Hi / N: bias slope by
%   rounds since the last surprise
%   medKeysReport, medReportRT

if nargin < 2, opts = struct(); end
if ~isfield(opts, 'minTrialsRegress'), opts.minTrialsRegress = 5; end
if ~isfield(opts, 'lags'), opts.lags = 0:4; end
st = pitch_style();
minN = opts.minTrialsRegress;
lags = opts.lags;

S = struct();
S.label = B.label; S.source = B.source; S.condition = B.condition;
S.maxKeys = B.maxKeys; S.taskVersion = B.taskVersion; S.originalId = B.originalId;

%% Practice (printed only; not used in the figures)
tr = ~B.isMain;
S.nPractice = sum(tr);
S.practiceAbsErr = local_mean(abs(B.perceptualError(tr)));
S.practiceAbsErrBlock1 = NaN; S.practiceAbsErrBlock2 = NaN;
ub = unique(B.subblock(tr));
if numel(ub) >= 1, S.practiceAbsErrBlock1 = local_mean(abs(B.perceptualError(tr & B.subblock == ub(1)))); end
if numel(ub) >= 2, S.practiceAbsErrBlock2 = local_mean(abs(B.perceptualError(tr & B.subblock == ub(2)))); end

%% Main sessions
P = pitch_pair_trials(B);
S.nMain = sum(B.isMain);
S.nPairs = P.n;
nL = numel(lags);
S.lags = lags;
S.lagFinal = nan(3, nL); S.lagFinalLo = nan(3, nL); S.lagFinalHi = nan(3, nL);
S.lagFirst = nan(3, nL); S.lagFirstLo = nan(3, nL); S.lagFirstHi = nan(3, nL);
S.lagN = zeros(3, nL);
S.errCenters = -6:0.5:6;                                 % error steps for the spread of the errors
nE = numel(S.errCenters);
S.errPctFinal = nan(3, nE); S.errPctFirst = nan(3, nE);
S.errBeyondFinal = zeros(3, 1); S.errBeyondFirst = zeros(3, 1);

for s = 1:3
    tag = st.styleShort{s};
    if s < 3
        m  = B.isMain & strcmp(B.style, st.styles{s});
        pm = strcmp(P.style, st.styles{s});
    else
        m  = B.isMain;
        pm = true(P.n, 1);
    end
    e = B.perceptualError(m);
    S.(['n_' tag])             = sum(m);
    S.(['absErr_' tag])        = local_mean(abs(e));
    S.(['meanErr_' tag])       = local_mean(e);
    S.(['sdErr_' tag])         = local_std(e);
    S.(['pctExact_' tag])      = 100 * local_mean(double(abs(e) < 1e-9));
    S.(['pctWithinHalf_' tag]) = 100 * local_mean(double(abs(e) <= 0.5 + 1e-9));
    S.(['pctWithin2_' tag])    = 100 * local_mean(double(abs(e) <= 2 + 1e-9));
    S.(['firstKeyAbsErr_' tag]) = local_mean(abs(B.firstKeyError(m)));
    S.(['firstKeyPctExact_' tag]) = 100 * local_mean(double(abs(B.firstKeyError(m)) < 1e-9));
    if any(m)
        [S.errPctFinal(s, :), S.errBeyondFinal(s)] = local_percent(e, S.errCenters);
        [S.errPctFirst(s, :), S.errBeyondFirst(s)] = local_percent(B.firstKeyError(m), S.errCenters);
    end
    mp = m & B.predAsked & isfinite(B.predictionError);
    S.(['nPred_' tag])      = sum(mp);
    S.(['predAbsErr_' tag]) = local_mean(abs(B.predictionError(mp)));

    kinds = {'all', 'normal', 'surprise'};
    sels  = {pm, pm & ~P.isSurprise, pm & P.isSurprise};
    for k = 1:3
        S = local_put(S, sprintf('biasFinal_%s_%s', tag, kinds{k}), P.predictionError(sels{k}), P.perceptualError(sels{k}), minN);
        S = local_put(S, sprintf('biasFirst_%s_%s', tag, kinds{k}), P.predictionError(sels{k}), P.firstKeyError(sels{k}), minN);
        S = local_put_adjusted(S, sprintf('biasFinalPos_%s_%s', tag, kinds{k}), P.predictionError(sels{k}), P.soundSemi(sels{k}), P.perceptualError(sels{k}), minN);
        S = local_put_adjusted(S, sprintf('biasFirstPos_%s_%s', tag, kinds{k}), P.predictionError(sels{k}), P.soundSemi(sels{k}), P.firstKeyError(sels{k}), minN);
    end
    for k = 2:3
        S = local_put(S, sprintf('learn_%s_%s', tag, kinds{k}), P.noteVsPrediction(sels{k}), P.predictionMove(sels{k}), minN);
    end
    for k = 1:nL
        sel = pm & P.lag == lags(k);
        S.lagN(s, k) = sum(sel);
        [b, ci] = pitch_fit_slope(P.predictionError(sel), P.perceptualError(sel), minN);
        S.lagFinal(s, k) = b; S.lagFinalLo(s, k) = ci(1); S.lagFinalHi(s, k) = ci(2);
        [b, ci] = pitch_fit_slope(P.predictionError(sel), P.firstKeyError(sel), minN);
        S.lagFirst(s, k) = b; S.lagFirstLo(s, k) = ci(1); S.lagFirstHi(s, k) = ci(2);
    end
end
S.medKeysReport = local_median(B.nKeysReport(B.isMain));
S.medReportRT   = local_median(B.reportRT(B.isMain));
end


function S = local_put(S, name, x, y, minN)
[b, ci, n] = pitch_fit_slope(x, y, minN);
S.(name) = b;
S.([name '_lo']) = ci(1);
S.([name '_hi']) = ci(2);
S.([name '_n']) = n;
end

function S = local_put_adjusted(S, name, x, z, y, minN)
[b, ci, n] = pitch_fit_slope_adjusted(x, z, y, minN);
S.(name) = b;
S.([name '_lo']) = ci(1);
S.([name '_hi']) = ci(2);
S.([name '_n']) = n;
end

function [pct, nBeyond] = local_percent(e, centers)
% Percent of rounds whose error falls on each half-semitone step; nBeyond = rounds past the last step.
e = e(isfinite(e));
pct = zeros(1, numel(centers));
for i = 1:numel(centers)
    pct(i) = sum(abs(e - centers(i)) < 0.25);
end
pct = 100 * pct / max(numel(e), 1);
nBeyond = sum(abs(e) > max(abs(centers)) + 0.25);
end

function m = local_mean(x)
x = x(isfinite(x));
if isempty(x), m = NaN; else, m = mean(x); end
end

function s = local_std(x)
x = x(isfinite(x));
if numel(x) < 2, s = NaN; else, s = std(x); end
end

function m = local_median(x)
x = x(isfinite(x));
if isempty(x), m = NaN; else, m = median(x); end
end
