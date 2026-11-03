function eyes = effort_eeg_eyescore(EEG, varargin)
%EFFORT_EEG_EYESCORE  Correlate every ICA component with the EyeLink channels (step 8).
%
%   eyes = effort_eeg_eyescore(EEG)
%   eyes = effort_eeg_eyescore(EEG, 'rMin', 0.3, 'nShow', 10, 'blinkMarginMs', 50)
%
%   EEG  the step-8 dataset: ICA weights attached, eye channels (typed EYE) present
%
% For every component, |r| with gaze-x, gaze-y and pupil (the larger of the two eyes, over
% the samples where that eye has data) and |r| with the blink indicator (1 where the pupil
% is missing, widened by blinkMarginMs on each side, 0 elsewhere). The blink samples are
% NaN in the eye channels and drop out of the first three; the indicator is what catches
% a blink component, which deflects exactly there. The sign of a component is arbitrary.
% A component is an eye component when its best |r| is at least rMin:
%   gaze-x  saccade component (horizontal eye movement)
%   gaze-y  vertical eye movement
%   blink   blink component
%   pupil   pupil-linked slow component (rare on its own)
% Below 0.1 there is no relation; between 0.1 and rMin the component is mixed, judge it
% by map and spectrum.
%
% Output eyes: table (IC, gazeX, gazeY, pupil, blink, best, kind, flag), suggest (eye
% components ranked by best |r|), opt.

opt = struct('rMin', 0.3, 'nShow', 10, 'blinkMarginMs', 50);
for i = 1:2:numel(varargin)
    assert(isfield(opt, varargin{i}), 'effort_eeg_eyescore: unknown option ''%s''.', varargin{i});
    opt.(varargin{i}) = varargin{i + 1};
end
assert(~isempty(EEG.icaweights), 'effort_eeg_eyescore: no ICA weights in the dataset (run step 7 first).');

lab = {EEG.chanlocs.labels};
typ = cellfun(@(t) char(string(t)), {EEG.chanlocs.type}, 'UniformOutput', false);
eyeIdx = find(strcmpi(typ, 'EYE'));
assert(~isempty(eyeIdx), 'effort_eeg_eyescore: no channels typed EYE in the dataset.');
eyeLab = upper(lab(eyeIdx));

ic = EEG.icachansind;
if isempty(ic), ic = 1:size(EEG.icaweights, 2); end
W  = EEG.icaweights * EEG.icasphere;
nC = size(W, 1);

E       = double(EEG.data(eyeIdx, :));                 % eye channels, all samples
hasData = mean(isfinite(E), 2) > 0.5;                  % an eye that was not recorded is all NaN

% blink indicator from the pupil gaps of the eyes that have data
blink = false(1, size(E, 2));
for p = find(contains(eyeLab, 'PUPIL') & hasData')
    blink = blink | ~isfinite(E(p, :));
end
m = round(opt.blinkMarginMs / 1000 * EEG.srate);
if m > 0, blink = movmax(double(blink), 2 * m + 1) > 0; end
useBlink = any(blink) && ~all(blink);

% ---- correlations, one component at a time (keeps memory flat) ----------------
X  = single(EEG.data(ic, :));
R  = nan(nC, numel(eyeIdx));
rB = nan(nC, 1);
for c = 1:nC
    a = double(single(W(c, :)) * X);
    for k = 1:numel(eyeIdx)
        if ~hasData(k), continue; end
        ok = isfinite(E(k, :));
        cc = corrcoef(a(ok), E(k, ok));
        R(c, k) = cc(1, 2);
    end
    if useBlink
        cc = corrcoef(a, double(blink));
        rB(c) = cc(1, 2);
    end
end

measures = {'GAZE_X', 'GAZE_Y', 'PUPIL'};
rM = nan(nC, 3);
for j = 1:3
    cols = find(contains(eyeLab, measures{j}));
    if ~isempty(cols), rM(:, j) = max(abs(R(:, cols)), [], 2); end   % larger of the two eyes
end
allR = [rM, abs(rB)];
[best, which] = max(allR, [], 2);
kinds = {'saccade (gaze-x)', 'vertical eye movement (gaze-y)', 'pupil-linked', 'blink'};
kind  = kinds(which)';
kind(isnan(best)) = {''};
flag  = best >= opt.rMin;
[~, order] = sort(best, 'descend', 'MissingPlacement', 'last');
suggest = order(flag(order));

% ---- printout ---------------------------------------------------------------------
fprintf('effort_eeg_eyescore: %d components vs %s (%.1fM samples); blink indicator from the pupil gaps, +/-%d ms\n', ...
        nC, strjoin(lab(eyeIdx(hasData)), ', '), size(E, 2) / 1e6, opt.blinkMarginMs);
fprintf('   IC   gaze-x  gaze-y   pupil   blink   kind\n');
nPrint = min(nC, max(opt.nShow, sum(flag)));
for k = 1:nPrint
    c = order(k);
    fprintf('  %3d   %6.2f  %6.2f  %6.2f  %6.2f   %s%s\n', c, rM(c, 1), rM(c, 2), rM(c, 3), abs(rB(c)), ...
            kind{c}, local_tern(flag(c), '   EYE', ''));
end
if isempty(suggest)
    fprintf('  no component reaches |r| = %.2f with the eye channels.\n', opt.rMin);
else
    fprintf('  eye components (|r| >= %.2f), ranked: [%s]\n', opt.rMin, num2str(suggest(:)'));
end

eyes = struct();
eyes.table   = table((1:nC)', rM(:, 1), rM(:, 2), rM(:, 3), abs(rB), best, kind, flag, ...
                     'VariableNames', {'IC', 'gazeX', 'gazeY', 'pupil', 'blink', 'best', 'kind', 'flag'});
eyes.suggest = suggest(:)';
eyes.opt     = opt;
end

function out = local_tern(cond, a, b)
if cond, out = a; else, out = b; end
end
