function chk = effort_eeg_rmscheck(EEG, epochNumbers, subjectID, varargin)
% effort_eeg_rmscheck  RMS noise screening per channel and per trial, with printout and figures (steps 6, 10).
%
%   chk = effort_eeg_rmscheck(EEG, epochNumbers, subjectID, 'name', value, ...)
%
%   Options (defaults)
%     'trialThr_uV'   15    absolute cap: a trial whose broadband RMS exceeds this is flagged regardless
%                           (clean trials sit at 5-8 uV after the 30 Hz low-pass). Use ~40 before ICA,
%                           when blinks are still in the data.
%     'madK'          3     robust rule: flag above median + madK * MAD (scaled to an SD) within a band.
%                           Use ~8 before ICA so only wild trials are flagged there.
%     'flagBands'     [true true true]   which bands may flag by the robust rule: [all hi lo]. Only these
%                           bands are drawn. Before ICA use [false true false]: the broadband and <4 Hz bands
%                           are dominated by blinks, which ICA removes, so only the 'hi' band should count.
%     'lowpassHz'     30    RMS is measured on a copy low-passed here, so the numbers mean the same before
%                           ICA and after the 30 Hz filter (and what lives above never reaches an ERP)
%     'hiHz'          20    lower edge of the muscle ('hi') band. 20 rather than 12 because alpha at 11-13 Hz
%                           (sub001, sub003) passes the gentle filter and was being flagged as muscle
%     'chanInterpThr' 1.2   a channel whose median-over-trials RMS is at least this many times its line is
%                           "persistently high" and recommended for interpolation whatever the trial flags say
%     'nShow'         15    how many of the noisiest trials / channels to print
%     'nNeighbours'   4     how many nearest electrodes to print next to each noisy channel
%     'fontSize'      14    base font size of the figures (titles +4, axis labels +2, tick labels -2)
%     'cleanKey'      ''    for the printout;  'label' ''  figure name suffix
%
%   What it measures: RMS = root mean square, the typical voltage size, in uV, computed for every channel
%   in every trial (the chan x trial matrix of Figure 1). Per trial: RMS over channels of those values.
%   Per channel: the MEDIAN over trials (a persistent problem; a few bad trials cannot inflate it) for the
%   rule, and the total RMS for reference. Three bands, each epoch filtered on its own with zero-phase
%   Butterworth filters: all (0.1 Hz to lowpass), hi (above hiHz: muscle, electrode noise), lo (<4 Hz:
%   drift, leftover eye and movement; it dominates the total, so it mostly repeats 'all').
%   The robust threshold is median + madK * 1.4826 * MAD of the subject's own values, i.e. "madK SDs above
%   the typical trial (channel)", estimated so that the outliers themselves cannot pull it up. It is
%   recomputed on every pass, so after rejecting the worst trials the line drops a little and the next-worst
%   may cross it on the following pass; stop when the remaining flags are marginal (x thr below ~1.1).
%   Flags are suggestions to confirm in the scroll, not decisions.
%
%   Channels vs trials. Interpolation is for problems that stay, trial rejection for problems that come
%   and go. A channel is "persistently high" when its median-over-trials RMS is >= chanInterpThr x its line:
%   it is noisy in its typical trial, which no amount of trial rejection fixes. Interpolate it when another
%   clue backs it (bad impedance in the header, a single-electrode ICA component, attribution) and it is
%   cheap (a rim electrode, not an analysis channel). Posterior channels can be high because of alpha
%   (signal) and frontal channels because of the eyes before ICA: check with
%   pop_prop(EEG, 1, chan, NaN, {'freqrange', [1 60]}) (10 Hz peak = alpha, keep; smooth slope with eye
%   bands = leave for ICA; spiky, flat, or whole-epoch stripes in the ERP image = interpolate).
%   The attribution block recomputes every trial's RMS without a channel (thresholds held fixed) and counts
%   how many flagged trials stop being flagged; it is the tie-breaker for marginal channels.
%
%   Telling an electrode from muscle or eyes. Three questions, and the printout and Figure 1 answer them:
%   (1) does the stripe start and stop with the task? Figure 1 carries two strips above the rows, the
%   environment / run (training, CP, OB: the environment changes with the session) and the effort level
%   (LOW / HIGH per subblock), read from each epoch's sound code; a stripe whose edges follow the strips is
%   behaviour (muscle), one that ignores them is the electrode. (2) is it alone? the channel table prints
%   the nearest electrodes with their value in the same band: muscle and eyes spread to the neighbours, a
%   contact fails alone. (3) which band? eyes are slow (lo), muscle and contacts are fast (hi). In the
%   scroll, a contact is a regular spike train or constant hash on one channel that the squeeze does not
%   change; muscle swells with the squeeze on several channels; eyes are slow frontal deflections.
%
%   Output chk: flagT (flagged trials, CURRENT numbering), flagC (flagged channel indices into chanLabs),
%   origReject (flagged trials in the recording's numbering, ready for to_reject), excess (per trial, value
%   divided by its threshold in the worst flagging band, or by the cap), stuckCh (persistently high channel
%   indices), verdict, attribution, chanLabs, trialRMS, chanMed and chanRMS (x3 bands), trialThr, chanThr, cap,
%   epochCode / epochEffort / epochEnv (per epoch, from the sound code).
%
%   Figure 1 (channels x trials, first flagging band): horizontal stripe = a channel noisy on most trials
%   (interpolate it), vertical stripe = a trial noisy on most channels (reject it), isolated bright pixel =
%   one channel on one trial (reject the trial if large; interpolate the channel if it keeps happening).
%   The colour scale is clipped at the 99th percentile so a couple of huge pops do not flatten the picture.
%   Red markers = flagged trials (top edge) and flagged channels (right edge); strips above the rows =
%   environment / run and effort level per trial.
%   Figure 2 (one row per flagging band): bars sorted quiet -> noisy, red = above THIS panel's threshold
%   (dashed; dotted red = the cap in the broadband panel), every channel / trial labelled (zoom in);
%   heads show where the noisy channels sit, colour scale over the data range, red circles = flagged.

p = inputParser;
addParameter(p, 'trialThr_uV', 15);
addParameter(p, 'madK', 3);
addParameter(p, 'flagBands', [true true true]);
addParameter(p, 'lowpassHz', 30);
addParameter(p, 'hiHz', 20);
addParameter(p, 'chanInterpThr', 1.2);
addParameter(p, 'nShow', 15);
addParameter(p, 'nNeighbours', 4);
addParameter(p, 'fontSize', 14);
addParameter(p, 'cleanKey', '');
addParameter(p, 'label', '');
parse(p, varargin{:}); o = p.Results;
o.flagBands = logical(o.flagBands(:)');
if ~any(o.flagBands), o.flagBands = [true true true]; end
showBands = find(o.flagBands);                                  % the bands that may flag are the ones drawn
fsT = o.fontSize + 4; fsL = o.fontSize + 2; fsK = o.fontSize - 2;   % title, axis label, tick label sizes

eegCh    = find(strcmpi({EEG.chanlocs.type}, 'EEG'));           % scalp + Cz, excludes ECG (and eye channels if present)
chanLabs = {EEG.chanlocs(eegCh).labels};
nCh = numel(eegCh);  nT = EEG.trials;
[epochCode, epochEffort, epochEnv] = local_epoch_labels(EEG);   % per epoch, from the sound code nearest t = 0

%% ---- the data in three bands, every epoch filtered separately ----
X = local_filt(double(EEG.data(eegCh,:,:)), EEG.srate, 'low', o.lowpassHz, 4);
bandName  = {sprintf('all (0.1-%g Hz)', o.lowpassHz), sprintf('hi (>%g Hz)', o.hiHz), 'lo (<4 Hz)'};
bandShort = {'all', 'hi', 'lo'};
bandData = {X, local_filt(X, EEG.srate, 'high', o.hiHz, 2), local_filt(X, EEG.srate, 'low', 4, 2)};
clear X
robustThr = @(v) median(v) + o.madK * 1.4826 * median(abs(v - median(v)));   % median + k * scaled MAD
Rb = cell(1, 3);                                                % chan x trial RMS per band
chanRMS = zeros(nCh, 3); chanMed = zeros(nCh, 3); trialRMS = zeros(nT, 3); chanThr = zeros(1, 3); trialThr = zeros(1, 3);
for b = 1:3
    Rb{b}         = squeeze(rms(bandData{b}, 2));                % RMS of each channel in each trial
    trialRMS(:,b) = rms(Rb{b}, 1)';                              % one number per trial (over channels)
    chanRMS(:,b)  = rms(Rb{b}, 2);                               % total per channel (reference only)
    chanMed(:,b)  = median(Rb{b}, 2);                            % persistent level per channel (used by the rule)
    chanThr(b)    = robustThr(chanMed(:,b));
    trialThr(b)   = robustThr(trialRMS(:,b));
end
clear bandData
if median(trialRMS(:,1)) > 200
    error('%s: median trial RMS is %.0f uV. These data are not high-pass filtered (DC offsets). Re-run steps 2 to 5.', subjectID, median(trialRMS(:,1)));
end

%% ---- the rules ----
excess  = max(trialRMS(:, o.flagBands) ./ trialThr(o.flagBands), [], 2);   % how far above its robust line (worst flagging band)
excess  = max(excess, trialRMS(:,1) / o.trialThr_uV);                      % or above the cap
capT    = trialRMS(:,1) > o.trialThr_uV;
robustT = any(trialRMS(:, o.flagBands) > trialThr(o.flagBands), 2);
flagT   = find(robustT | capT);
fb = find(o.flagBands);
[chanExcess, iWorst] = max(chanMed(:, fb) ./ chanThr(fb), [], 2);
chanWorstBand = fb(iWorst);                                     % the flagging band each channel is worst in
flagC   = find(chanExcess > 1);
stuckCh = flagC(chanExcess(flagC) >= o.chanInterpThr);          % persistently high: noisy in their typical trial
origReject = epochNumbers(flagT);

%% ---- printout ----
fprintf('\n%s RMS screening%s. Robust thresholds (uV)  trials: all %.1f | hi %.1f | lo %.1f   channels (median over trials): all %.1f | hi %.1f | lo %.1f\n', ...
    subjectID, local_sfx(o.label), trialThr, chanThr);
fprintf('Flagging on: %s, plus broadband cap %g uV. Median broadband trial RMS %.1f uV; %d of %d trials flagged (%.0f%%)\n', ...
    strjoin(bandName(o.flagBands), ', '), o.trialThr_uV, median(trialRMS(:,1)), numel(flagT), nT, 100*numel(flagT)/nT);
mark = {'', ' *'};
[~, oW] = sort(excess, 'descend');
fprintf('Noisiest %d trials (CURRENT numbering)      all    hi    lo   x thr   (* = flagged; x thr = value / its threshold: 1.05 marginal, 2 clearly bad)\n', o.nShow);
for k = 1:min(o.nShow, nT)
    t = oW(k);
    fprintf('   trial %4d                            %5.1f %5.1f %5.1f   %4.2f%s\n', t, trialRMS(t,:), excess(t), mark{1 + ismember(t, flagT)});
end
[~, oC] = sort(chanExcess, 'descend');
fprintf('Noisiest channels (median over trials)       all    hi    lo   x thr   total(all)   nearest electrodes, same band (alone = electrode; all high = muscle or eyes)\n');
for k = 1:min(8, nCh)
    c  = oC(k);
    b  = chanWorstBand(c);
    nb = local_neighbours(EEG.chanlocs(eegCh), c, o.nNeighbours);
    nbStr = '';
    if ~isempty(nb)
        nbStr = sprintf('%s: %s', bandShort{b}, strjoin(arrayfun(@(i) sprintf('%s %.1f', chanLabs{i}, chanMed(i, b)), nb, 'UniformOutput', false), ', '));
    end
    fprintf('   %-8s                               %5.1f %5.1f %5.1f   %4.2f   %5.1f%-2s   %s\n', chanLabs{c}, chanMed(c,:), chanExcess(c), chanRMS(c,1), mark{1 + ismember(c, flagC)}, nbStr);
end
if isempty(flagT)
    fprintf('No trials flagged.\n');
else
    fprintf('Flagged trials, CURRENT numbering: %s\n', mat2str(flagT'));
    fprintf('Same trials in the recording''s numbering -> add to to_reject in subject_EEG_cleaning for ''%s'' (keep the existing ones):\n   %s\n', ...
        o.cleanKey, mat2str(origReject(:)'));
end
if isempty(flagC)
    fprintf('No channels above threshold.\n');
else
    fprintf('Channels above threshold (candidates for to_interp; check with pop_prop first): %s\n', strjoin(chanLabs(flagC), ', '));
end

%% ---- attribution and verdict ----
% Attribution: recompute every trial's RMS without a channel (same thresholds) and count how many of the
% flagged trials stop being flagged. Verdict order: persistently high channels first (interpolate them,
% whatever the flags say), then "all flags marginal" (stop), then concentrated vs diffuse trial flags.
attribution = struct('channel', {{}}, 'cleared', [], 'clearedAll', NaN, 'top', {{}}, 'clearedTop', NaN);
verdict = '';
if isempty(flagT)
    if ~isempty(stuckCh)
        verdict = sprintf('no trials flagged, but channel(s) %s are persistently high (>= %.2f x line): interpolate them', ...
            strjoin(chanLabs(stuckCh), ', '), o.chanInterpThr);
    else
        verdict = 'nothing flagged: done';
    end
    fprintf('   -> %s\n', verdict);
elseif isempty(flagC)
    worst = max(excess(flagT));
    if worst < 1.10, verdict = sprintf('all flags marginal (worst x thr %.2f): chance-level tail, stop here', worst);
    else,            verdict = 'no channel above threshold: the flagged trials are bad on their own, reject the clear ones';
    end
    fprintf('   -> %s\n', verdict);
else
    allCh = 1:nCh;
    fprintf('Attribution: of the %d flagged trials, how many would NOT be flagged without ...\n', numel(flagT));
    cleared = zeros(numel(flagC), 1);
    for k = 1:numel(flagC)
        f = local_trialflags(Rb, setdiff(allCh, flagC(k)), trialThr, o.trialThr_uV, o.flagBands);
        cleared(k) = sum(~f(flagT));
        fprintf('   %-8s %3d of %d\n', chanLabs{flagC(k)}, cleared(k), numel(flagT));
    end
    f = local_trialflags(Rb, setdiff(allCh, flagC'), trialThr, o.trialThr_uV, o.flagBands);
    clearedAll = sum(~f(flagT));
    [~, ci] = sort(cleared, 'descend');
    top = flagC(ci(1:min(2, end)));                                   % the one or two most responsible channels
    f2  = local_trialflags(Rb, setdiff(allCh, top'), trialThr, o.trialThr_uV, o.flagBands);
    clearedTop = sum(~f2(flagT));
    worst = max(excess(flagT));
    if ~isempty(stuckCh)
        verdict = sprintf('persistently high channel(s) %s (median over trials >= %.2f x line): interpolate them, then re-screen', ...
            strjoin(chanLabs(stuckCh), ', '), o.chanInterpThr);
    elseif worst < 1.10
        verdict = sprintf('all flags marginal (worst x thr %.2f): chance-level tail, stop here', worst);
    elseif cleared(ci(1)) >= 0.25 * numel(flagT) || clearedTop >= 0.5 * numel(flagT)
        verdict = sprintf('concentrated: interpolating %s would clear %d of %d, re-screen after', strjoin(chanLabs(top), ' + '), clearedTop, numel(flagT));
    else
        verdict = 'diffuse over several channels and none persistently high: reject the clear trials, do not interpolate';
    end
    fprintf('   all %d together: %d of %d\n   -> %s\n', numel(flagC), clearedAll, numel(flagT), verdict);
    attribution = struct('channel', {chanLabs(flagC)}, 'cleared', cleared, 'clearedAll', clearedAll, ...
                         'top', {chanLabs(top)}, 'clearedTop', clearedTop);
end

%% ---- figure 1: channels x trials, first flagging band ----
R = Rb{showBands(1)};
figure('Name', sprintf('%s RMS channel x trial%s', subjectID, local_sfx(o.label)), 'Units', 'normalized', 'Position', [0.02 0.06 0.96 0.86]);
imagesc(R); cb = colorbar; ylabel(cb, 'RMS (\muV)', 'FontSize', fsL);
v = sort(R(:)); caxis([0 v(ceil(0.99 * numel(v)))]);           % clip at the 99th percentile: a few huge pops must not flatten the image
set(gca, 'YTick', 1:nCh, 'YTickLabel', chanLabs, 'FontSize', fsK, 'TickLength', [0 0]);
xlabel('trial (current numbering)', 'FontSize', fsL); ylabel('channel', 'FontSize', fsL);

title({sprintf('%s: RMS per channel and trial, %s', subjectID, bandName{showBands(1)}), ...
       'Horizontal stripe = interpolate channel, vertical stripe = reject trial; strips = environment / run and effort per trial'}, ...
       'FontSize', fsT, 'Interpreter', 'none');
set(gca, 'Position', [0.06 0.07 0.86 0.78]);                                                         % free the top of the window
set(get(gca, 'Title'), 'Units', 'normalized', 'Position', [0.5 1.04 0], 'VerticalAlignment', 'bottom');   % lift the whole title block

hold on
% strips above the rows: environment / run and effort level, from each epoch's sound code
yEnv = [-1.55 -1.05]; yEff = [-0.95 -0.45];
local_strip(epochEnv, yEnv, struct('training', [0.55 0.55 0.55], 'CP', [0.90 0.55 0.15], 'OB', [0.50 0.35 0.70]), nT);
local_strip(epochEffort, yEff, struct('LOW', [0.2 0.3 0.5], 'HIGH', [0.3 0.5 0.3]), nT);
text(0.3, mean(yEnv), 'env / run ', 'HorizontalAlignment', 'right', 'FontSize', fsK, 'Clipping', 'off');
text(0.3, mean(yEff), 'effort ',    'HorizontalAlignment', 'right', 'FontSize', fsK, 'Clipping', 'off');
ylim([-1.7 nCh + 0.5]);
plot(flagT, -1.95 * ones(size(flagT)), 'rv', 'MarkerFaceColor', 'r', 'MarkerSize', 7, 'Clipping', 'off');
plot((nT+1)*ones(size(flagC)), flagC, 'r<', 'MarkerFaceColor', 'r', 'MarkerSize', 7, 'Clipping', 'off');
hold off

%% ---- figure 2: one row per flagging band ----
nRows = numel(showBands);
figure('Name', sprintf('%s RMS by band%s', subjectID, local_sfx(o.label)), 'Units', 'normalized', 'Position', [0.02 0.06 0.96 0.86]);
for r = 1:nRows
    b = showBands(r);

    [v, ord] = sort(chanMed(:,b)); f = v > chanThr(b);
    subplot(nRows, 3, 3*r-2); bar(v, 'FaceColor', [0.3 0.5 0.8]); hold on
    if any(f), bar(find(f), v(f), 'FaceColor', [0.85 0.25 0.2]); end
    yline(chanThr(b), '--k', 'LineWidth', 1.5); hold off
    set(gca, 'XTick', 1:nCh, 'XTickLabel', chanLabs(ord), 'XTickLabelRotation', 90, 'FontSize', fsK);
    title(sprintf('Channels, median RMS over trials, %s', bandName{b}), 'FontSize', fsT);
    ylabel('\muV', 'FontSize', fsL); xlabel('channel, sorted', 'FontSize', fsL);

    [v, ord] = sort(trialRMS(:,b)); f = v > trialThr(b); if b == 1, f = f | capT(ord); end
    subplot(nRows, 3, 3*r-1); bar(v, 'FaceColor', [0.3 0.5 0.8]); hold on
    if any(f), bar(find(f), v(f), 'FaceColor', [0.85 0.25 0.2]); end
    yline(trialThr(b), '--k', 'LineWidth', 1.5);
    if b == 1, yline(o.trialThr_uV, ':r', 'LineWidth', 1.5); end
    hold off
    set(gca, 'XTick', 1:nT, 'XTickLabel', string(ord), 'XTickLabelRotation', 90, 'FontSize', fsK);
    title(sprintf('Trials by RMS, %s', bandName{b}), 'FontSize', fsT);
    ylabel('\muV', 'FontSize', fsL); xlabel('trial, current numbering, sorted', 'FontSize', fsL);

    subplot(nRows, 3, 3*r);
    lim = [min(chanMed(:,b)) max(chanMed(:,b))]; if lim(2) <= lim(1), lim = lim(1) + [0 1]; end
    if isempty(flagC), topoplot(chanMed(:,b), EEG.chanlocs(eegCh), 'electrodes', 'on', 'maplimits', lim);
    else,              topoplot(chanMed(:,b), EEG.chanlocs(eegCh), 'electrodes', 'on', 'maplimits', lim, 'emarker2', {flagC', 'o', 'r', 9, 1.5});
    end
    title(sprintf('Median RMS %s', bandName{b}), 'FontSize', fsT);
    cb = colorbar; ylabel(cb, '\muV', 'FontSize', fsL); set(cb, 'FontSize', fsK);
end

chk = struct('flagT', flagT, 'flagC', flagC, 'stuckCh', stuckCh, 'origReject', origReject(:)', 'excess', excess, ...
    'verdict', verdict, 'attribution', attribution, 'chanLabs', {chanLabs}, ...
    'trialRMS', trialRMS, 'chanMed', chanMed, 'chanRMS', chanRMS, 'trialThr', trialThr, 'chanThr', chanThr, ...
    'cap', o.trialThr_uV, 'bandName', {bandName}, 'flagBands', o.flagBands, ...
    'epochCode', epochCode, 'epochEffort', epochEffort, 'epochEnv', epochEnv);
end

function f = local_trialflags(Rb, keepCh, trialThr, cap, flagBands)
% trial flags recomputed over a subset of channels, with the thresholds held fixed
tr = zeros(size(Rb{1}, 2), 3);
for b = 1:3, tr(:,b) = sqrt(mean(Rb{b}(keepCh,:).^2, 1))'; end
f = any(tr(:, flagBands) > trialThr(flagBands), 2) | tr(:,1) > cap;
end

function Y = local_filt(X, srate, type, fc, order)
% zero-phase Butterworth (filtfilt), applied to every epoch on its own. X: chan x time x trial.
[b, a] = butter(order, fc / (srate/2), type);
Y = zeros(size(X));
for k = 1:size(X, 3)
    Y(:,:,k) = filtfilt(b, a, X(:,:,k)')';
end
end

function [code, effort, env] = local_epoch_labels(EEG)
% sound-onset code nearest t = 0 of every epoch (SOUND_ONSET = 70 + combo), and what it says:
% effort (71-73 LOW, 74-76 HIGH) and environment (71/74 training RANDOM, 72/75 changepoint, 73/76 oddball)
nT = EEG.trials; code = nan(nT, 1);
if isfield(EEG, 'epoch') && numel(EEG.epoch) == nT
    for k = 1:nT
        types = EEG.epoch(k).eventtype;    if ~iscell(types), types = {types}; end
        lats  = EEG.epoch(k).eventlatency; if iscell(lats),  lats  = cell2mat(lats); end
        if numel(lats) ~= numel(types), continue; end
        c = cellfun(@(t) str2double(char(string(t))), types);
        isSnd = ismember(c, 71:76);
        if any(isSnd), idx = find(isSnd); [~, j] = min(abs(lats(idx))); code(k) = c(idx(j)); end
    end
end
effort = strings(nT, 1); env = strings(nT, 1);
effort(ismember(code, [71 72 73])) = "LOW";  effort(ismember(code, [74 75 76])) = "HIGH";
env(ismember(code, [71 74])) = "training";   env(ismember(code, [72 75])) = "CP";   env(ismember(code, [73 76])) = "OB";
end

function local_strip(lab, yr, cmap, nT)
% one coloured patch per run of identical labels (x = trial), label text on the wide ones
lab = string(lab(:)');
if isempty(lab) || all(lab == ""), return; end
k = 1;
while k <= nT
    j = k;
    while j < nT && lab(j + 1) == lab(k), j = j + 1; end
    if lab(k) ~= "" && isfield(cmap, char(lab(k)))
        patch([k - 0.5, j + 0.5, j + 0.5, k - 0.5], [yr(1) yr(1) yr(2) yr(2)], cmap.(char(lab(k))), 'EdgeColor', 'none', 'Clipping', 'off');
        if (j - k + 1) >= 0.04 * nT
            text((k + j) / 2, mean(yr), char(lab(k)), 'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', ...
                 'FontSize', 9, 'Color', 'w', 'FontWeight', 'bold', 'Clipping', 'off');
        end
    end
    k = j + 1;
end
end

function nb = local_neighbours(chanlocs, c, n)
% the n nearest electrodes to channel c by 3-D position (empty when positions are missing)
nb = [];
P = nan(numel(chanlocs), 3);
for i = 1:numel(chanlocs)
    if isfield(chanlocs, 'X') && ~isempty(chanlocs(i).X) && ~isempty(chanlocs(i).Y) && ~isempty(chanlocs(i).Z)
        P(i, :) = [chanlocs(i).X, chanlocs(i).Y, chanlocs(i).Z];
    end
end
if any(isnan(P(c, :))), return; end
d = sqrt(sum((P - P(c, :)).^2, 2));
d(c) = Inf; d(any(isnan(P), 2)) = Inf;
[~, o] = sort(d);
nb = o(1:min(n, sum(isfinite(d))))';
end

function s = local_sfx(label)
if isempty(label), s = ''; else, s = [' (' label ')']; end
end
