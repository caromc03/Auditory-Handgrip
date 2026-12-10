function out = calibration_pitch(who, varargin)
% calibration_pitch  Plot pitch-reproduction calibration results (selftest_pitch): one person or a group.
%
%   calibration_pitch('caro')              one participant (her most recent complete run)
%   calibration_pitch('all')               everyone in the folder, one run each
%   calibration_pitch({'caro', 'luis'})    a chosen group
%   out = calibration_pitch('all', 'binSemi', 2, 'runs', 'all', 'exclude', {'me'})
%
%   LEFT   reproduced pitch against played pitch. Dots = single sounds (jittered by up to 0.1 semitone so that
%          equal answers do not hide each other), circles = median per bin, bars = interquartile range (IQR),
%          dashed line = exact match. Only the median is in the legend.
%   RIGHT  error = reproduced - played (above 0 = answered too high), same summary, dashed line = no error.
%          Title: mean |error| in semitones.
%   One participant: bins of 4 semitones (6 bins: about 5 sounds each with 30 sounds, 8 with 50).
%   More than one: bins of 1 semitone; thin grey lines = each participant's median per semitone; circles = the
%   median of the participants' medians, bars = IQR across participants, so every participant counts once
%   whatever their number of sounds. The right title then gives the mean of the participants' mean |error|.
%   An IQR needs several values to mean anything, so a point gets bars only when it rests on at least
%   'minN' values (sounds for one participant, participants for a group); with fewer it is a plain circle.
%   The slope of reproduced on played pitch (1 = no compression) is printed in the Command Window.
%   No names appear in the figure, only n participants and n sounds. The Command Window lists each
%   participant by name, with the files used.
%
%   Options (name-value pairs)
%     'folder'   folder holding selftest_pitch_<name>_<yyyymmdd>_<HHMMSS>.mat files (default: the folder
%                'calibration results' next to this file, else next to selftest_pitch.m)
%     'runs'     'latest' (default): each participant's most recent complete run | 'all': pool all their runs
%     'binSemi'  width of the summary bins in semitones (default 4 for one participant, 1 for a group)
%     'minN'     fewest values behind a point for it to get IQR bars (default 5)
%     'exclude'  names to leave out of 'all', e.g. {'me', 'test'} (default: none)
%
%   out.fig           the figure
%   out.participants  table, one row per participant (with names): sounds, runs, mean and median |error|,
%                     slope, % within 1 semitone, % on the nearest key, median RT and keys played
%   out.bins          table of the plotted summary per bin
%   out.files         the result files used
%   Save without names in the file name, e.g.
%       exportgraphics(out.fig, 'pitch_calibration_all.png', 'Resolution', 300)
%
%   No toolbox needed (the percentiles are computed here, with the same definition as prctile).

if nargin < 1 || isempty(who)
    who = 'all';
end

%% ---------------- options ----------------
opt = struct('folder', '', 'runs', 'latest', 'binSemi', [], 'minN', 5, 'exclude', {{}});
if mod(numel(varargin), 2) ~= 0
    error('calibration_pitch: options come in name-value pairs.');
end
for k = 1:2:numel(varargin)
    switch lower(char(varargin{k}))
        case 'folder'
            opt.folder = char(varargin{k + 1});
        case 'runs'
            opt.runs = lower(char(varargin{k + 1}));
        case 'binsemi'
            opt.binSemi = double(varargin{k + 1});
        case 'minn'
            opt.minN = double(varargin{k + 1});
        case 'exclude'
            opt.exclude = cellstr(varargin{k + 1});
        otherwise
            error('calibration_pitch: unknown option ''%s'' (folder, runs, binSemi, minN, exclude).', char(varargin{k}));
    end
end
if ~ismember(opt.runs, {'latest', 'all'})
    error('calibration_pitch: ''runs'' must be ''latest'' or ''all''.');
end
if ~isempty(opt.binSemi) && ~(isscalar(opt.binSemi) && isfinite(opt.binSemi) && opt.binSemi > 0)
    error('calibration_pitch: ''binSemi'' must be a positive number of semitones.');
end
if ~(isscalar(opt.minN) && isfinite(opt.minN) && opt.minN >= 1)
    error('calibration_pitch: ''minN'' must be a number >= 1.');
end

%% ---------------- find the result files ----------------
folder = local_find_folder(opt.folder);
listing = dir(fullfile(folder, 'selftest_pitch_*.mat'));
info = struct('file', {}, 'fname', {}, 'name', {}, 'stamp', {});
for i = 1:numel(listing)
    tok = regexp(listing(i).name, '^selftest_pitch_(.+)_(\d{8})_(\d{6})\.mat$', 'tokens', 'once');
    if isempty(tok)
        continue;
    end
    n = numel(info) + 1;
    info(n).file = fullfile(folder, listing(i).name);
    info(n).fname = listing(i).name;
    info(n).name = lower(tok{1});
    info(n).stamp = [tok{2} tok{3}];
end
if isempty(info)
    error('calibration_pitch: no selftest_pitch_<name>_<date>_<time>.mat files in %s', folder);
end
allNames = unique({info.name});

whoList = lower(strtrim(cellstr(who)));
if numel(whoList) == 1 && strcmp(whoList{1}, 'all')
    names = allNames(~ismember(allNames, lower(strtrim(opt.exclude))));
else
    names = whoList;
    missing = names(~ismember(names, allNames));
    if ~isempty(missing)
        error('calibration_pitch: no result file for %s in %s. Names found: %s', ...
            strjoin(missing, ', '), folder, strjoin(allNames, ', '));
    end
end
if isempty(names)
    error('calibration_pitch: no participant left to plot.');
end

%% ---------------- load: one entry per participant ----------------
P = struct('name', {}, 'files', {}, 'target', {}, 'resp', {}, 'err', {}, 'rt', {}, 'nKeys', {}, ...
    'stepSemi', {}, 'semiMax', {}, 'fLo', {}, 'nRuns', {}, 'aborted', {});
for i = 1:numel(names)
    idx = find(strcmp({info.name}, names{i}));
    [~, ord] = sort({info(idx).stamp});           % oldest first
    idx = idx(ord);
    runs = {};
    for j = idx
        r = local_load_run(info(j).file);
        if ~isempty(r)
            runs{end + 1} = r; %#ok<AGROW>
        end
    end
    if isempty(runs)
        warning('calibration_pitch:noData', 'No usable run for %s; left out.', names{i});
        continue;
    end
    runs = [runs{:}];
    if strcmp(opt.runs, 'latest')
        pick = find(~[runs.aborted] & [runs.nScored] > 0, 1, 'last');     % newest complete run
        if isempty(pick)
            pick = find([runs.nScored] > 0, 1, 'last');                     % else the newest with any sound
        end
        if isempty(pick)
            warning('calibration_pitch:noData', 'No scored sound for %s; left out.', names{i});
            continue;
        end
        runs = runs(pick);
    else
        runs = runs([runs.nScored] > 0);
        if isempty(runs)
            warning('calibration_pitch:noData', 'No scored sound for %s; left out.', names{i});
            continue;
        end
    end
    k = numel(P) + 1;
    P(k).name = names{i};
    P(k).files = {runs.file};
    P(k).target = vertcat(runs.target);
    P(k).resp = vertcat(runs.resp);
    P(k).err = vertcat(runs.err);
    P(k).rt = vertcat(runs.rt);
    P(k).nKeys = vertcat(runs.nKeys);
    P(k).stepSemi = runs(end).stepSemi;
    P(k).semiMax = max([runs.semiMax]);
    P(k).fLo = runs(end).fLo;
    P(k).nRuns = numel(runs);
    P(k).aborted = any([runs.aborted]);
end
nP = numel(P);
if nP == 0
    error('calibration_pitch: nothing to plot.');
end

%% ---------------- per participant: overall numbers ----------------
[nS, meanAbs, medAbs, slope, within1, nearest, rtMed, keysMed] = deal(nan(1, nP));
for i = 1:nP
    e = P(i).err;
    t = P(i).target;
    r = P(i).resp;
    nS(i) = numel(e);
    meanAbs(i) = mean(abs(e));
    medAbs(i) = median(abs(e));
    if numel(t) >= 2 && max(t) > min(t)
        c = polyfit(t, r, 1);
        slope(i) = c(1);
    end
    within1(i) = 100 * mean(abs(e) <= 1 + 1e-9);
    nearest(i) = 100 * mean(abs(e) <= P(i).stepSemi / 2 + 1e-9);
    rtMed(i) = median(P(i).rt, 'omitnan');
    keysMed(i) = median(P(i).nKeys, 'omitnan');
end

%% ---------------- bins: per participant, then the summary that is plotted ----------------
semiMax = max([P.semiMax]);
if isempty(opt.binSemi)
    if nP == 1
        opt.binSemi = 4;                           % one person: about 5 to 8 sounds per bin
    else
        opt.binSemi = 1;                           % a group: one point per semitone, IQR across people
    end
end
edges = 0:opt.binSemi:semiMax;
if edges(end) < semiMax - 1e-9
    edges(end + 1) = semiMax;
end
nB = numel(edges) - 1;
[xT, mR, mE, qR25, qR75, qE25, qE75] = deal(nan(nP, nB));
nPB = zeros(nP, nB);
for i = 1:nP
    b = discretize(P(i).target, edges);           % last bin includes its right edge
    for k = 1:nB
        m = b == k;
        nPB(i, k) = sum(m);
        if ~any(m)
            continue;
        end
        xT(i, k) = median(P(i).target(m));          % plotted at the median played pitch of the bin
        mR(i, k) = median(P(i).resp(m));
        mE(i, k) = median(P(i).err(m));
        q = local_prctile(P(i).resp(m), [25 75]);
        qR25(i, k) = q(1); qR75(i, k) = q(2);
        q = local_prctile(P(i).err(m), [25 75]);
        qE25(i, k) = q(1); qE75(i, k) = q(2);
    end
end

if nP == 1
    sx = xT(1, :); sy = mR(1, :); sE = mE(1, :);
    sR = [qR25(1, :)' qR75(1, :)'];
    sQE = [qE25(1, :)' qE75(1, :)'];
    sN = nPB(1, :);                                % sounds per bin
    meanAbsShown = meanAbs(1);
else
    sx = median(xT, 1, 'omitnan');
    sy = median(mR, 1, 'omitnan');
    sE = median(mE, 1, 'omitnan');
    [sR, sQE] = deal(nan(nB, 2));
    for k = 1:nB
        sR(k, :) = local_prctile(mR(:, k), [25 75]);
        sQE(k, :) = local_prctile(mE(:, k), [25 75]);
    end
    sN = sum(isfinite(mR), 1);                     % participants per bin
    meanAbsShown = mean(meanAbs, 'omitnan');
end
thin = sN(:) < opt.minN;                           % too few values for an IQR: no bars (and no IQR in the outputs)
sR(thin, :) = NaN;
sQE(thin, :) = NaN;

%% ---------------- figure (no names: n participants, n sounds) ----------------
col = [0.00 0.45 0.74];                            % focal series: sounds and their summary
refCol = [0.35 0.35 0.35];                         % exact-match and zero lines
partCol = [0.72 0.72 0.72];                        % one thin line per participant (group only)
allT = vertcat(P.target);
allR = vertcat(P.resp);
allE = vertcat(P.err);
rs = RandStream('mt19937ar', 'Seed', 1);           % same jitter every time
jx = 0.2 * (rand(rs, size(allT)) - 0.5);
jy = 0.2 * (rand(rs, size(allT)) - 0.5);

lim = [floor(min([0; allT; allR])) - 1, ceil(max([semiMax; allT; allR])) + 1];
tickV = (2 * ceil(lim(1) / 2)):2:(2 * floor(lim(2) / 2));
yl = max(3, ceil(max(abs([allE(:); sQE(:)]))) + 1);
fLo = P(1).fLo;
if numel(unique([P.fLo])) == 1
    xlab = {'Played pitch (semitones)', sprintf('0 = %.0f Hz, 12 = %.0f Hz, %g = %.0f Hz', ...
        fLo, 2 * fLo, semiMax, fLo * 2 ^ (semiMax / 12))};
else
    xlab = 'Played pitch (semitones above the lowest key)';
end
if opt.binSemi == 1
    binTxt = 'semitone';
else
    binTxt = sprintf('%g semitones', opt.binSemi);
end
if nP == 1
    partTxt = '1 participant';
else
    partTxt = sprintf('%d participants', nP);
end
nRunsAll = sum([P.nRuns]);
runTxt = '';
if nRunsAll > nP
    runTxt = sprintf(' (%d runs)', nRunsAll);
end
okB = isfinite(sx) & isfinite(sy);                 % bins with data (the line joins across empty bins)

fig = figure('Name', 'Pitch calibration', 'NumberTitle', 'off', 'Color', 'w', 'Position', [100 100 1250 580]);
tl = tiledlayout(fig, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
title(tl, sprintf('Pitch reproduction: n = %s%s, %d sounds', partTxt, runTxt, sum(nS)), ...
    'FontSize', 16, 'FontWeight', 'normal');

% ---- left: reproduced vs played ----
ax1 = nexttile(tl);
hold(ax1, 'on');
local_style(ax1);
plot(ax1, lim, lim, '--', 'Color', refCol, 'LineWidth', 1);
if nP > 1
    for i = 1:nP
        ok = isfinite(xT(i, :)) & isfinite(mR(i, :));
        plot(ax1, xT(i, ok), mR(i, ok), '-', 'Color', partCol, 'LineWidth', 0.8);
    end
end
hSum = errorbar(ax1, sx(okB), sy(okB), sy(okB) - sR(okB, 1)', sR(okB, 2)' - sy(okB), '-o', 'Color', col, ...
    'MarkerFaceColor', 'w', 'MarkerEdgeColor', col, 'LineWidth', 2, 'MarkerSize', 7, 'CapSize', 5);
scatter(ax1, allT + jx, allR + jy, 20, col, 'filled', 'MarkerFaceAlpha', 0.25, 'MarkerEdgeColor', 'none');
axis(ax1, [lim lim]);
axis(ax1, 'square');
xticks(ax1, tickV);
yticks(ax1, tickV);
xlabel(ax1, xlab);
ylabel(ax1, 'Reproduced pitch (semitones)');
title(ax1, 'Reproduced vs played pitch', 'FontWeight', 'normal');
if nP == 1
    legTxt = sprintf('Median per %s (IQR bars: %d+ sounds)', binTxt, opt.minN);
else
    legTxt = sprintf('Median of participants (IQR bars: %d+ people)', opt.minN);
end
legend(ax1, hSum, legTxt, 'Location', 'northwest', 'Box', 'off', 'FontSize', 14);

% ---- right: error per bin ----
ax2 = nexttile(tl);
hold(ax2, 'on');
local_style(ax2);
plot(ax2, lim, [0 0], '--', 'Color', refCol, 'LineWidth', 1);
if nP > 1
    for i = 1:nP
        ok = isfinite(xT(i, :)) & isfinite(mE(i, :));
        plot(ax2, xT(i, ok), mE(i, ok), '-', 'Color', partCol, 'LineWidth', 0.8);
    end
end
okE = isfinite(sx) & isfinite(sE);
errorbar(ax2, sx(okE), sE(okE), sE(okE) - sQE(okE, 1)', sQE(okE, 2)' - sE(okE), '-o', 'Color', col, ...
    'MarkerFaceColor', 'w', 'MarkerEdgeColor', col, 'LineWidth', 2, 'MarkerSize', 7, 'CapSize', 5);
scatter(ax2, allT + jx, allE + jy, 20, col, 'filled', 'MarkerFaceAlpha', 0.25, 'MarkerEdgeColor', 'none');
xlim(ax2, lim);
ylim(ax2, [-yl yl]);
xticks(ax2, tickV);
xlabel(ax2, xlab);
ylabel(ax2, {'Error (semitones)', 'reproduced - played, above 0 = too high'});
title(ax2, sprintf('Error per %s: mean |error| %.2f semitones', binTxt, meanAbsShown), 'FontWeight', 'normal');

%% ---------------- Command Window (names allowed here) ----------------
fprintf('\nPitch reproduction calibration: %s, %d sounds (%s)\n', partTxt, sum(nS), folder);
fprintf('  %-14s %5s %7s %10s %9s %6s %9s %8s %7s %5s\n', 'participant', 'runs', 'sounds', 'mean|err|', ...
    'med|err|', 'slope', 'within 1', 'nearest', 'RT (s)', 'keys');
for i = 1:nP
    flag = '';
    if P(i).aborted
        flag = '  (includes an aborted run)';
    end
    fprintf('  %-14s %5d %7d %10.2f %9.2f %6.2f %8.0f%% %7.0f%% %7.1f %5.1f%s\n', P(i).name, P(i).nRuns, nS(i), ...
        meanAbs(i), medAbs(i), slope(i), within1(i), nearest(i), rtMed(i), keysMed(i), flag);
end
if nP > 1
    fprintf('  %-14s %5s %7d %10.2f %9.2f %6.2f %8.0f%% %7.0f%% %7.1f %5.1f   (mean of participants; slope: median)\n', ...
        'group', '', sum(nS), mean(meanAbs), mean(medAbs), median(slope, 'omitnan'), mean(within1), ...
        mean(nearest), mean(rtMed, 'omitnan'), mean(keysMed, 'omitnan'));
end
fprintf('  error = reproduced - played (semitones); within 1 = |error| <= 1 semitone; nearest = the key nearest the played pitch\n');
if nP == 1
    nTxt = 'sounds';
else
    nTxt = 'participants';
end
fprintf('\n  per %s       played  reproduced [IQR]        error [IQR]          n %s\n', binTxt, nTxt);
for k = 1:nB
    fprintf('  %5.1f to %-5.1f   %6.2f  %6.2f [%6.2f %6.2f]   %+6.2f [%+6.2f %+6.2f]   %3d\n', edges(k), edges(k + 1), ...
        sx(k), sy(k), sR(k, 1), sR(k, 2), sE(k), sQE(k, 1), sQE(k, 2), sN(k));
end
files = [P.files];
fprintf('\n  files used:\n');
fprintf('    %s\n', files{:});

%% ---------------- output ----------------
out = struct();
out.fig = fig;
out.files = files(:);
out.folder = folder;
out.opt = opt;
out.participants = table(string({P.name})', nS', [P.nRuns]', meanAbs', medAbs', slope', within1', nearest', ...
    rtMed', keysMed', 'VariableNames', {'name', 'nSounds', 'nRuns', 'meanAbsErrSemi', 'medianAbsErrSemi', ...
    'slope', 'pctWithin1Semi', 'pctNearestKey', 'medianRTsec', 'medianKeysPlayed'});
out.bins = table(edges(1:end - 1)', edges(2:end)', sN(:), sx(:), sy(:), sR(:, 1), sR(:, 2), sE(:), sQE(:, 1), ...
    sQE(:, 2), 'VariableNames', {'binLo', 'binHi', 'n', 'playedMedian', 'reproducedMedian', 'reproducedQ25', ...
    'reproducedQ75', 'errorMedian', 'errorQ25', 'errorQ75'});
if nargout == 0
    clear out;
end
end


%% ======================================================================
function folder = local_find_folder(given)
if ~isempty(given)
    if isfolder(given)
        folder = given;
        return;
    end
    error('calibration_pitch: folder not found: %s', given);
end
cands = {fullfile(fileparts(mfilename('fullpath')), 'calibration results')};
st = which('selftest_pitch');
if ~isempty(st)
    cands{end + 1} = fullfile(fileparts(st), 'calibration results');
end
for i = 1:numel(cands)
    if isfolder(cands{i})
        folder = cands{i};
        return;
    end
end
error(['calibration_pitch: no folder ''calibration results'' next to this file or next to selftest_pitch.m. ' ...
    'Give it with ''folder'', ''<path>''.']);
end

function r = local_load_run(file)
% One selftest_pitch result file -> its scored sounds (practice and unanswered sounds left out).
r = [];
try
    S = load(file, 'res');
catch ME
    warning('calibration_pitch:load', 'Could not read %s (%s); skipped.', file, ME.message);
    return;
end
if ~isfield(S, 'res') || ~isstruct(S.res) || ~isfield(S.res, 'trials') || ~istable(S.res.trials)
    warning('calibration_pitch:format', '%s holds no trial table; skipped.', file);
    return;
end
res = S.res;
T = res.trials;
vn = T.Properties.VariableNames;
if ~all(ismember({'targetSemi', 'respSemi'}, vn))
    warning('calibration_pitch:format', '%s has no targetSemi / respSemi columns; skipped.', file);
    return;
end
tg = double(T.targetSemi(:));
rp = double(T.respSemi(:));
if ismember('errSemi', vn)
    er = double(T.errSemi(:));
else
    er = rp - tg;
end
if ismember('practice', vn)
    pr = logical(T.practice(:));
else
    pr = false(size(tg));
end
rt = local_col(T, 'rt');
nk = local_col(T, 'nKeysPlayed');
use = ~pr & isfinite(tg) & isfinite(rp) & isfinite(er);
r = struct('file', file, 'target', tg(use), 'resp', rp(use), 'err', er(use), 'rt', rt(use), 'nKeys', nk(use), ...
    'stepSemi', local_get(res, {'opt', 'stepSemi'}, 0.5), ...
    'semiMax', local_get(res, {'semiMax'}, max([24; tg(use)])), ...
    'fLo', local_get(res, {'opt', 'fLo'}, 220), ...
    'nScored', sum(use), 'aborted', logical(local_get(res, {'aborted'}, false)));
end

function v = local_col(T, name)
if ismember(name, T.Properties.VariableNames)
    v = double(T.(name)(:));
else
    v = nan(height(T), 1);
end
end

function v = local_get(s, path, default)
v = default;
for i = 1:numel(path)
    if isstruct(s) && isfield(s, path{i}) && ~isempty(s.(path{i}))
        s = s.(path{i});
    else
        return;
    end
end
v = double(s);
end

function q = local_prctile(x, p)
% Same definition as MATLAB's prctile, without the toolbox: the i-th of n sorted values sits at the
% 100*(i - 0.5)/n percentile, linear interpolation in between, the min / max beyond the ends.
x = sort(x(isfinite(x(:))));
n = numel(x);
q = nan(1, numel(p));
if n == 0
    return;
end
if n == 1
    q(:) = x;
    return;
end
pos = 100 * ((1:n)' - 0.5) / n;
for j = 1:numel(p)
    if p(j) <= pos(1)
        q(j) = x(1);
    elseif p(j) >= pos(end)
        q(j) = x(end);
    else
        q(j) = interp1(pos, x, p(j));
    end
end
end

function local_style(ax)
% Two text sizes: titles and axis labels 16 pt, tick labels and legend 14 pt; open frame, outward ticks.
ax.FontSize = 14;
ax.LabelFontSizeMultiplier = 16 / 14;
ax.TitleFontSizeMultiplier = 16 / 14;
ax.TickDir = 'out';
ax.LineWidth = 1;
box(ax, 'off');
try
    ax.TitleHorizontalAlignment = 'left';         % R2020b and later
catch
end
end
