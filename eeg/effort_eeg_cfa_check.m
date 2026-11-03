function chk = effort_eeg_cfa_check(EEGpre, EEGpost, varargin)
%EFFORT_EEG_CFA_CHECK  R-locked average of the EEG channels before and after component removal.
%
%   chk = effort_eeg_cfa_check(EEGpre, EEGpost)
%   chk = effort_eeg_cfa_check(EEGpre, EEGpost, 'figFile', paths.eegCfaCheckFig, ...
%                              'band', [1 30], 'win', [-0.2 0.5], 'fontSize', 14)
%
%   EEGpre   the step-8 dataset, components still in (keep a copy before step 9: EEGpre = EEG)
%   EEGpost  the step-9 dataset, to_ICAreject removed and low-passed
%
% Both are band-passed at 'band' epoch by epoch, so the step-9 low-pass does not enter the
% comparison, then averaged across every heartbeat with a full window inside its epoch, on
% the channels typed EEG. The cardiac field artifact is the deflection at the R-peak (QRS,
% -50..50 ms; nothing in the brain is locked that tightly to the R-peak) and the slower one
% under the T-wave (200..400 ms). The T window also holds the heartbeat-evoked potential,
% brain activity that should survive, so the QRS window gives the verdict.
%
% The size of the field is the RMS over channels and the QRS window with the pre-R noise
% floor (-200..-100 ms) subtracted in quadrature, in uV; "residual" is after / before.
% The verdict goes by the absolute numbers first, the percentage only when the field was
% large to begin with:
%   artPost <= absOK (0.5 uV) and nothing over keyOK (1 uV peak-to-peak) on the analysis
%   channels (keyChans)                        -> fine, stop, whatever the percentage
%   residual <= 0.3                            -> removal worked; what remains is noted
%   artPost <= 2*absOK                         -> partial; try the runner-up, keep it only
%                                                 if it takes out more than 0.1 uV
%   else                                       -> dedicated R-locked ICA
%
% Output chk: artPre/artPost (uV RMS above the floor), residualQRS, residualT, rms (raw
% numbers per window), worstPost (channels with the largest remaining R-peak deflection),
% keyPtp (peak-to-peak on the analysis channels), verdict, pre/post (R-locked averages,
% channels x time), t.

opt = struct('figFile', '', 'band', [1 30], 'win', [-0.2 0.5], 'fontSize', 14, ...
             'keyChans', {{'FCz', 'Cz', 'CPz', 'Pz', 'C3', 'C4'}}, 'absOK', 0.5, 'keyOK', 1.0);
for i = 1:2:numel(varargin)
    assert(isfield(opt, varargin{i}), 'effort_eeg_cfa_check: unknown option ''%s''.', varargin{i});
    opt.(varargin{i}) = varargin{i + 1};
end

pre  = local_rlocked(EEGpre,  opt);
post = local_rlocked(EEGpost, opt);
assert(isequal(pre.labels, post.labels), 'effort_eeg_cfa_check: the two datasets do not have the same EEG channels.');
t   = pre.t;
qrs = t >= -50  & t <= 50;
tw  = t >= 200  & t <= 400;
bl  = t >= -200 & t <= -100;
rmsOf = @(E, w) sqrt(mean(E(:, w).^2, 'all'));
above = @(x, b) sqrt(max(x^2 - b^2, 0));                 % artifact above the noise floor

R = struct();
R.qrsPre  = rmsOf(pre.erp,  qrs);   R.qrsPost  = rmsOf(post.erp, qrs);
R.tPre    = rmsOf(pre.erp,  tw);    R.tPost    = rmsOf(post.erp, tw);
R.basePre = rmsOf(pre.erp,  bl);    R.basePost = rmsOf(post.erp, bl);
artPre  = above(R.qrsPre,  R.basePre);              % cardiac field above the floor, uV RMS
artPost = above(R.qrsPost, R.basePost);
tPre    = above(R.tPre,    R.basePre);
tPost   = above(R.tPost,   R.basePost);
residualQRS = artPost / artPre;
residualT   = tPost / tPre;

ptpPost = max(post.erp(:, qrs), [], 2) - min(post.erp(:, qrs), [], 2);
[ptpSorted, o] = sort(ptpPost, 'descend');
nWorst = min(5, numel(o));
worst  = cell(1, nWorst);
for k = 1:nWorst, worst{k} = sprintf('%s %.2f', post.labels{o(k)}, ptpSorted(k)); end
[isKey, keyIdx] = ismember(opt.keyChans, post.labels);
keyIdx = keyIdx(isKey);
keyStr = cell(1, numel(keyIdx));
for k = 1:numel(keyIdx), keyStr{k} = sprintf('%s %.2f', post.labels{keyIdx(k)}, ptpPost(keyIdx(k))); end
keyMax = max([ptpPost(keyIdx); 0]);

fprintf('effort_eeg_cfa_check: R-locked average over %d beats (before) / %d (after), %d EEG channels, %g-%g Hz\n', ...
        pre.nBeats, post.nBeats, numel(pre.labels), opt.band);
fprintf('  cardiac field at the R-peak (-50..50 ms), uV RMS above the noise floor: %.2f before -> %.2f after (%.0f%% left)\n', ...
        artPre, artPost, 100 * residualQRS);
fprintf('    raw numbers: QRS RMS %.2f -> %.2f uV, noise floor %.2f -> %.2f uV\n', R.qrsPre, R.qrsPost, R.basePre, R.basePost);
fprintf('  T window (200..400 ms): %.2f -> %.2f uV RMS above the floor; holds the heartbeat-evoked potential, expected to stay\n', ...
        tPre, tPost);
fprintf('  largest remaining R-peak deflection, peak-to-peak uV: %s\n', strjoin(worst, ', '));
fprintf('  analysis channels, peak-to-peak uV: %s\n', strjoin(keyStr, ', '));
if artPost <= opt.absOK && keyMax <= opt.keyOK
    verdict = sprintf('fine: %.2f uV RMS left, at most %.2f uV peak-to-peak on the analysis channels; stop here, whatever the percentage.', ...
                      artPost, keyMax);
elseif residualQRS <= 0.3
    verdict = sprintf('removal worked (%.0f%% left) but %.2f uV RMS remains (%s); fine for sound-locked ERPs, matters only for heartbeat-locked analyses.', ...
                      100 * residualQRS, artPost, strjoin(worst(1:min(3, nWorst)), ', '));
elseif artPost <= 2 * opt.absOK
    verdict = 'partial: try the runner-up from effort_eeg_cfa_score; keep it only if it takes out more than 0.1 uV RMS, otherwise revert it.';
else
    verdict = sprintf('%.2f uV RMS of cardiac field left (%s): this subject needs the dedicated R-locked ICA.', ...
                      artPost, strjoin(worst(1:min(3, nWorst)), ', '));
end
fprintf('  verdict: %s\n', verdict);

chk = struct('artPre', artPre, 'artPost', artPost, 'residualQRS', residualQRS, 'residualT', residualT, ...
             'rms', R, 'worstPost', {worst}, 'keyPtp', {keyStr}, 'verdict', verdict, ...
             'pre', pre.erp, 'post', post.erp, 'ecgR', pre.ecg, 't', t, 'labels', {pre.labels}, ...
             'nBeatsPre', pre.nBeats, 'nBeatsPost', post.nBeats, 'opt', opt);

% ---- figure -----------------------------------------------------------------------------
fig = figure('Name', 'CFA check', 'Color', 'w', 'Units', 'normalized', 'OuterPosition', [0 0 1 1]);
yl  = 1.1 * max(abs(pre.erp(:))) * [-1 1];

ax = subplot(2, 3, 1);
plot(ax, t, pre.erp', 'Color', [0.2 0.2 0.2]);  xline(ax, 0, ':');
xlim(ax, [t(1), t(end)]);  ylim(ax, yl);
xlabel(ax, 'ms from R-peak');  ylabel(ax, '\muV');
title(ax, sprintf('before removal: all EEG channels, %d beats (QRS RMS %.2f \\muV)', pre.nBeats, R.qrsPre));

ax = subplot(2, 3, 2);
plot(ax, t, post.erp', 'Color', [0.2 0.2 0.2]);  xline(ax, 0, ':');
xlim(ax, [t(1), t(end)]);  ylim(ax, yl);
xlabel(ax, 'ms from R-peak');
title(ax, sprintf('after removal (QRS RMS %.2f \\muV, residual %.0f%%)', R.qrsPost, 100 * residualQRS));

ax = subplot(2, 3, 3);
if ~isempty(pre.ecg)
    plot(ax, t, pre.ecg, 'k', 'LineWidth', 1.5);  xline(ax, 0, ':');
    xlim(ax, [t(1), t(end)]);
    xlabel(ax, 'ms from R-peak');  ylabel(ax, '\muV');
    title(ax, 'R-locked ECG, for reference');
else
    axis(ax, 'off');  title(ax, 'no ECG channel in the dataset');
end

m0  = mean(pre.erp(:,  t >= -10 & t <= 10),  2);
p0  = mean(post.erp(:, t >= -10 & t <= 10),  2);
p3  = mean(post.erp(:, t >= 275 & t <= 325), 2);
lim = max(abs(m0)) * [-1 1];
subplot(2, 3, 4);
topoplot(m0, pre.chanlocs, 'electrodes', 'off', 'maplimits', lim);
title('R-peak (0 ms), before');
subplot(2, 3, 5);
topoplot(p0, post.chanlocs, 'electrodes', 'off', 'maplimits', lim);
title('R-peak (0 ms), after, same scale');
subplot(2, 3, 6);
topoplot(p3, post.chanlocs, 'electrodes', 'off');
title('300 ms, after, own scale (T-wave residue or heartbeat-evoked potential)');

set(findall(fig, '-property', 'FontSize'), 'FontSize', opt.fontSize);
if ~isempty(opt.figFile)
    drawnow;
    print(fig, opt.figFile, '-dpng', '-r110');
    fprintf('  figure %s\n', opt.figFile);
end
end

% ==========================================================================
function out = local_rlocked(EEG, opt)
assert(EEG.trials > 1, 'effort_eeg_cfa_check: epoched data expected.');
fs   = double(EEG.srate);
pnts = EEG.pnts;
chanType = cellfun(@(t) char(string(t)), {EEG.chanlocs.type}, 'UniformOutput', false);
eegIdx = find(strcmpi(chanType, 'EEG'));
ecgIdx = find(strcmpi(chanType, 'ECG'));
assert(~isempty(eegIdx), 'effort_eeg_cfa_check: no channels typed EEG.');

ev      = EEG.event;
typeStr = cellfun(@(t) char(string(t)), {ev.type}, 'UniformOutput', false);
isR     = strcmp(typeStr, 'R') | strcmp(typeStr, '200');
assert(any(isR), 'effort_eeg_cfa_check: no heartbeat events (type R or 200) in EEG.event.');
rEpoch = [ev(isR).epoch];
rLat   = round([ev(isR).latency] - (rEpoch - 1) * pnts);
pre  = round(-opt.win(1) * fs);
post = round(opt.win(2) * fs);
ok   = rLat - pre >= 1 & rLat + post <= pnts;
rEpoch = rEpoch(ok);
rLat   = rLat(ok);

[b, a] = butter(2, opt.band / (fs / 2), 'bandpass');
sumX = zeros(numel(eegIdx), pre + post + 1);
sumE = zeros(1, pre + post + 1);
nR   = 0;
for tr = unique(rEpoch)
    x = filtfilt(b, a, double(EEG.data(eegIdx, :, tr))')';
    if ~isempty(ecgIdx), e = filtfilt(b, a, double(EEG.data(ecgIdx(1), :, tr))); end
    for l = rLat(rEpoch == tr)
        idx  = l - pre : l + post;
        sumX = sumX + x(:, idx);
        nR   = nR + 1;
        if ~isempty(ecgIdx), sumE = sumE + e(idx); end
    end
end
assert(nR > 50, 'effort_eeg_cfa_check: only %d heartbeats with a full window inside the epochs.', nR);
out = struct();
out.erp      = sumX / nR;
out.ecg      = [];
if ~isempty(ecgIdx), out.ecg = sumE / nR; end
out.t        = (-pre:post) / fs * 1e3;
out.nBeats   = nR;
out.labels   = {EEG.chanlocs(eegIdx).labels};
out.chanlocs = EEG.chanlocs(eegIdx);
end
