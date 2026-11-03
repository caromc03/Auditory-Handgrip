function G = mean_effort_erp(paths, blTag, varargin)
%MEAN_EFFORT_ERP  Grand-average sound-onset ERPs across subjects, one contrast at a time.
%
%   G = mean_effort_erp(paths)                 the baselined files, bl-100to0 (effort_erp's default)
%   G = mean_effort_erp(paths, 'nobl')         the un-baselined files
%   G = mean_effort_erp(paths, blTag, 'contrasts', {...}, 'plotWindowMs', [-200 1000], 'topoMs', [...], ...
%                       'plotChannels', {...}, 'minTrials', 10, 'figDir', '')
%
% Loads <id>_effortERP_<blTag>.mat for every subject in paths.allSubjects (written by effort_erp) and
% builds each contrast from the saved cells (effort x env x surprise ERPs with trial counts): within a
% subject the cells of a condition are pooled weighted by their trial counts, which equals the ERP over
% those trials; across subjects every subject has equal weight, and the shading is the SEM across
% subjects (SD of the subject curves / sqrt(n)). The difference is the mean of the subjects' A-B curves
% with its SEM across subjects (a paired contrast). A subject enters a contrast only if every condition
% it needs has at least minTrials trials; the n in each figure says how many did.
%
% Contrasts (the 'contrasts' option; names as in effort_erp, plus the group-only one):
%   effort                    HIGH vs LOW, all sounds
%   surprise                  EVENT vs STANDARD, both environments pooled
%   surprise_by_env           EVENT vs STANDARD within the changepoint and within the oddball environment
%   effort_x_surprise_by_env  within each environment: (EVENT - STANDARD) under HIGH vs under LOW effort,
%                             and their difference, the effort x surprise interaction. The squeeze is the
%                             same for EVENT and STANDARD within an effort level, so the motor potential
%                             cancels here, which it does not in the plain effort contrast.
%
% G: times, chanlocs, blTag, subjects, and per contrast (G.contrasts) the subject curves (chan x time x
% subject) for A, B and A-B with the grand averages and SEMs. Figures and group_effortERP_<blTag>.mat go
% to figDir (default paths.results.groupErp, else an 'erp' folder next to paths.results.groupPupil).

if nargin < 2 || isempty(blTag), blTag = 'bl-100to0'; end
opt = struct('contrasts', {{'effort', 'surprise', 'surprise_by_env', 'effort_x_surprise_by_env'}}, ...
             'plotWindowMs', [-200 1000], 'topoMs', [-500 -200 100 200 400 700 1000 1400], 'topoHalf', 25, ...
             'plotChannels', {{'FCz', 'Cz', 'CPz', 'Pz', 'C3', 'C4'}}, 'minTrials', 8, 'figDir', '');
for i = 1:2:numel(varargin)
    assert(isfield(opt, varargin{i}), 'mean_effort_erp: unknown option ''%s''.', varargin{i});
    opt.(varargin{i}) = varargin{i + 1};
end

figDir = opt.figDir;
if isempty(figDir)
    if isfield(paths, 'results') && isfield(paths.results, 'groupErp') && ~isempty(paths.results.groupErp)
        figDir = paths.results.groupErp;
    else
        figDir = fullfile(fileparts(paths.results.groupPupil), 'erp');
    end
end
if ~exist(figDir, 'dir'), mkdir(figDir); end

%% ---- load every subject's ERP file ----
subjects = {}; skipped = {}; E = {};
times = []; chanlocs = []; labels = {};
for s = 1:numel(paths.allSubjects)
    id     = paths.allSubjects{s};
    pathsS = effort_auditory_paths(id);
    f      = local_find_file(pathsS, id, blTag);
    if isempty(f)
        skipped{end + 1} = sprintf('%s: no %s_effortERP_%s.mat (run effort_erp first)', id, id, blTag); %#ok<AGROW>
        fprintf('SKIP %s - no ERP file for tag %s\n', id, blTag);
        continue;
    end
    S = load(f, 'ERP');
    if ~isfield(S.ERP, 'cells')
        skipped{end + 1} = sprintf('%s: ERP file has no cells (re-run the current effort_erp)', id); %#ok<AGROW>
        fprintf('SKIP %s - ERP file has no cells; re-run effort_erp\n', id);
        continue;
    end
    thisLabels = {S.ERP.chanlocs.labels};
    if isempty(subjects)
        times = S.ERP.times(:)'; chanlocs = S.ERP.chanlocs; labels = thisLabels;
    else
        assert(numel(S.ERP.times) == numel(times) && max(abs(S.ERP.times(:)' - times)) < 1e-6, ...
            'mean_effort_erp: time axis of %s differs from %s.', id, subjects{1});
        assert(isequal(thisLabels, labels), 'mean_effort_erp: channel set of %s differs from %s.', id, subjects{1});
    end
    E{end + 1} = S.ERP;         %#ok<AGROW>
    subjects{end + 1} = id;     %#ok<AGROW>
    fprintf('%s: %d HIGH / %d LOW trials, %d cells (%s)\n', id, S.ERP.nHigh, S.ERP.nLow, numel(S.ERP.cells), f);
end
if isempty(subjects), error('mean_effort_erp: no subject ERP file found for tag %s.', blTag); end
if ~isempty(skipped), fprintf('Skipped: %s\n', strjoin(skipped, ' | ')); end

%% ---- contrasts ----
defs = local_contrast_defs(opt.contrasts);
G = struct('times', times, 'chanlocs', chanlocs, 'labels', {labels}, 'blTag', blTag, 'subjects', {subjects}, ...
           'contrasts', struct('name', {}, 'title', {}, 'labelA', {}, 'labelB', {}, 'subjects', {}, 'nA', {}, 'nB', {}, ...
                               'A', {}, 'B', {}, 'D', {}, 'erpA', {}, 'semA', {}, 'erpB', {}, 'semB', {}, 'diff', {}, 'diffSEM', {}, 'colors', {}), ...
           'opt', opt);
for i = 1:numel(defs)
    A = []; B = []; used = {}; nA = []; nB = [];
    for s = 1:numel(E)
        [a, na, b, nb] = local_subject_conditions(E{s}, defs(i), opt.minTrials);
        if isempty(a), fprintf('   %-24s %s left out (a condition has under %d trials)\n', defs(i).name, subjects{s}, opt.minTrials); continue; end
        A = cat(3, A, a); B = cat(3, B, b); used{end + 1} = subjects{s}; nA(end + 1) = na; nB(end + 1) = nb; %#ok<AGROW>
    end
    n = numel(used);
    if n == 0, fprintf('   %-24s no subject qualifies\n', defs(i).name); continue; end
    D = A - B;
    c = struct('name', defs(i).name, 'title', defs(i).title, 'labelA', defs(i).labelA, 'labelB', defs(i).labelB, ...
               'subjects', {used}, 'nA', nA, 'nB', nB, 'A', A, 'B', B, 'D', D, ...
               'erpA', mean(A, 3), 'semA', std(A, 0, 3) / sqrt(n), 'erpB', mean(B, 3), 'semB', std(B, 0, 3) / sqrt(n), ...
               'diff', mean(D, 3), 'diffSEM', std(D, 0, 3) / sqrt(n), 'colors', defs(i).colors);
    G.contrasts(end + 1) = c;
    fprintf('   %-24s n = %d subjects (%s); trials per subject %s: %s | %s: %s\n', defs(i).name, n, strjoin(used, ', '), ...
        defs(i).labelA, mat2str(nA), defs(i).labelB, mat2str(nB));
end
outFile = fullfile(figDir, sprintf('group_effortERP_%s.mat', blTag));
save(outFile, 'G', '-v7.3');
fprintf('Saved grand-average ERPs: %s\n', outFile);

%% ---- figures ----
for i = 1:numel(G.contrasts)
    c = G.contrasts(i);
    n = numel(c.subjects);
    nStr = sprintf('n = %d subjects', n);
    local_plot_overlay(times, c, labels, opt.plotChannels, opt.plotWindowMs, sprintf('Group: %s (%s)', c.title, blTag), nStr, ...
        fullfile(figDir, sprintf('group_erp_%s_%s.png', c.name, blTag)));
    local_plot_diff(times, c, labels, opt.plotChannels, opt.plotWindowMs, sprintf('Group: %s, %s - %s (%s, %s)', c.title, c.labelA, c.labelB, nStr, blTag), ...
        fullfile(figDir, sprintf('group_erp_%s_diff_%s.png', c.name, blTag)));
    local_plot_topo(times, c, chanlocs, opt.topoMs, opt.topoHalf, sprintf('Group %s (%s, %s)', c.name, nStr, blTag), ...
        fullfile(figDir, sprintf('group_erp_%s_topo_%s.png', c.name, blTag)));
end
fprintf('Saved group ERP figures to %s\n', figDir);
end


%% ========================================================================
function defs = local_contrast_defs(names)
% Each contrast: A and B as lists of cell selectors; a condition is one selector (pooled cells) or a
% difference of two selectors (for the interaction). A selector: effort, env, surprise, each a string
% array of accepted levels ("" = any).
cH = [0.3 0.5 0.3]; cL = [0.2 0.3 0.5]; cE = [0.75 0.25 0.2]; cS = [0.35 0.35 0.55];
sel = @(eff, env, sur) struct('effort', eff, 'env', env, 'surprise', sur);
defs = struct('name', {}, 'title', {}, 'labelA', {}, 'A', {}, 'labelB', {}, 'B', {}, 'colors', {});
for i = 1:numel(names)
    switch names{i}
        case 'effort'
            defs(end + 1) = struct('name', 'effort', 'title', 'Effort, all sounds', ...
                'labelA', 'HIGH', 'A', {{sel("HIGH", "", "")}}, 'labelB', 'LOW', 'B', {{sel("LOW", "", "")}}, 'colors', [cH; cL]); %#ok<AGROW>
        case 'surprise'
            defs(end + 1) = struct('name', 'surprise', 'title', 'Surprise, both environments', ...
                'labelA', 'SURPRISE', 'A', {{sel("", ["CP" "OB"], "EVENT")}}, 'labelB', 'STANDARD', 'B', {{sel("", ["CP" "OB"], "STANDARD")}}, 'colors', [cE; cS]); %#ok<AGROW>
        case 'surprise_by_env'
            for v = ["CP", "OB"]
                defs(end + 1) = struct('name', sprintf('surprise_%s', v), 'title', sprintf('Surprise, %s', local_envname(v)), ...
                    'labelA', 'SURPRISE', 'A', {{sel("", v, "EVENT")}}, 'labelB', 'STANDARD', 'B', {{sel("", v, "STANDARD")}}, 'colors', [cE; cS]); %#ok<AGROW>
            end
        case 'effort_x_surprise_by_env'
            for v = ["CP", "OB"]
                defs(end + 1) = struct('name', sprintf('effort_x_surprise_%s', v), 'title', sprintf('Effort x surprise, %s', local_envname(v)), ...
                    'labelA', 'HIGH: SURPRISE - STANDARD', 'A', {{sel("HIGH", v, "EVENT"), sel("HIGH", v, "STANDARD")}}, ...
                    'labelB', 'LOW: SURPRISE - STANDARD',  'B', {{sel("LOW",  v, "EVENT"), sel("LOW",  v, "STANDARD")}}, 'colors', [cH; cL]); %#ok<AGROW>
            end
        otherwise
            error('mean_effort_erp: unknown contrast ''%s''.', names{i});
    end
end
end

function s = local_envname(v)
if v == "CP", s = 'changepoint'; elseif v == "OB", s = 'oddball'; else, s = char(v); end
end

function [a, na, b, nb] = local_subject_conditions(ERP, def, minTrials)
% The subject's A and B curves for one contrast, from its cells; empty when a condition is too thin.
a = []; na = 0; b = []; nb = 0;
[a, na, ok] = local_condition_from_cells(ERP.cells, def.A, minTrials);
if ~ok, a = []; return; end
[b, nb, ok] = local_condition_from_cells(ERP.cells, def.B, minTrials);
if ~ok, a = []; b = []; end
end

function [curve, n, ok] = local_condition_from_cells(cells, selectors, minTrials)
% One selector: trial-weighted mean of the matching cells. Two selectors: first minus second.
% n: the smaller trial count of the selectors used.
curve = []; n = 0; ok = false;
parts = cell(1, numel(selectors)); counts = zeros(1, numel(selectors));
for q = 1:numel(selectors)
    sl = selectors{q};
    m = true(1, numel(cells));
    for c = 1:numel(cells)
        if sl.effort   ~= "" && ~any(cells(c).effort   == sl.effort),   m(c) = false; end
        if ~all(sl.env == "") && ~any(cells(c).env == sl.env),          m(c) = false; end
        if sl.surprise ~= "" && ~any(cells(c).surprise == sl.surprise), m(c) = false; end
    end
    idx = find(m);
    nq  = sum([cells(idx).n]);
    if nq < minTrials, return; end
    acc = zeros(size(cells(idx(1)).erp));
    for c = idx, acc = acc + cells(c).n * cells(c).erp; end
    parts{q} = acc / nq; counts(q) = nq;
end
curve = parts{1};
if numel(parts) > 1, curve = parts{1} - parts{2}; end
n = min(counts); ok = true;
end

function f = local_find_file(pathsS, id, blTag)
% The subject's ERP file: effort_erp saves it next to the first per-run final file it loaded.
f = '';
name = sprintf('%s_effortERP_%s.mat', id, blTag);
cands = {};
if isfield(pathsS, 'finalpreprocSession')
    for k = 1:numel(pathsS.finalpreprocSession)
        cands{end + 1} = fullfile(fileparts(pathsS.finalpreprocSession{k}), name); %#ok<AGROW>
    end
end
if isfield(pathsS, 'training') && isfield(pathsS.training, 'finalpreproc')
    cands{end + 1} = fullfile(fileparts(pathsS.training.finalpreproc), name); %#ok<AGROW>
end
for c = 1:numel(cands)
    if exist(cands{c}, 'file') == 2, f = cands{c}; return; end
end
end

%% ----------------------- figures (same layout as effort_erp) -----------------------
function local_plot_overlay(times, C, labels, plotChannels, win, ttl, nStr, outFile)
nCh = numel(plotChannels); nCol = min(3, nCh); nRow = ceil(nCh / nCol);
figure('Position', [50 50 420 * nCol 320 * nRow + 60], 'Color', 'w');
for iCh = 1:nCh
    ci = find(strcmpi(labels, plotChannels{iCh}), 1);
    if isempty(ci), continue; end
    subplot(nRow, nCol, iCh); hold on;
    hA = shadedErrorBar(times, C.erpA(ci, :), C.semA(ci, :), {'-', 'Color', C.colors(1, :), 'LineWidth', 2.5}, 1);
    hB = shadedErrorBar(times, C.erpB(ci, :), C.semB(ci, :), {'-', 'Color', C.colors(2, :), 'LineWidth', 2.5}, 1);
    xl = xline(0, '--k', 'LineWidth', 1); xl.HandleVisibility = 'off';
    yline(0, '-', 'Color', [0.7 0.7 0.7], 'HandleVisibility', 'off');
    xlim(win); grid on;
    title(plotChannels{iCh}, 'FontSize', 14);
    if iCh > (nRow - 1) * nCol, xlabel('ms from sound', 'FontSize', 12); end
    if mod(iCh - 1, nCol) == 0, ylabel('\muV', 'FontSize', 12); end
    if iCh == 1, legend([hA.mainLine, hB.mainLine], {C.labelA, C.labelB}, 'Location', 'best', 'FontSize', 11); end
    set(gca, 'FontSize', 12, 'LineWidth', 1);
    hold off;
end
sgtitle(sprintf('%s   [%s]', ttl, nStr), 'FontSize', 15, 'Interpreter', 'none');
saveas(gcf, outFile);
end

function local_plot_diff(times, C, labels, plotChannels, win, ttl, outFile)
nCh = numel(plotChannels); nCol = min(3, nCh); nRow = ceil(nCh / nCol);
figure('Position', [50 50 420 * nCol 320 * nRow + 60], 'Color', 'w');
for iCh = 1:nCh
    ci = find(strcmpi(labels, plotChannels{iCh}), 1);
    if isempty(ci), continue; end
    subplot(nRow, nCol, iCh); hold on;
    shadedErrorBar(times, C.diff(ci, :), C.diffSEM(ci, :), {'-', 'Color', [0.15 0.15 0.15], 'LineWidth', 2.5}, 1);
    xl = xline(0, '--k', 'LineWidth', 1); xl.HandleVisibility = 'off';
    yline(0, '-', 'Color', [0.7 0.7 0.7], 'HandleVisibility', 'off');
    xlim(win); grid on;
    title(plotChannels{iCh}, 'FontSize', 14);
    if iCh > (nRow - 1) * nCol, xlabel('ms from sound', 'FontSize', 12); end
    if mod(iCh - 1, nCol) == 0, ylabel('difference (\muV)', 'FontSize', 12); end
    set(gca, 'FontSize', 12, 'LineWidth', 1);
    hold off;
end
sgtitle(ttl, 'FontSize', 15, 'Interpreter', 'none');
saveas(gcf, outFile);
end

function local_plot_topo(times, C, chanlocs, topoMs, topoHalf, ttl, outFile)
% three rows (A, B, A-B), one map per latency (mean over +/- topoHalf ms), one symmetric scale per row
rows = {C.erpA, C.labelA; C.erpB, C.labelB; C.diff, 'difference'};
nTp  = numel(topoMs);
figure('Position', [50 50 200 * nTp 720], 'Name', ttl, 'Color', 'w');
for r = 1:3
    vals = zeros(size(C.erpA, 1), nTp);
    for t = 1:nTp
        w = times >= topoMs(t) - topoHalf & times <= topoMs(t) + topoHalf;
        vals(:, t) = mean(rows{r, 1}(:, w), 2);
    end
    lim = max(abs(vals(:))); if ~isfinite(lim) || lim == 0, lim = 1; end
    for t = 1:nTp
        ax = subplot(3, nTp, (r - 1) * nTp + t);
        topoplot(vals(:, t), chanlocs, 'maplimits', [-lim lim], 'electrodes', 'on', 'style', 'map');
        title(sprintf('%s  %d ms', rows{r, 2}, topoMs(t)), 'FontSize', 10, 'Interpreter', 'none');
    end
    pos = get(ax, 'Position');
    colorbar(ax);
    set(ax, 'Position', pos);                        % keep the last map the same size as the others
end
sgtitle(ttl, 'FontSize', 14, 'Interpreter', 'none');
saveas(gcf, outFile);
end
