function hb = effort_eeg_heartbeat(EEG, paths, varargin)
%EFFORT_EEG_HEARTBEAT  R-peaks, T-end and systole/diastole from the ECG channel (step 3b).
%
%   hb = effort_eeg_heartbeat(EEG, paths)
%   hb = effort_eeg_heartbeat(EEG, paths, 'lpHz', 40, 'notchHz', 60, 'flip', 'auto', ...
%                             'plotStart', [], 'plotSec', 20, 'fontSize', 14, 'save', true)
%
%   EEG    the continuous recording as it stands at the end of step 3 (high-passed, all
%          channels, nothing epoched)
%   paths  from effort_auditory_paths: paths.ecgToolboxDir (root folder of the
%          Petzschner-lab ecg-toolbox), paths.eegHeartbeats (.mat written here),
%          paths.eegHeartbeatsFig (.png of the QC figure)
%
% Runs the ecg-toolbox pipeline (runEcgAnalysis) on the ECG channel: Pan-Tompkins R-peak
% detection, T-peak, trapezium T-end (Vazquez-Seisdedos 2011), ectopic and missed beats.
% Systole = R-peak to T-end, the toolbox default ('rToTEnd'); the function refuses any
% other setting so the labels match the other project.
%
% The copy handed to the toolbox is cleaned for detection only; the ECG channel in EEG is
% left as it is. Cleaning: notch at notchHz and 2*notchHz (the line noise the devices put
% on the ECG), zero-phase Butterworth low-pass at lpHz, and the polarity is flipped when
% the R-peaks point down ('flip','auto' = sign of the skewness of the 5 Hz high-passed
% copy; force it with 'flip', true/false if the QC figure shows the wrong side).
%
% Output hb (saved to paths.eegHeartbeats):
%   .R, .Rsec       R-peak of every beat, latency in samples (1-based, continuous frame)
%                   and in seconds from the start of the recording
%   .TEnd, .TPeak   T-end and T-peak latency per beat (samples; NaN where none was found)
%   .rr             RR interval from each beat to the next (ms; NaN for the last beat)
%   .sysMs          systole duration, R to T-end (ms; NaN where no T-end)
%   .valid          logical per beat; false = ectopic by the toolbox's RR / RT criteria
%   .missedGapIdx   beats followed by a gap >= 1.8x the median RR (a beat was likely missed)
%   .srate, .pnts   of the recording; effort_eeg_hbevents refuses an EEG that differs
%   .ecgChan        label and index of the ECG channel; .flipped, .skewness, .notchHz, .lpHz
%   .summary        the numbers printed at the end
%   .results        the toolbox results struct without its per-sample vectors
%   .prov           toolbox folder (+ git commit when available), MATLAB version, date
%
% QC figure: 20 s of ECG with R-peaks (green triangles, red = ectopic), T-end (blue
% squares) and systole shaded; heart rate over the recording with ectopic beats and long
% gaps marked; RR and systole-duration histograms; the R-locked ECG average with the
% median T-end. Look at it before step 4.

tStart = tic;
opt = struct('lpHz', 40, 'notchHz', 60, 'flip', 'auto', 'plotStart', [], ...
             'plotSec', 20, 'fontSize', 14, 'save', true);
for i = 1:2:numel(varargin)
    assert(isfield(opt, varargin{i}), 'effort_eeg_heartbeat: unknown option ''%s''.', varargin{i});
    opt.(varargin{i}) = varargin{i + 1};
end
assert(EEG.trials == 1, 'effort_eeg_heartbeat: continuous data expected (end of step 3).');
assert(isfield(paths, 'eegHeartbeats') && isfield(paths, 'eegHeartbeatsFig'), ...
    'effort_eeg_heartbeat: add paths.eegHeartbeats and paths.eegHeartbeatsFig to effort_auditory_paths.');
[~, tag] = fileparts(paths.eegHeartbeats);
fs  = double(EEG.srate);
nyq = fs / 2;

% ---- ECG channel ---------------------------------------------------------
chanType = cellfun(@(t) char(string(t)), {EEG.chanlocs.type}, 'UniformOutput', false);
ecgIdx   = find(strcmpi(chanType, 'ECG'));
if isempty(ecgIdx)
    ecgIdx = 64;
    warning('effort_eeg_heartbeat:noType', 'No channel typed ECG; using channel 64 (%s).', ...
            EEG.chanlocs(64).labels);
end
assert(numel(ecgIdx) == 1, 'effort_eeg_heartbeat: %d channels typed ECG, expected exactly one.', numel(ecgIdx));
ecgLabel = EEG.chanlocs(ecgIdx).labels;
ecgRaw   = double(EEG.data(ecgIdx, :));
assert(all(isfinite(ecgRaw)), 'effort_eeg_heartbeat: the ECG channel has NaN or Inf samples.');
fprintf('effort_eeg_heartbeat %s: ECG = channel %d (%s), %.1f min at %g Hz\n', ...
        tag, ecgIdx, ecgLabel, numel(ecgRaw) / fs / 60, fs);

% ---- clean a copy for detection -----------------------------------------
ecgClean = ecgRaw;
if ~isempty(opt.notchHz) && opt.notchHz > 0
    for f = opt.notchHz * [1 2]
        if f + 3 < 0.95 * nyq
            [b, a]   = butter(2, [f - 2, f + 2] / nyq, 'stop');
            ecgClean = filtfilt(b, a, ecgClean);
        end
    end
end
if ~isempty(opt.lpHz) && opt.lpHz > 0
    assert(opt.lpHz < 0.95 * nyq, 'effort_eeg_heartbeat: lpHz must be below the Nyquist frequency.');
    [b, a]   = butter(4, opt.lpHz / nyq, 'low');
    ecgClean = filtfilt(b, a, ecgClean);
end
varRemovedPct = 100 * (1 - var(ecgClean) / var(ecgRaw));

% polarity: the toolbox snaps R-peaks to the maximum and searches the T-wave as a
% maximum, so the R-peaks must point up; the 5 Hz high-passed ECG is strongly
% right-skewed when they do and left-skewed when they do not
[b, a] = butter(2, 5 / nyq, 'high');
x  = filtfilt(b, a, ecgClean);
x  = x - mean(x);
sk = mean(x.^3) / mean(x.^2)^1.5;
if ischar(opt.flip) || isstring(opt.flip)
    assert(strcmpi(opt.flip, 'auto'), 'effort_eeg_heartbeat: ''flip'' must be ''auto'', true or false.');
    flipped = sk < 0;
else
    flipped = logical(opt.flip);
end
if flipped, ecgClean = -ecgClean; end
fprintf('  cleaning removed %.1f%% of the variance; skewness %+.2f -> polarity %s\n', ...
        varRemovedPct, sk, local_tern(flipped, 'FLIPPED (R-peaks pointed down)', 'kept'));
if abs(sk) < 0.5
    warning('effort_eeg_heartbeat:polarity', ['Polarity is ambiguous (|skewness| < 0.5). Check the ' ...
        'R-locked average in the QC figure; force ''flip'', true or false if it points down.']);
end

% ---- ecg-toolbox ----------------------------------------------------------
assert(isfield(paths, 'ecgToolboxDir') && isfolder(paths.ecgToolboxDir), ...
    'effort_eeg_heartbeat: paths.ecgToolboxDir must be the root folder of the ecg-toolbox.');
addpath(paths.ecgToolboxDir);
cfg = ecgPipelineConfig();                     % adds the toolbox subfolders to the path
local_shadowcheck(paths.ecgToolboxDir);
if isfield(cfg, 'systoleDefinition')
    assert(strcmpi(cfg.systoleDefinition, 'rToTEnd'), ...
        'effort_eeg_heartbeat: ecgPipelineConfig sets systoleDefinition = %s; this pipeline uses rToTEnd.', ...
        cfg.systoleDefinition);
end
tb  = struct('ecg', ecgClean(:)', 'samplingrate', fs, 'time', (0:numel(ecgClean) - 1) / fs);
res = runEcgAnalysis(tb, struct('showPlots', false));
if isfield(res, 'options') && isfield(res.options, 'systoleDefinition')
    assert(strcmpi(res.options.systoleDefinition, 'rToTEnd'), ...
        'effort_eeg_heartbeat: the toolbox ran with systoleDefinition = %s, expected rToTEnd.', ...
        res.options.systoleDefinition);
end

% ---- per-beat tables ------------------------------------------------------
R = double(res.idxRPeak(:)');
M = numel(R);
assert(M > 10 && all(diff(R) > 0), 'effort_eeg_heartbeat: the toolbox returned %d R-peaks.', M);
TEnd  = local_pad(res.idxTEnd,  M);
TPeak = local_pad(res.idxTPeak, M);
valid = true(1, M);
if isfield(res, 'isValidBeat')
    v = logical(res.isValidBeat(:)');
    n = min(M, numel(v));
    valid(1:n) = v(1:n);
end
rr    = [diff(R), NaN] / fs * 1e3;
sysMs = (TEnd - R) / fs * 1e3;
bad   = ~isnan(TEnd) & (TEnd <= R | TEnd >= [R(2:end), Inf]);
if any(bad)
    warning('effort_eeg_heartbeat:tend', '%d T-ends fell outside their own cycle and were set to NaN.', sum(bad));
    TEnd(bad) = NaN;  sysMs(bad) = NaN;
end
missedGapIdx = [];
if isfield(res, 'missedBeats') && isfield(res.missedBeats, 'gapIndex')
    missedGapIdx = double(res.missedBeats.gapIndex(:)');
end

% our rule (sample <= T-end -> systole) against the toolbox's own per-sample label
if isfield(res, 'isSystole') && numel(res.isSystole) == numel(ecgClean)
    ks   = find(~isnan(TEnd(1:M - 1)));
    ks   = ks(1:max(1, floor(numel(ks) / 500)):end);
    nMis = 0;  nTot = 0;
    for k = ks
        n      = R(k):(R(k + 1) - 1);
        mine   = n <= TEnd(k);
        theirs = logical(res.isSystole(n));
        nMis   = nMis + sum(mine(:) ~= theirs(:));
        nTot   = nTot + numel(n);
    end
    if nMis > numel(ks)
        error(['effort_eeg_heartbeat: the systole rule (sample <= T-end) disagrees with results.isSystole ' ...
               'on %d of %d samples in %d cycles; the toolbox convention changed, check computeCardiacPhase.m.'], ...
              nMis, nTot, numel(ks));
    elseif nMis > 0
        fprintf('  note: systole rule differs from results.isSystole on %d of %d samples (boundary convention).\n', nMis, nTot);
    end
end

% ---- summary --------------------------------------------------------------
S = struct();
S.nBeats        = M;
S.minutes       = numel(ecgClean) / fs / 60;
S.medRRms       = median(rr(valid), 'omitnan');
S.medHRbpm      = 60e3 / S.medRRms;
S.pctEctopic    = 100 * mean(~valid);
S.nMissedGaps   = numel(missedGapIdx);
S.pctTEnd       = 100 * mean(~isnan(TEnd(1:M - 1)));
S.medSysMs      = median(sysMs(valid), 'omitnan');
S.medSysFrac    = median(sysMs(valid) ./ rr(valid), 'omitnan');
S.pctRROutside  = 100 * mean(rr(valid) < 400 | rr(valid) > 1500, 'omitnan');
S.flipped       = flipped;
S.skewness      = sk;
S.varRemovedPct = varRemovedPct;
fprintf(['  %d beats in %.1f min | median RR %.0f ms (%.0f bpm) | %.1f%% ectopic | %d long gaps | ' ...
         'T-end on %.1f%% of beats, median systole %.0f ms (%.2f of RR) | RR outside 400-1500 ms: %.1f%%\n'], ...
        S.nBeats, S.minutes, S.medRRms, S.medHRbpm, S.pctEctopic, S.nMissedGaps, S.pctTEnd, ...
        S.medSysMs, S.medSysFrac, S.pctRROutside);

% ---- assemble, save -------------------------------------------------------
hb = struct();
hb.R            = R;
hb.Rsec         = (R - 1) / fs;
hb.TEnd         = TEnd;
hb.TPeak        = TPeak;
hb.rr           = rr;
hb.sysMs        = sysMs;
hb.valid        = valid;
hb.missedGapIdx = missedGapIdx;
hb.srate        = fs;
hb.pnts         = EEG.pnts;
hb.ecgChan      = struct('label', ecgLabel, 'index', ecgIdx);
hb.flipped      = flipped;
hb.skewness     = sk;
hb.notchHz      = opt.notchHz;
hb.lpHz         = opt.lpHz;
hb.systoleDefinition = 'rToTEnd';
hb.summary      = S;
hb.opt          = opt;
hb.results      = rmfield(res, intersect(fieldnames(res), {'ecg', 'myTime', 'phase', 'isSystole'}));
hb.prov         = struct('toolboxDir', paths.ecgToolboxDir, 'toolboxCommit', local_gitcommit(paths.ecgToolboxDir), ...
                         'matlab', version, 'date', char(datetime('now')), 'function', mfilename('fullpath'));
if opt.save
    save(paths.eegHeartbeats, 'hb');
    fprintf('  saved %s\n', paths.eegHeartbeats);
end

% ---- QC figure ------------------------------------------------------------
fig = local_qcfigure(ecgRaw, ecgClean, hb, opt, tag);
if opt.save
    drawnow;
    print(fig, paths.eegHeartbeatsFig, '-dpng', '-r110');
    fprintf('  QC figure %s\n', paths.eegHeartbeatsFig);
end
fprintf('  done in %.0f s\n', toc(tStart));
end

% ==========================================================================
function fig = local_qcfigure(ecgRaw, ecgClean, hb, opt, tag)
fs = hb.srate;  R = hb.R;  TEnd = hb.TEnd;  valid = hb.valid;  S = hb.summary;
t   = (0:numel(ecgClean) - 1) / fs;
tR  = (R - 1) / fs;
tT  = (TEnd - 1) / fs;
sgn = 1 - 2 * hb.flipped;
fig = figure('Name', [tag ' QC'], 'Color', 'w', 'Units', 'normalized', 'OuterPosition', [0 0 1 1]);

% 1. excerpt
if isempty(opt.plotStart), t0 = max(0, t(end) / 2 - opt.plotSec / 2); else, t0 = opt.plotStart; end
w  = t >= t0 & t < t0 + opt.plotSec;
ax = subplot(3, 3, 1:3);  hold(ax, 'on');
yl = [min(ecgClean(w)), max(ecgClean(w))];  yl = yl + 0.15 * diff(yl) * [-1 1];
kb = find(tR >= t0 & tR < t0 + opt.plotSec);
for k = kb
    if ~isnan(TEnd(k))
        patch(ax, [tR(k) tT(k) tT(k) tR(k)], [yl(1) yl(1) yl(2) yl(2)], [0.35 0.6 1], ...
              'FaceAlpha', 0.18, 'EdgeColor', 'none');
    end
end
plot(ax, t(w), sgn * ecgRaw(w), 'Color', [0.82 0.82 0.82]);
plot(ax, t(w), ecgClean(w), 'k');
plot(ax, tR(kb), ecgClean(R(kb)), '^', 'Color', [0 0.6 0], 'MarkerFaceColor', [0 0.6 0], 'MarkerSize', 7);
kv = kb(~valid(kb));
plot(ax, tR(kv), ecgClean(R(kv)), '^', 'Color', 'r', 'MarkerFaceColor', 'r', 'MarkerSize', 7);
kt = kb(~isnan(TEnd(kb)));
plot(ax, tT(kt), ecgClean(TEnd(kt)), 's', 'Color', [0 0.3 0.9], 'MarkerFaceColor', [0 0.3 0.9], 'MarkerSize', 6);
xlim(ax, [t0, t0 + opt.plotSec]);  ylim(ax, yl);
xlabel(ax, 'time (s)');  ylabel(ax, '\muV');
title(ax, sprintf(['%s   ECG %s (ch %d): grey raw, black cleaned (notch %g Hz, LP %g Hz)%s; ' ...
                   'R-peaks green (ectopic red), T-end blue squares, systole shaded'], ...
      tag, hb.ecgChan.label, hb.ecgChan.index, opt.notchHz, opt.lpHz, ...
      local_tern(hb.flipped, ', polarity flipped', '')), 'Interpreter', 'none');

% 2. heart rate over the recording
ax = subplot(3, 3, 4:6);  hold(ax, 'on');
hr = 60e3 ./ hb.rr;
plot(ax, tR / 60, hr, '-', 'Color', [0.35 0.35 0.35]);
plot(ax, tR(~valid) / 60, hr(~valid), '.', 'Color', 'r', 'MarkerSize', 12);
for g = hb.missedGapIdx
    xline(ax, tR(g) / 60, ':', 'Color', [0.95 0.5 0], 'LineWidth', 1.2);
end
hrOk = hr(valid & ~isnan(hr));
ylim(ax, [max(30, local_pct(hrOk, 0.5) - 10), min(200, local_pct(hrOk, 99.5) + 10)]);
xlim(ax, [0, t(end) / 60]);
xlabel(ax, 'time (min)');  ylabel(ax, 'heart rate (bpm)');
title(ax, sprintf('heart rate per beat: %d beats, median %.0f bpm; %d ectopic (red), %d long gaps (orange)', ...
      S.nBeats, S.medHRbpm, sum(~valid), S.nMissedGaps));

% 3. RR histogram
ax = subplot(3, 3, 7);
histogram(ax, hb.rr(valid & ~isnan(hb.rr)), 60, 'FaceColor', [0.4 0.4 0.4]);
xlabel(ax, 'RR (ms)');  ylabel(ax, 'beats');
title(ax, sprintf('RR, valid beats: median %.0f ms', S.medRRms));

% 4. systole duration
ax = subplot(3, 3, 8);
histogram(ax, hb.sysMs(valid & ~isnan(hb.sysMs)), 60, 'FaceColor', [0.35 0.6 1]);
xlabel(ax, 'R to T-end (ms)');  ylabel(ax, 'beats');
title(ax, sprintf('systole: median %.0f ms = %.2f of RR; T-end on %.1f%% of beats', ...
      S.medSysMs, S.medSysFrac, S.pctTEnd));

% 5. R-locked ECG average
ax  = subplot(3, 3, 9);  hold(ax, 'on');
pre = round(0.25 * fs);  post = round(0.55 * fs);
ks  = find(valid & R > pre & R + post <= numel(ecgClean));
seg = zeros(numel(ks), pre + post + 1);
for i = 1:numel(ks)
    seg(i, :) = ecgClean(R(ks(i)) - pre : R(ks(i)) + post);
end
tt = (-pre:post) / fs * 1e3;
plot(ax, tt, mean(seg, 1), 'k', 'LineWidth', 1.5);
xline(ax, 0, '-', 'Color', [0 0.6 0]);
xline(ax, S.medSysMs, '--', 'Color', [0 0.3 0.9], 'LineWidth', 1.2);
xlim(ax, [tt(1), tt(end)]);
xlabel(ax, 'ms from R-peak');  ylabel(ax, '\muV');
title(ax, sprintf('ECG (%d valid beats); dashed = median T-end %.0f ms', numel(ks), S.medSysMs));

set(findall(fig, '-property', 'FontSize'), 'FontSize', opt.fontSize);
end

% --------------------------------------------------------------------------
function out = local_pad(x, M)
out = nan(1, M);
if isempty(x), return; end
x = double(x(:)');
n = min(M, numel(x));
out(1:n) = x(1:n);
end

function v = local_pct(x, p)
x = sort(x(~isnan(x)));
if isempty(x), v = NaN; return; end
v = x(max(1, min(numel(x), round(p / 100 * numel(x)))));
end

function local_shadowcheck(tbDir)
% warn if a toolbox folder shadows a MATLAB or EEGLAB function the pipeline uses
names = {'filtfilt', 'butter', 'pwelch', 'detrend', 'interp1', 'median', 'movmean', ...
         'eegfilt', 'pop_epoch', 'eeg_checkset', 'pop_select', 'topoplot', 'runica'};
for i = 1:numel(names)
    w = which(names{i}, '-all');
    if ~isempty(w) && startsWith(w{1}, tbDir)
        warning('effort_eeg_heartbeat:shadow', ...
                'The ecg-toolbox shadows %s (%s); remove that folder from the path.', names{i}, w{1});
    end
end
end

function c = local_gitcommit(d)
c = '';
try
    [st, out] = system(sprintf('git -C "%s" rev-parse --short HEAD', d));
    if st == 0, c = strtrim(out); end
catch
end
end

function out = local_tern(cond, a, b)
if cond, out = a; else, out = b; end
end
