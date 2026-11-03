function effort_eeg_icview(EEG, comps, varargin)
%EFFORT_EEG_ICVIEW  Map, activity image and spectrum of several ICA components in one figure (step 8).
%
%   effort_eeg_icview(EEG, [6 9 12 14 16 19])          one row per component, six per figure
%   effort_eeg_icview(EEG, 28)                         one component: pop_prop as before, plus a scroll
%                                                      of the component next to the pupil and gaze channels
%   effort_eeg_icview(EEG, comps, 'eyes', rec.eyes, 'cfa', rec.cfa, 'perFig', 6, 'freqRange', [1 60])
%
% Each row: the map (icawinv), the activity image (trials x time, in uV at the strongest electrode as
% in pop_prop, colour scale symmetric at the 98th percentile) and the power spectrum (pwelch, 2 s
% windows, dB). With 'eyes' and 'cfa', the outputs of effort_eeg_eyescore and effort_eeg_cfa_score, the
% row title carries the component's eye and cardiac scores.
%
% What to look for: a single rim electrode with a flat or rising spectrum above 20 Hz = muscle or
% contact (out); a 10 Hz peak with a falling spectrum and an interior map = brain (keep); a block of
% trials lit in the image = the stripe of the step 6 heat map; a sharp regular spike train in the
% scroll = a contact.

opt = struct('eyes', [], 'cfa', [], 'perFig', 6, 'freqRange', [1 60], 'fontSize', 11);
for i = 1:2:numel(varargin)
    assert(isfield(opt, varargin{i}), 'effort_eeg_icview: unknown option ''%s''.', varargin{i});
    opt.(varargin{i}) = varargin{i + 1};
end
assert(~isempty(EEG.icaweights), 'effort_eeg_icview: no ICA weights in the dataset.');
comps = comps(:)';
nC = size(EEG.icaweights, 1);
assert(all(comps >= 1 & comps <= nC), 'effort_eeg_icview: components must be between 1 and %d.', nC);

%% ---- one component: pop_prop + scroll with the eye channels ----
if numel(comps) == 1
    c = comps;
    pop_prop(EEG, 0, c, NaN, {'freqrange', opt.freqRange});
    lab = {EEG.chanlocs.labels};
    pup = 'L_PUPIL'; gz = 'L_GAZE_X';
    iP = find(strcmpi(lab, pup), 1);
    if isempty(iP) || all(isnan(EEG.data(iP, :))), pup = 'R_PUPIL'; gz = 'R_GAZE_X'; end   % the eye that recorded
    iP = find(strcmpi(lab, pup), 1); iG = find(strcmpi(lab, gz), 1);
    if ~isempty(iP) && ~isempty(iG)
        x = [eeg_getica(EEG, c); EEG.data(iP, :, :); EEG.data(iG, :, :)];
        x = x ./ std(x(:, :), 0, 2, 'omitnan');
        eegplot(x, 'srate', EEG.srate, 'winlength', 5, 'spacing', 5, 'limits', [EEG.xmin EEG.xmax] * 1000, ...
                'eloc_file', struct('labels', {sprintf('IC%d', c), pup, gz}), ...
                'title', sprintf('IC %d with %s and %s, each in SD units', c, pup, gz));
    end
    return;
end

%% ---- several: one row each ----
W  = EEG.icaweights * EEG.icasphere;
ic = EEG.icachansind; if isempty(ic), ic = 1:size(W, 2); end
X  = single(EEG.data(ic, :));                                   % all samples, once
fs = EEG.srate; times = EEG.times;
[b, a] = deal([]); %#ok<ASGLU>
nFig = ceil(numel(comps) / opt.perFig);
for f = 1:nFig
    cs = comps((f - 1) * opt.perFig + 1 : min(f * opt.perFig, numel(comps)));
    nR = numel(cs);
    figure('Name', sprintf('components %s', mat2str(cs)), 'Color', 'w', 'Units', 'normalized', 'OuterPosition', [0 0 1 1]);
    for r = 1:nR
        c   = cs(r);
        act = double(single(W(c, :)) * X) * sqrt(mean(EEG.icawinv(:, c).^2));   % uV at the strongest electrode
        A   = reshape(act, EEG.pnts, EEG.trials)';                                % trials x time

        ax = subplot(nR, 3, (r - 1) * 3 + 1);
        topoplot(EEG.icawinv(:, c), EEG.chanlocs(ic), 'electrodes', 'off');
        title(ax, sprintf('IC %d', c), 'FontSize', opt.fontSize + 3);

        ax = subplot(nR, 3, (r - 1) * 3 + 2);
        lim = local_pct(abs(A(:)), 98); if ~(lim > 0), lim = 1; end
        imagesc(ax, times, 1:EEG.trials, A); set(ax, 'YDir', 'normal'); caxis(ax, [-lim lim]);
        hold(ax, 'on'); xline(ax, 0, 'k'); hold(ax, 'off');
        cb = colorbar(ax); ylabel(cb, '\muV');
        ylabel(ax, 'trial'); if r == nR, xlabel(ax, 'ms from sound'); end
        title(ax, local_rowtitle(c, opt.eyes, opt.cfa), 'FontSize', opt.fontSize, 'Interpreter', 'none');

        ax = subplot(nR, 3, (r - 1) * 3 + 3);
        [pxx, fq] = pwelch(act, hamming(round(2 * fs)), round(fs), [], fs);
        m = fq >= opt.freqRange(1) & fq <= opt.freqRange(2);
        plot(ax, fq(m), 10 * log10(pxx(m)), 'r', 'LineWidth', 1.5); grid(ax, 'on'); xlim(ax, opt.freqRange);
        ylabel(ax, 'dB'); if r == nR, xlabel(ax, 'Hz'); end
        title(ax, 'spectrum', 'FontSize', opt.fontSize);
        set(ax, 'FontSize', opt.fontSize);
    end
end
end

function s = local_rowtitle(c, eyes, cfa)
s = sprintf('IC %d', c);
if ~isempty(eyes) && isfield(eyes, 'table')
    T = eyes.table; k = find(T.IC == c, 1);
    if ~isempty(k) && isfinite(T.best(k))
        s = sprintf('%s | eye: %s %.2f%s', s, strtok(char(T.kind{k}), ' ('), T.best(k), local_tern(T.flag(k), ' EYE', ''));
    end
end
if ~isempty(cfa) && isfield(cfa, 'table')
    T = cfa.table; k = find(T.IC == c, 1);
    if ~isempty(k)
        s = sprintf('%s | heart: |r| %.2f, ratio %.1f%s', s, abs(T.r(k)), T.rlockRatio(k), local_tern(T.flag(k), ' CARDIAC', ''));
    end
end
end

function v = local_pct(x, p)
x = sort(x(~isnan(x)));
if isempty(x), v = NaN; return; end
v = x(max(1, min(numel(x), round(p / 100 * numel(x)))));
end

function out = local_tern(cond, a, b)
if cond, out = a; else, out = b; end
end
