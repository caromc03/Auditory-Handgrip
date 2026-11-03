function cfa = effort_eeg_cfa_score(EEG, varargin)
%EFFORT_EEG_CFA_SCORE  Score the ICA components for cardiac field artifact (step 8).
%
%   cfa = effort_eeg_cfa_score(EEG)
%   cfa = effort_eeg_cfa_score(EEG, 'figFile', paths.eegCfaScoreFig, 'band', [1 30], ...
%                              'win', [-0.2 0.5], 'sdK', 3, 'rMin', 0.15, 'ratioMin', 2, ...
%                              'maxN', 3, 'nShow', 6, 'fontSize', 14)
%
%   EEG  the epoched dataset of step 8: ICA weights attached, nothing removed yet, with the
%        heartbeat events written by effort_eeg_hbevents inside the epochs
%
% Two measures per component, both on copies band-passed at 'band' epoch by epoch (drift
% and line noise out, the ECG channel treated the same way):
%   r           Pearson correlation between the component time course and the ECG channel
%               over all samples of all epochs; the sign is arbitrary for a component
%   rlockRatio  peak-to-peak amplitude of the component averaged across every R-peak
%               (window 'win' around R) divided by the same amplitude when the average is
%               locked to random times instead: 1 = nothing time-locked to the heartbeat
% A component is flagged cardiac when |r| lies more than sdK robust SDs above the other
% components (median + sdK x 1.4826 x MAD over components), |r| >= rMin and rlockRatio >=
% ratioMin. Flagged components are ranked by |r| and capped at maxN. The suggestion goes
% into to_ICAreject in subject_EEG_cleaning by hand, after the figure: a cardiac component
% has a smooth gradient across the whole head (planarR2 near 1, informational only) and an
% R-locked average that follows the ECG, with the sharp deflection at 0 ms.
%
% Output cfa: table (IC, r, zr, rlockRatio, planarR2, flag), suggest (ICs to reject, ranked),
% erpR (R-locked average per component in units of that component's SD), ecgR (R-locked
% ECG), t (ms), nBeats, opt.

opt = struct('figFile', '', 'band', [1 30], 'win', [-0.2 0.5], 'sdK', 3, 'rMin', 0.15, ...
             'ratioMin', 2, 'maxN', 3, 'nShow', 6, 'nSur', 3, 'fontSize', 14);
for i = 1:2:numel(varargin)
    assert(isfield(opt, varargin{i}), 'effort_eeg_cfa_score: unknown option ''%s''.', varargin{i});
    opt.(varargin{i}) = varargin{i + 1};
end
assert(EEG.trials > 1, 'effort_eeg_cfa_score: epoched data expected.');
assert(~isempty(EEG.icaweights), 'effort_eeg_cfa_score: no ICA weights in the dataset (run step 7 first).');

fs   = double(EEG.srate);
pnts = EEG.pnts;
nT   = EEG.trials;
ic   = EEG.icachansind;
if isempty(ic), ic = 1:size(EEG.icaweights, 2); end
W    = EEG.icaweights * EEG.icasphere;
nC   = size(W, 1);

chanType = cellfun(@(t) char(string(t)), {EEG.chanlocs.type}, 'UniformOutput', false);
ecgIdx   = find(strcmpi(chanType, 'ECG'));
assert(numel(ecgIdx) == 1, 'effort_eeg_cfa_score: expected one channel typed ECG, found %d.', numel(ecgIdx));

% heartbeats with a full window inside their epoch
[rEpoch, rLat] = local_revents(EEG);
pre  = round(-opt.win(1) * fs);
post = round(opt.win(2) * fs);
nW   = pre + post + 1;
ok   = rLat - pre >= 1 & rLat + post <= pnts;
rEpoch = rEpoch(ok);
rLat   = rLat(ok);
assert(numel(rLat) > 50, 'effort_eeg_cfa_score: only %d heartbeats with a full window inside the epochs.', numel(rLat));

% ---- accumulate over epochs: correlation sums, R-locked and random-locked averages ----
[b, a] = butter(2, opt.band / (fs / 2), 'bandpass');
sx = zeros(nC, 1);  sxx = zeros(nC, 1);  sxy = zeros(nC, 1);  sy = 0;  syy = 0;  n = 0;
sumR = zeros(nC, nW);  sumS = zeros(nC, nW, opt.nSur);  sumE = zeros(1, nW);  nR = 0;
rng(1, 'twister');
for t = 1:nT
    act = W * double(EEG.data(ic, :, t));               % components x samples
    act = filtfilt(b, a, act')';
    e   = filtfilt(b, a, double(EEG.data(ecgIdx, :, t)));
    sx  = sx + sum(act, 2);
    sxx = sxx + sum(act.^2, 2);
    sxy = sxy + act * e';
    sy  = sy + sum(e);
    syy = syy + sum(e.^2);
    n   = n + pnts;
    li  = rLat(rEpoch == t);
    for j = 1:numel(li)
        idx  = li(j) - pre : li(j) + post;
        sumR = sumR + act(:, idx);
        sumE = sumE + e(idx);
        nR   = nR + 1;
    end
    for s = 1:opt.nSur
        ls = randi([pre + 1, pnts - post], 1, numel(li));
        for j = 1:numel(ls)
            sumS(:, :, s) = sumS(:, :, s) + act(:, ls(j) - pre : ls(j) + post);
        end
    end
end

r    = (n * sxy - sx * sy) ./ sqrt((n * sxx - sx.^2) * (n * syy - sy^2));
sdC  = sqrt(sxx / n - (sx / n).^2);
erpR = sumR / nR;
ptpR = max(erpR, [], 2) - min(erpR, [], 2);
ptpS = zeros(nC, opt.nSur);
for s = 1:opt.nSur
    es = sumS(:, :, s) / nR;
    ptpS(:, s) = max(es, [], 2) - min(es, [], 2);
end
rlockRatio = ptpR ./ mean(ptpS, 2);
erpRz = erpR ./ sdC;
ecgR  = sumE / nR;
tWin  = (-pre:post) / fs * 1e3;

% ---- map planarity (how much of the map is one gradient across the head) -----------
planarR2 = nan(nC, 1);
X = [EEG.chanlocs(ic).X];  Y = [EEG.chanlocs(ic).Y];  Z = [EEG.chanlocs(ic).Z];
if numel(X) == numel(ic) && numel(Y) == numel(ic) && numel(Z) == numel(ic)
    A = [X(:), Y(:), Z(:), ones(numel(ic), 1)];
    for c = 1:nC
        m    = EEG.icawinv(:, c);
        res  = m - A * (A \ m);
        planarR2(c) = 1 - sum(res.^2) / sum((m - mean(m)).^2);
    end
end

% ---- rule ----------------------------------------------------------------------------
absr = abs(r);
madr = median(abs(absr - median(absr)));
zr   = (absr - median(absr)) / (1.4826 * madr + eps);
flag = zr > opt.sdK & absr >= opt.rMin & rlockRatio >= opt.ratioMin;
[~, order] = sort(absr, 'descend');
suggest = order(flag(order));
suggest = suggest(1:min(opt.maxN, numel(suggest)));

nPrint = min(nC, max(opt.nShow, sum(flag)));
fprintf('effort_eeg_cfa_score: %d components, %d heartbeats with a full %d..%d ms window, band %g-%g Hz\n', ...
        nC, nR, round(tWin(1)), round(tWin(end)), opt.band);
fprintf('   IC    |r|   z(robust)  R-locked ratio  planar R2\n');
for k = 1:nPrint
    c = order(k);
    fprintf('  %3d  %6.3f  %9.1f  %14.2f  %9.2f  %s\n', c, absr(c), zr(c), rlockRatio(c), planarR2(c), ...
            local_tern(flag(c), 'CARDIAC', ''));
end
if isempty(suggest)
    fprintf('  no component crosses the rule (|r| > median + %g robust SD, |r| >= %.2f, ratio >= %g).\n', ...
            opt.sdK, opt.rMin, opt.ratioMin);
else
    fprintf('  suggested for to_ICAreject (ranked): [%s]\n', num2str(suggest(:)'));
end
if sum(flag) > opt.maxN
    fprintf('  %d components flagged, capped at %d; the rest are runners-up for the check after step 9.\n', sum(flag), opt.maxN);
end

cfa = struct();
cfa.table   = table((1:nC)', r, zr, rlockRatio, planarR2, flag, ...
                    'VariableNames', {'IC', 'r', 'zr', 'rlockRatio', 'planarR2', 'flag'});
cfa.suggest = suggest(:)';
cfa.erpR    = erpRz;
cfa.ecgR    = ecgR;
cfa.t       = tWin;
cfa.nBeats  = nR;
cfa.opt     = opt;

% ---- figure: the top components by |r| -------------------------------------------------
show = order(1:min(opt.nShow, nC));
fig  = figure('Name', 'CFA score', 'Color', 'w', 'Units', 'normalized', 'OuterPosition', [0 0 1 1]);
nS   = numel(show);
for k = 1:nS
    c  = show(k);
    ax = subplot(2, nS, k);
    topoplot(EEG.icawinv(:, c), EEG.chanlocs(ic), 'electrodes', 'off');
    title(ax, {sprintf('IC %d%s', c, local_tern(flag(c), '  CARDIAC', '')), ...
               sprintf('|r| %.2f, ratio %.1f', absr(c), rlockRatio(c))});
    ax = subplot(2, nS, nS + k);  hold(ax, 'on');
    plot(ax, tWin, ecgR / max(abs(ecgR)) * max(abs(erpRz(c, :))), 'Color', [0.75 0.75 0.75], 'LineWidth', 1.5);
    plot(ax, tWin, erpRz(c, :), 'k', 'LineWidth', 1.2);
    xline(ax, 0, ':');
    xlim(ax, [tWin(1), tWin(end)]);
    xlabel(ax, 'ms from R-peak');
    if k == 1, ylabel(ax, 'component (SD units)'); end
    if k == 1, title(ax, {sprintf('R-locked, %d beats', nR), 'grey = ECG'}); end
end
set(findall(fig, '-property', 'FontSize'), 'FontSize', opt.fontSize);
if ~isempty(opt.figFile)
    drawnow;
    print(fig, opt.figFile, '-dpng', '-r110');
    fprintf('  figure %s\n', opt.figFile);
end
end

% ==========================================================================
function [rEpoch, rLat] = local_revents(EEG)
% epoch number and latency (sample inside the epoch) of every heartbeat event
ev      = EEG.event;
typeStr = cellfun(@(t) char(string(t)), {ev.type}, 'UniformOutput', false);
isR     = strcmp(typeStr, 'R') | strcmp(typeStr, '200');
assert(any(isR), 'effort_eeg_cfa_score: no heartbeat events (type R or 200) in EEG.event; effort_eeg_hbevents must run before pop_epoch.');
rEpoch = [ev(isR).epoch];
rLat   = round([ev(isR).latency] - (rEpoch - 1) * EEG.pnts);
end

function out = local_tern(cond, a, b)
if cond, out = a; else, out = b; end
end
