function T = localization_byrun(paths, varargin)
% LOCALIZATION_BYRUN  Localization accuracy per run, before any modelling.
%   Loads the per-run grip files (<id>_grip_training.mat, <id>_grip_session1.mat,
%   <id>_grip_session2.mat), keeps every delivered sound that has a localization report and makes:
%     Figure 1  report vs true location, one panel per run on identical axes;
%               colour = effort, hollow marker = feedback trial
%     Figure 2  binned view: median report per bin of the true location (bars = IQR) for all runs
%               on one axis, and box plots of the signed error (report - true) per bin, grouped by run
%     Figure 3  training run only: first vs second half (or block 1 vs 2), to see learning with feedback
%   and prints shape tests per run (slope of report on true over the whole range, slopes in the
%   left / centre / right thirds, the cubic term (negative = compressive = sigmoidal), the local
%   slope at the centre and at the ends, the bias and the spread in the outer bins against the centre)
%   and a discriminability table: d' between neighbouring bins per run and for the sessions pooled,
%   with the usable range where d' per 15 deg is at least 1 (saved as <id>_localization_dprime.csv).
%
%   Sign convention: error = report - true (deg). At true = 90 a positive error is toward the centre,
%   at true = 270 a negative error is toward the centre.
%   (analyze_auditory_perceptual_bias uses the opposite sign, true - reported.)
%
% Usage
%   T = localization_byrun(paths)
%   T = localization_byrun(paths, 'gripDir', '/folder/with/the/grip/files')
%   T = localization_byrun(paths, 'files', {'.../sub002_grip_training.mat', ...
%                                          '.../sub002_grip_session1.mat', '.../sub002_grip_session2.mat'})
%   T = localization_byrun(paths, 'binWidth', 30)
% Output: table T (one row per run x bin), also written to <id>_localization_byrun_bins.csv and the
% three figures as PNG in paths.results.behavior.

%% ---------------- options (edit here) ----------------
opt.binWidth  = 20;                 % deg; bins of the true location over opt.range
opt.range     = [90 270];           % display angles used by the task
opt.minPerBin = 5;                  % bins with fewer trials are not drawn
opt.excludeDoubleSqueeze = true;    % drop trials with nSoundsPlayed > 1 when that field exists
opt.runTags     = {'training', 'session1', 'session2'};
opt.filePattern = '%s_grip_%s.mat'; % sprintf(opt.filePattern, subjectID, runTag)
% Column names in data.trials. Leave '' to auto-detect from the candidate lists in local_columns;
% the chosen names are printed, set them here if the guess is wrong.
opt.col.trueAngle = '';   % true sound location (deg)
opt.col.report    = '';   % reported location (deg)
opt.col.effort    = '';   % LOW / HIGH (optional)
opt.col.env       = '';   % RANDOM / CHANGEPOINT / ODDBALL (optional)
opt.col.feedback  = '';   % feedback shown on this trial, logical (optional)
opt.col.block     = '';   % block index (optional; training halves use it when there are two blocks)
opt.col.nSounds   = '';   % nSoundsPlayed (optional)

gripDir = ''; filesIn = {};
for k = 1:2:numel(varargin)
    switch lower(varargin{k})
        case 'gripdir',  gripDir = varargin{k+1};
        case 'files',    filesIn = varargin{k+1};
        case 'binwidth', opt.binWidth = varargin{k+1};
        otherwise, error('Unknown option "%s"', varargin{k});
    end
end

col.low  = [0.2 0.3 0.5]; col.high = [0.3 0.5 0.3]; col.unk = [0.55 0.55 0.55];

if isfield(paths, 'results') && isfield(paths.results, 'behavior')
    outDir = paths.results.behavior;
else
    outDir = pwd; warning('paths.results.behavior not found, saving to %s', outDir);
end
if ~exist(outDir, 'dir'), mkdir(outDir); end

%% ---------------- find and load the runs ----------------
[files, id] = local_find_files(paths, opt, gripDir, filesIn);

R = struct('tag', {}, 'env', {}, 'file', {}, 'trueAng', {}, 'report', {}, 'err', {}, ...
    'effort', {}, 'feedback', {}, 'hasFb', {}, 'block', {}, 'order', {});
for r = 1:numel(opt.runTags)
    if isempty(files{r})
        warning('%s: file %s not found, run skipped', opt.runTags{r}, sprintf(opt.filePattern, id, opt.runTags{r}));
        continue;
    end
    S  = load(files{r}, 'data');
    Tr = local_trials_table(S.data);
    cols = local_columns(Tr.Properties.VariableNames, opt.col, opt.runTags{r});

    trueAng = local_num(Tr.(cols.trueAngle));
    report  = local_num(Tr.(cols.report));
    n0      = numel(trueAng);
    keep    = isfinite(trueAng) & isfinite(report);
    nNoSound = sum(~isfinite(trueAng));
    nNoResp  = sum(isfinite(trueAng) & ~isfinite(report));
    nDbl = 0;
    if opt.excludeDoubleSqueeze && ~isempty(cols.nSounds)
        ns  = local_num(Tr.(cols.nSounds));
        dbl = ns > 1;
        nDbl = sum(dbl & keep);
        keep = keep & ~dbl;
    end
    % angles stored as -90..90 instead of display angles 90..270
    if any(keep) && all(abs(trueAng(keep)) <= 90.5) && all(abs(report(keep)) <= 90.5)
        trueAng = trueAng + 180; report = report + 180;
        fprintf('  %s: angles were in -90..90, shifted by +180 to the display convention\n', opt.runTags{r});
    end

    if any(keep)
        kk = find(keep, 3);
        fprintf('  %s: true %.1f..%.1f, report %.1f..%.1f, first rows (true, report): %s\n', opt.runTags{r}, ...
            min(trueAng(keep)), max(trueAng(keep)), min(report(keep)), max(report(keep)), mat2str([trueAng(kk) report(kk)], 4));
        if min([trueAng(keep); report(keep)]) < opt.range(1) - 1 || max([trueAng(keep); report(keep)]) > opt.range(2) + 1
            warning('%s: values outside %d..%d deg, so a wrong column was taken. Set opt.col.trueAngle / opt.col.report at the top of localization_byrun.m.\n  Columns of data.trials: %s', ...
                opt.runTags{r}, opt.range(1), opt.range(2), strjoin(Tr.Properties.VariableNames, ', '));
        end
    end

    eff = local_effort(Tr, cols.effort);
    env = local_env(Tr, cols.env);
    [fb, hasFb] = local_logical(Tr, cols.feedback);
    if isempty(cols.block), blk = nan(n0, 1); else, blk = local_num(Tr.(cols.block)); end

    envKept = env(keep); envKept = envKept(envKept ~= "?");
    if isempty(envKept)
        if strcmpi(opt.runTags{r}, 'training'), runEnv = "RANDOM"; else, runEnv = "?"; end
    else
        runEnv = mode(categorical(envKept));
        runEnv = string(runEnv);
    end

    R(end+1) = struct('tag', string(opt.runTags{r}), 'env', runEnv, 'file', files{r}, ...
        'trueAng', trueAng(keep), 'report', report(keep), 'err', report(keep) - trueAng(keep), ...
        'effort', eff(keep), 'feedback', fb(keep), 'hasFb', hasFb, 'block', blk(keep), ...
        'order', find(keep)); %#ok<AGROW>
    fprintf('  %s (%s): %d rows, %d with no sound, %d without a report, %d double squeezes dropped, %d trials kept, %d with feedback\n', ...
        opt.runTags{r}, runEnv, n0, nNoSound, nNoResp, nDbl, sum(keep), sum(fb(keep)));
end
if isempty(R), error('No run could be loaded for %s.', id); end
nR = numel(R);

%% ---------------- bins ----------------
edges = opt.range(1):opt.binWidth:opt.range(2);
if edges(end) < opt.range(2), edges(end+1) = opt.range(2); end
T = table();
for r = 1:nR
    Tb = local_binstats(R(r).trueAng, R(r).report, edges);
    Tb.run = repmat(R(r).tag, height(Tb), 1);
    Tb.env = repmat(R(r).env, height(Tb), 1);
    T = [T; Tb]; %#ok<AGROW>
end
T = T(:, [{'run', 'env'}, setdiff(T.Properties.VariableNames, {'run', 'env'}, 'stable')]);
csvFile = fullfile(outDir, sprintf('%s_localization_byrun_bins.csv', id));
writetable(T, csvFile);

%% ---------------- shape tests ----------------
fprintf('\nShape tests, %s (report on true location; slope 1 = veridical, cubic b3 < 0 = compressed at the ends)\n', id);
fprintf('%-10s %5s %12s %14s %14s %14s %18s %12s %10s %16s %16s\n', 'run', 'n', 'slope all', 'slope 90-150', '150-210', '210-270', ...
    'cubic b3 x1e5 [CI]', 'slope ctr', 'slope ends', 'bias outer L/R', 'IQR outer/centre');
for r = 1:nR
    local_print_shape(R(r).tag, R(r).trueAng, R(r).report, T(T.run == R(r).tag, :), opt);
end
fprintf('(bias outer = median error in the outermost bin on each side; IQR outer = pooled outer bins, centre = bins within 30 deg of 180)\n');

% feedback vs no feedback, where both exist
for r = 1:nR
    if R(r).hasFb && any(R(r).feedback) && any(~R(r).feedback)
        fb = R(r).feedback;
        after = false(size(fb)); after(2:end) = fb(1:end-1);
        fprintf('  %s feedback trials: n=%d median|err|=%.1f IQR=%.1f | no feedback: n=%d median|err|=%.1f IQR=%.1f | trial after feedback: n=%d median|err|=%.1f\n', ...
            R(r).tag, sum(fb), median(abs(R(r).err(fb))), iqr(R(r).err(fb)), ...
            sum(~fb), median(abs(R(r).err(~fb))), iqr(R(r).err(~fb)), sum(after), median(abs(R(r).err(after))));
    end
end

%% ---------------- discriminability: d' between neighbouring bins ----------------
% Are reports to neighbouring true-location bins reliably different?  d' = |mean_b - mean_a| / pooled SD,
% computed per run and for the two main sessions pooled.  Bias does not enter (it shifts both bins); only
% the local slope and the spread do.  In the sessions the prior pull adds spread, so those d' are lower
% bounds; the training run is cleaner but small.  Per-15-deg value = d' x 15 / binWidth (the smallest
% changepoint is 15 deg).  Rule of thumb: d' of 1 per step ~ 75% correct in a two-choice test.
fprintf('\nDiscriminability, %s: d'' between neighbouring %d-deg bins [68%% bootstrap interval], per-15-deg equivalent in parentheses\n', id, opt.binWidth);
D = table();
runsForD = [arrayfun(@(r) {R(r).tag, R(r).trueAng, R(r).report}, 1:nR, 'UniformOutput', false)];
isMain = [R.tag] ~= "training";
if sum(isMain) >= 2
    runsForD{end+1} = {"sessions pooled", vertcat(R(isMain).trueAng), vertcat(R(isMain).report)};
end
for k = 1:numel(runsForD)
    tag = runsForD{k}{1}; x = runsForD{k}{2}; y = runsForD{k}{3};
    bi = discretize(x, edges);
    fprintf('  %-16s', tag); usable = false(numel(edges) - 1, 1);
    for b = 1:numel(edges) - 2
        ya = y(bi == b); yb = y(bi == b + 1);
        if numel(ya) < opt.minPerBin || numel(yb) < opt.minPerBin
            fprintf(' %3d-%3d: %6s        ', edges(b), edges(b+2), 'n<5'); continue;
        end
        d = local_dprime(ya, yb);
        ci = local_dprime_boot(ya, yb, 1000);
        fprintf(' %3d-%3d: %4.1f [%3.1f,%3.1f] (%.1f)', edges(b), edges(b+2), d, ci(1), ci(2), d * 15 / opt.binWidth);
        if d * 15 / opt.binWidth >= 1, usable(b) = true; usable(b+1) = true; end
        D = [D; table(string(tag), edges(b), edges(b+1), edges(b+2), numel(ya), numel(yb), d, ci(1), ci(2), d * 15 / opt.binWidth, ...
            'VariableNames', {'run', 'binLo', 'binMid', 'binHi', 'nA', 'nB', 'dprime', 'ci16', 'ci84', 'dprimePer15'})]; %#ok<AGROW>
    end
    u = find(usable);
    if isempty(u), fprintf('\n  %-16s usable range (d'' per 15 deg >= 1): none\n', '');
    else, fprintf('\n  %-16s usable range (d'' per 15 deg >= 1): %d to %d deg\n', '', edges(u(1)), edges(u(end) + 1)); end
end
if height(D) > 0, writetable(D, fullfile(outDir, sprintf('%s_localization_dprime.csv', id))); end

%% ---------------- figure 1: scatter per run ----------------
f1 = figure('Position', [60 60 600*nR 780], 'Color', 'w', 'Visible', 'off');
for r = 1:nR
    subplot(1, nR, r); hold on;
    plot(opt.range, opt.range, 'k--', 'LineWidth', 1.2);
    for e = ["LOW", "HIGH", "?"]
        m = R(r).effort == e;
        if ~any(m), continue; end
        c  = local_effort_color(e, col);
        mf = m & ~R(r).feedback; mh = m & R(r).feedback;
        plot(R(r).trueAng(mf), R(r).report(mf), 'o', 'MarkerSize', 6, 'MarkerFaceColor', c, 'MarkerEdgeColor', 'k', 'LineWidth', 0.5);
        plot(R(r).trueAng(mh), R(r).report(mh), 'o', 'MarkerSize', 6, 'MarkerFaceColor', 'none', 'MarkerEdgeColor', c, 'LineWidth', 1.4);
    end
    axis([opt.range opt.range]); axis square; grid on; box on;
    xticks(opt.range(1):45:opt.range(2)); yticks(opt.range(1):45:opt.range(2));
    xlabel('True location (deg)', 'FontSize', 20); if r == 1, ylabel('Reported location (deg)', 'FontSize', 20); end
    title(sprintf('%s (%s), n = %d, feedback = %d', R(r).tag, R(r).env, numel(R(r).trueAng), sum(R(r).feedback)), 'Interpreter', 'none', 'FontSize', 22);
    set(gca, 'FontSize', 20);
    if r == nR
        h = gobjects(1, 3);
        h(1) = plot(nan, nan, 'o', 'MarkerFaceColor', col.low,  'MarkerEdgeColor', 'k');
        h(2) = plot(nan, nan, 'o', 'MarkerFaceColor', col.high, 'MarkerEdgeColor', 'k');
        h(3) = plot(nan, nan, 'o', 'MarkerFaceColor', 'none', 'MarkerEdgeColor', 'k', 'LineWidth', 1.4);
        legend(h, {'LOW effort', 'HIGH effort', 'feedback trial'}, 'Location', 'southeast', 'FontSize', 16);
    end
end
sgtitle(sprintf('%s: localization by run', id), 'Interpreter', 'none', 'FontSize', 22);
local_add_title_gap(f1, 70);
set(f1, 'PaperPositionMode', 'auto');
drawnow;
saveas(f1, fullfile(outDir, sprintf('%s_localization_byrun_scatter.png', id)));

%% ---------------- figure 2: bins ----------------
f2 = figure('Position', [60 60 2000 1150], 'Color', 'w', 'Visible', 'off');
runLabels = arrayfun(@(r) sprintf('%s (%s)', R(r).tag, R(r).env), 1:nR, 'UniformOutput', false);
runColors = cell2mat(arrayfun(@(r) local_env_color(R(r).env, r), (1:nR)', 'UniformOutput', false));

subplot(1, 2, 1); hold on;
plot(opt.range, opt.range, 'k--', 'LineWidth', 1.2);
hh = gobjects(1, nR);
for r = 1:nR
    rows = T.run == R(r).tag & T.n >= opt.minPerBin;
    hh(r) = errorbar(T.binCenter(rows), T.medReport(rows), T.medReport(rows) - T.q25Report(rows), ...
        T.q75Report(rows) - T.medReport(rows), '-o', 'Color', runColors(r, :), 'MarkerFaceColor', runColors(r, :), ...
        'LineWidth', 1.8, 'CapSize', 6, 'MarkerSize', 6);
end
axis([opt.range opt.range]); axis square; grid on; box on;
xticks(edges); yticks(opt.range(1):45:opt.range(2));
xlabel('True location, bin centre (deg)', 'FontSize', 23); ylabel('Reported location: median, bars = IQR (deg)', 'FontSize', 23);
title('Binned response', 'FontSize', 22);
legend(hh, runLabels, 'Location', 'northwest', 'FontSize', 16);
set(gca, 'FontSize', 23);

subplot(1, 2, 2); hold on;
binLabels = arrayfun(@(a, b) sprintf('%d-%d', a, b), edges(1:end-1), edges(2:end), 'UniformOutput', false);
allErr = []; allBin = []; allRun = strings(0, 1);
for r = 1:nR
    bi = discretize(R(r).trueAng, edges);
    ok = isfinite(bi);
    allErr = [allErr; R(r).err(ok)]; allBin = [allBin; bi(ok)]; %#ok<AGROW>
    allRun = [allRun; repmat(R(r).tag, sum(ok), 1)]; %#ok<AGROW>
end
drawn = false;
try
    xg = categorical(binLabels(allBin), binLabels);
    cg = categorical(cellstr(allRun), cellstr([R.tag]));
    boxchart(xg, allErr, 'GroupByColor', cg);
    colororder(gca, runColors);
    legend(runLabels, 'Location', 'northeast', 'FontSize', 16);
    drawn = true;
catch
end
if ~drawn   % fallback for older MATLAB: median with IQR bars, runs offset
    for r = 1:nR
        rows = T.run == R(r).tag & T.n >= opt.minPerBin;
        off  = (r - (nR + 1) / 2) * 0.22 * opt.binWidth;
        errorbar(T.binCenter(rows) + off, T.medErr(rows), T.medErr(rows) - T.q25Err(rows), T.q75Err(rows) - T.medErr(rows), ...
            'o', 'Color', runColors(r, :), 'MarkerFaceColor', runColors(r, :), 'LineWidth', 1.6, 'CapSize', 5);
    end
    xticks(T.binCenter(1:numel(binLabels))); xticklabels(binLabels); xlim(opt.range);
    legend(runLabels, 'Location', 'northeast', 'FontSize', 16);
end
yline(0, 'k--', 'LineWidth', 1.2);
xlabel('True location bin (deg)', 'FontSize', 23); ylabel('Report - true (deg); box = IQR, line = median', 'FontSize', 23);
title('Signed error per bin: toward the centre is positive at 90, negative at 270', 'FontSize', 22);
grid on; box on; set(gca, 'FontSize', 23);
sgtitle(sprintf('%s: binned localization', id), 'Interpreter', 'none', 'FontSize', 22);
local_add_title_gap(f2, 100);
set(f2, 'PaperPositionMode', 'auto');
drawnow;
saveas(f2, fullfile(outDir, sprintf('%s_localization_byrun_bins.png', id)));

%% ---------------- figure 3: training, first vs second half ----------------
it = find([R.tag] == "training", 1);
if ~isempty(it) && numel(R(it).trueAng) >= 2 * opt.minPerBin
    tr = R(it);
    bl = tr.block(isfinite(tr.block));
    if ~isempty(bl) && numel(unique(bl)) == 2
        first = tr.block == min(unique(bl)); labels = {'block 1', 'block 2'};
    else
        first = tr.order <= median(tr.order); labels = {'first half', 'second half'};
    end
    halfCol = [0.55 0.55 0.55; 0.10 0.10 0.10];
    f3 = figure('Position', [60 60 1300 780], 'Color', 'w', 'Visible', 'off');
    subplot(1, 2, 1); hold on;
    plot(opt.range, opt.range, 'k--', 'LineWidth', 1.2);
    plot(tr.trueAng(first),  tr.report(first),  'o', 'MarkerSize', 6, 'MarkerFaceColor', 'none', 'MarkerEdgeColor', halfCol(1, :), 'LineWidth', 1.3);
    plot(tr.trueAng(~first), tr.report(~first), 'o', 'MarkerSize', 6, 'MarkerFaceColor', halfCol(2, :), 'MarkerEdgeColor', 'k');
    axis([opt.range opt.range]); axis square; grid on; box on;
    xticks(opt.range(1):45:opt.range(2)); yticks(opt.range(1):45:opt.range(2));
    xlabel('True location (deg)', 'FontSize', 20); ylabel('Reported location (deg)', 'FontSize', 20);
    legend({'identity', sprintf('%s (n=%d)', labels{1}, sum(first)), sprintf('%s (n=%d)', labels{2}, sum(~first))}, 'Location', 'northwest', 'FontSize', 16);
    title('Training run: learning with feedback', 'FontSize', 22); set(gca, 'FontSize', 20);

    subplot(1, 2, 2); hold on;
    plot(opt.range, opt.range, 'k--', 'LineWidth', 1.2);
    fprintf('\nTraining run split (%s vs %s):\n', labels{1}, labels{2});
    fprintf('%-10s %5s %12s %14s %14s %14s %18s %12s %10s %16s %16s\n', 'half', 'n', 'slope all', 'slope 90-150', '150-210', '210-270', ...
        'cubic b3 x1e5 [CI]', 'slope ctr', 'slope ends', 'bias outer L/R', 'IQR outer/centre');
    for h = 1:2
        if h == 1, m = first; else, m = ~first; end
        Tb = local_binstats(tr.trueAng(m), tr.report(m), edges);
        rows = Tb.n >= opt.minPerBin;
        errorbar(Tb.binCenter(rows), Tb.medReport(rows), Tb.medReport(rows) - Tb.q25Report(rows), Tb.q75Report(rows) - Tb.medReport(rows), ...
            '-o', 'Color', halfCol(h, :), 'MarkerFaceColor', halfCol(h, :), 'LineWidth', 1.8, 'CapSize', 6);
        local_print_shape(string(labels{h}), tr.trueAng(m), tr.report(m), Tb, opt);
    end
    axis([opt.range opt.range]); axis square; grid on; box on; xticks(edges);
    xlabel('True location, bin centre (deg)', 'FontSize', 20); ylabel('Reported location: median, bars = IQR (deg)', 'FontSize', 20);
    legend({'identity', labels{1}, labels{2}}, 'Location', 'northwest', 'FontSize', 16);
    title('Binned, by half', 'FontSize', 22); set(gca, 'FontSize', 20);
    sgtitle(sprintf('%s: training run', id), 'Interpreter', 'none', 'FontSize', 22);
    local_add_title_gap(f3, 70);
    set(f3, 'PaperPositionMode', 'auto');
    drawnow;
    saveas(f3, fullfile(outDir, sprintf('%s_localization_training_halves.png', id)));
end

fprintf('\nSaved to %s:\n  %s_localization_byrun_scatter.png\n  %s_localization_byrun_bins.png\n  %s_localization_training_halves.png (if a training run was found)\n  %s_localization_byrun_bins.csv\n  %s_localization_dprime.csv\n', ...
    outDir, id, id, id, id, id);
end


%% ======================================================================
function [files, id] = local_find_files(paths, opt, gripDir, filesIn)
id = local_subject_id(paths);
if ~isempty(filesIn)
    files = filesIn;
    if numel(files) ~= numel(opt.runTags)
        error('''files'' must have %d entries, in the order %s', numel(opt.runTags), strjoin(opt.runTags, ', '));
    end
    return;
end
dirs = {};
if ~isempty(gripDir), dirs{end+1} = gripDir; end
dirs = [dirs, local_dir_fields(paths, 0)];
dirs = unique(dirs, 'stable');
if isempty(dirs), error('No folder to search in. Call localization_byrun(paths, ''gripDir'', <folder>).'); end
files = cell(size(opt.runTags));
for r = 1:numel(opt.runTags)
    fname = sprintf(opt.filePattern, id, opt.runTags{r});
    hit = '';
    for d = 1:numel(dirs)
        c = fullfile(dirs{d}, fname);
        if isfile(c), hit = c; break; end
    end
    if isempty(hit)   % recursive search, only below folders that look like data folders.
        % Never recurse from paths.rootFolder (or similarly matched 'grip'/'task' keywords that happen to
        % hit project/toolbox folder names, e.g. "handgrip_pupil_integrated" contains "grip" and
        % "auditory_effort_task" contains "task"): dir(..., '**', fname) from there walks the whole,
        % multi-GB project tree (EEGLAB, ecg-toolbox, data for every subject, .git, ...), which is what was
        % freezing MATLAB, especially over a Dropbox-synced folder.
        for d = 1:numel(dirs)
            if isfield(paths, 'rootFolder') && strcmp(dirs{d}, paths.rootFolder), continue; end
            low = lower(dirs{d});
            if ~(contains(low, lower(id)) || contains(low, 'behav') || contains(low, 'data'))
                continue;
            end
            L = dir(fullfile(dirs{d}, '**', fname));
            if ~isempty(L), hit = fullfile(L(1).folder, L(1).name); break; end
        end
    end
    files{r} = hit;
    if ~isempty(hit), fprintf('  %s: %s\n', opt.runTags{r}, hit); end
end
if all(cellfun(@isempty, files))
    error('None of the grip files (%s) found. Folders searched:\n  %s\nCall localization_byrun(paths, ''gripDir'', <folder>).', ...
        strjoin(cellfun(@(t) sprintf(opt.filePattern, id, t), opt.runTags, 'UniformOutput', false), ', '), strjoin(dirs, '\n  '));
end
end

function id = local_subject_id(paths)
id = '';
for f = {'subjectID', 'subjectId', 'subjectid', 'subject', 'subID', 'subj', 'id'}
    if isfield(paths, f{1}) && (ischar(paths.(f{1})) || isstring(paths.(f{1})))
        id = char(paths.(f{1})); return;
    end
end
strs = local_str_fields(paths, 0);
for i = 1:numel(strs)
    tok = regexp(strs{i}, 'sub\d+', 'match', 'once');
    if ~isempty(tok), id = tok; return; end
end
error('Could not work out the subject ID from paths (no subjectID field and no "subNNN" in any path).');
end

function out = local_dir_fields(s, depth)
% every existing folder named in the paths struct (folders, and the folders of files), 3 levels deep
out = {};
if depth > 3 || ~isstruct(s), return; end
fn = fieldnames(s);
for i = 1:numel(fn)
    v = s.(fn{i});
    if isstruct(v)
        out = [out, local_dir_fields(v, depth + 1)]; %#ok<AGROW>
    elseif iscell(v)
        for j = 1:numel(v)
            if ischar(v{j}) || isstring(v{j}), out = [out, local_one_dir(char(v{j}))]; end %#ok<AGROW>
        end
    elseif ischar(v) || isstring(v)
        out = [out, local_one_dir(char(v))]; %#ok<AGROW>
    end
end
end

function out = local_one_dir(p)
out = {};
if isempty(p), return; end
if isfolder(p), out = {p};
elseif isfile(p) || ~isempty(regexp(p, '\.\w{2,5}$', 'once'))
    d = fileparts(p); if isfolder(d), out = {d}; end
end
end

function out = local_str_fields(s, depth)
out = {};
if depth > 3 || ~isstruct(s), return; end
fn = fieldnames(s);
for i = 1:numel(fn)
    v = s.(fn{i});
    if isstruct(v), out = [out, local_str_fields(v, depth + 1)]; %#ok<AGROW>
    elseif ischar(v) || isstring(v), out{end+1} = char(v); %#ok<AGROW>
    elseif iscell(v), for j = 1:numel(v), if ischar(v{j}) || isstring(v{j}), out{end+1} = char(v{j}); end, end %#ok<AGROW>
    end
end
end

function Tr = local_trials_table(data)
assert(isstruct(data) && isfield(data, 'trials'), 'Expected a grip file with data.trials');
tr = data.trials;
if istable(tr)
    Tr = tr;
elseif isstruct(tr) && numel(tr) > 1
    Tr = struct2table(tr(:), 'AsArray', false);
elseif isstruct(tr) && isscalar(tr)
    fn = fieldnames(tr);
    n  = max(cellfun(@(f) numel(tr.(f)), fn));
    for i = 1:numel(fn)
        v = tr.(fn{i});
        if (isvector(v) || isempty(v)) && numel(v) == n, tr.(fn{i}) = v(:);
        elseif ischar(v) && size(v, 1) == n, tr.(fn{i}) = cellstr(v);
        else, tr = rmfield(tr, fn{i});
        end
    end
    Tr = struct2table(tr);
else
    error('data.trials has an unexpected type (%s)', class(tr));
end
end

function c = local_columns(vars, forced, tag)
cand.trueAngle = {'trueAngle', 'soundAngle', 'stimAngle', 'stimulusAngle', 'soundLocation', 'trueLocation', 'actualAngle', ...
    'targetAngle', 'sourceAngle', 'soundAz', 'azimuth', 'angle', 'soundDeg', 'trueDeg'};
cand.report    = {'reportedAngleDeg', 'localizationAngleDeg', 'localizationDeg', 'perceivedAngleDeg', 'responseAngleDeg', ...
    'localizationResponseDeg', 'reportedDeg', 'reportDeg', 'responseDeg', 'perceptDeg', 'localizationReportDeg', 'perceptualReportDeg', ...
    'reportedAngle', 'perceivedAngle', 'perceptAngle', 'responseAngle', 'reportAngle', 'localizationAngle', ...
    'locAngle', 'perceptualReport', 'reportedLocation', 'perceivedLocation', 'localization', 'report'};
cand.effort    = {'effortType', 'effort', 'effortLevel', 'effortCond', 'effortCondition'};
cand.env       = {'subblockType', 'environment', 'env', 'blockType', 'condition', 'envType'};
cand.feedback  = {'feedback', 'showFeedback', 'feedbackShown', 'isFeedback', 'hasFeedback', 'feedbackTrial', 'giveFeedback'};
cand.block     = {'blockIdx', 'blockNum', 'block', 'subblockIdx', 'subblock', 'practiceBlock', 'blockNumber'};
cand.nSounds   = {'nSoundsPlayed', 'nSounds'};
req = {'trueAngle', 'report'};
fn = fieldnames(cand);
lowv = lower(vars);
for i = 1:numel(fn)
    f = fn{i};
    if isfield(forced, f) && ~isempty(forced.(f))
        idx = find(strcmpi(vars, forced.(f)), 1);
        if isempty(idx), error('opt.col.%s = "%s" is not a column of data.trials. Columns: %s', f, forced.(f), strjoin(vars, ', ')); end
        c.(f) = vars{idx}; continue;
    end
    c.(f) = '';
    for k = 1:numel(cand.(f))
        idx = find(strcmpi(vars, cand.(f){k}), 1);
        if ~isempty(idx), c.(f) = vars{idx}; break; end
    end
end
% looser matching for the two required columns: must look like an angle, never like a time
timing = {'onset', 'offset', 'window', 'time', 'rt', 'dur', 'latency', 'sec', 'ms', 'pix', 'px', 'clock', 'stamp'};
if isempty(c.trueAngle)
    idx = find(contains(lowv, {'true', 'sound', 'stim', 'target', 'source'}) & contains(lowv, {'ang', 'deg', 'az'}) ...
        & ~contains(lowv, [{'predict', 'report', 'perceiv', 'respon'}, timing]), 1);
    if ~isempty(idx), c.trueAngle = vars{idx}; end
end
if isempty(c.report)
    idx = find(contains(lowv, {'report', 'perceiv', 'percept', 'respon', 'local'}) & contains(lowv, {'ang', 'deg'}) ...
        & ~contains(lowv, [{'predict', 'true', 'sound'}, timing]), 1);
    if ~isempty(idx), c.report = vars{idx}; end
end
for i = 1:numel(req)
    if isempty(c.(req{i}))
        error('Could not find the %s column in data.trials of the %s file.\nColumns: %s\nSet opt.col.%s at the top of localization_byrun.m.', ...
            req{i}, tag, strjoin(vars, ', '), req{i});
    end
end
fprintf('  %s columns: true=%s report=%s effort=%s env=%s feedback=%s block=%s nSounds=%s\n', tag, ...
    c.trueAngle, c.report, local_or(c.effort), local_or(c.env), local_or(c.feedback), local_or(c.block), local_or(c.nSounds));
end

function s = local_or(s)
if isempty(s), s = '-'; end
end

function v = local_num(x)
if isnumeric(x) || islogical(x), v = double(x(:)); return; end
if iscell(x)
    v = nan(numel(x), 1);
    for i = 1:numel(x)
        y = x{i};
        if (isnumeric(y) || islogical(y)) && ~isempty(y), v(i) = double(y(1));
        elseif ischar(y) || isstring(y), v(i) = str2double(y);
        end
    end
    return;
end
if isstring(x) || ischar(x) || iscategorical(x), v = str2double(string(x(:))); return; end
error('Unsupported column type %s', class(x));
end

function s = local_str(x)
if iscategorical(x) || isstring(x) || iscellstr(x), s = string(x(:));
elseif ischar(x), s = string(cellstr(x));
elseif isnumeric(x) || islogical(x), s = string(double(x(:)));
elseif iscell(x)
    s = strings(numel(x), 1);
    for i = 1:numel(x)
        if ischar(x{i}) || isstring(x{i}), s(i) = string(x{i});
        elseif isnumeric(x{i}) && ~isempty(x{i}), s(i) = string(x{i}(1));
        end
    end
else
    s = repmat("?", size(x, 1), 1);
end
end

function e = local_effort(Tr, colName)
if isempty(colName), e = repmat("?", height(Tr), 1); return; end
s = upper(local_str(Tr.(colName)));
e = repmat("?", numel(s), 1);
e(contains(s, "HIGH")) = "HIGH";
e(contains(s, "LOW"))  = "LOW";
end

function e = local_env(Tr, colName)
if isempty(colName), e = repmat("?", height(Tr), 1); return; end
s = upper(local_str(Tr.(colName)));
e = repmat("?", numel(s), 1);
e(contains(s, "CHANGE")) = "CHANGEPOINT";
e(contains(s, "ODD"))    = "ODDBALL";
e(contains(s, "RAND"))   = "RANDOM";
end

function [v, has] = local_logical(Tr, colName)
if isempty(colName), v = false(height(Tr), 1); has = false; return; end
x = Tr.(colName); has = true;
if isnumeric(x) || islogical(x)
    v = double(x(:)) > 0; v(~isfinite(double(x(:)))) = false;
else
    s = lower(local_str(x));
    v = ismember(s, {'1', 'true', 'yes', 'y', 'on'});
end
end

function Tb = local_binstats(trueAng, report, edges)
err = report - trueAng;
bi  = discretize(trueAng, edges);
nb  = numel(edges) - 1;
binLo = edges(1:end-1)'; binHi = edges(2:end)'; binCenter = (binLo + binHi) / 2;
n = zeros(nb, 1); medReport = nan(nb, 1); q25Report = nan(nb, 1); q75Report = nan(nb, 1);
medErr = nan(nb, 1); q25Err = nan(nb, 1); q75Err = nan(nb, 1); iqrErr = nan(nb, 1); madErr = nan(nb, 1);
for b = 1:nb
    m = bi == b; n(b) = sum(m);
    if n(b) == 0, continue; end
    medReport(b) = median(report(m)); q25Report(b) = prctile(report(m), 25); q75Report(b) = prctile(report(m), 75);
    medErr(b) = median(err(m)); q25Err(b) = prctile(err(m), 25); q75Err(b) = prctile(err(m), 75);
    iqrErr(b) = q75Err(b) - q25Err(b); madErr(b) = 1.4826 * mad(err(m), 1);
end
Tb = table(binLo, binHi, binCenter, n, medReport, q25Report, q75Report, medErr, q25Err, q75Err, iqrErr, madErr);
end

function local_print_shape(label, x, y, Tb, opt)
sh = local_shape(x, y, opt);
% outer bins (first and last with enough trials) and centre bins
okb = Tb.n >= opt.minPerBin;
iL = find(okb, 1, 'first'); iR = find(okb, 1, 'last');
biasL = NaN; biasR = NaN; iqrOuter = NaN; iqrCentre = NaN;
if ~isempty(iL), biasL = Tb.medErr(iL); end
if ~isempty(iR), biasR = Tb.medErr(iR); end
err = y - x; bi = discretize(x, [Tb.binLo; Tb.binHi(end)]);
if ~isempty(iL) && ~isempty(iR)
    mOut = bi == iL | bi == iR; if sum(mOut) >= 4, iqrOuter = iqr(err(mOut)); end
end
mCtr = abs(x - 180) <= 30; if sum(mCtr) >= 4, iqrCentre = iqr(err(mCtr)); end
fprintf('%-10s %5d %12s %14s %14s %14s %18s %12s %10s %16s %16s\n', label, sh.n, ...
    sprintf('%.2f', sh.slopeAll(1)), sprintf('%.2f', sh.slopeThirds(1, 1)), sprintf('%.2f', sh.slopeThirds(2, 1)), sprintf('%.2f', sh.slopeThirds(3, 1)), ...
    sprintf('%.1f [%.1f,%.1f]', sh.b3(1) * 1e5, sh.b3(2) * 1e5, sh.b3(3) * 1e5), sprintf('%.2f', sh.slopeCentre), sprintf('%.2f', sh.slopeEnds), ...
    sprintf('%+.0f / %+.0f', biasL, biasR), sprintf('%.0f / %.0f', iqrOuter, iqrCentre));
end

function sh = local_shape(x, y, opt)
sh = struct('n', numel(x), 'slopeAll', nan(1, 3), 'slopeThirds', nan(3, 3), 'b3', nan(1, 3), 'slopeCentre', NaN, 'slopeEnds', NaN);
[b, bint] = local_reg(y, x); sh.slopeAll = [b(2) bint(2, :)];
e3 = linspace(opt.range(1), opt.range(2), 4);
for k = 1:3
    m = x >= e3(k) & x < e3(k + 1) + (k == 3);
    if sum(m) >= 5, [b, bint] = local_reg(y(m), x(m)); sh.slopeThirds(k, :) = [b(2) bint(2, :)]; end
end
if numel(x) >= 8
    xc = x(:) - 180; yc = y(:) - 180;
    [b, bint] = regress(yc, [ones(numel(xc), 1), xc, xc.^3]);
    sh.b3 = [b(3) bint(3, :)];
    sh.slopeCentre = b(2);
    sh.slopeEnds   = b(2) + 3 * b(3) * 90^2;   % local slope of the cubic at true = 90 and 270
end
end

function d = local_dprime(a, b)
sp = sqrt((var(a) + var(b)) / 2);
if sp > 0, d = abs(mean(b) - mean(a)) / sp; else, d = NaN; end
end

function ci = local_dprime_boot(a, b, nBoot)
d = nan(nBoot, 1);
for i = 1:nBoot
    d(i) = local_dprime(a(randi(numel(a), numel(a), 1)), b(randi(numel(b), numel(b), 1)));
end
ci = prctile(d, [16 84]);
end

function [b, bint] = local_reg(y, x)
b = [NaN; NaN]; bint = nan(2, 2);
if numel(x) >= 3 && std(x) > 1e-9
    [b, bint] = regress(y(:), [ones(numel(x), 1), x(:)]);
end
end

function c = local_effort_color(e, col)
switch e
    case "LOW",  c = col.low;
    case "HIGH", c = col.high;
    otherwise,   c = col.unk;
end
end

function c = local_env_color(env, r)
switch env
    case "RANDOM",      c = [0.45 0.45 0.45];
    case "CHANGEPOINT", c = [0.85 0.45 0.10];
    case "ODDBALL",     c = [0.50 0.20 0.60];
    otherwise
        base = [0.45 0.45 0.45; 0.85 0.45 0.10; 0.50 0.20 0.60; 0.1 0.5 0.6];
        c = base(min(r, size(base, 1)), :);
end
end

function local_add_title_gap(fig, gapPx)
% leaves a little headroom between sgtitle and the subplots: moves every axes' top down by the same
% fixed number of pixels (bottom unchanged), so panels of different heights still line up.
figPos = get(fig, 'Position');
gapNorm = gapPx / figPos(4);
for a = findall(fig, 'Type', 'axes')'
    p = a.Position;
    a.Position = [p(1) p(2) p(3) max(p(4) - gapNorm, 0.05)];
end
end
