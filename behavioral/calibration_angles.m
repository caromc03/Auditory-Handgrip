function out = calibration_angles(paths, varargin)
% CALIBRATION_ANGLES  Plot a subject's calibration control block the way localization_byrun plots the sessions.
%   Reads <calibrationDataDir>/<id>_sonicom_calibration_result.mat (written by hrtfCalibration) and draws the
%   72-sound control block in TASK degrees (calibration angle + 180: 90 = left, 180 = front, 270 = right),
%   median per angle with IQR bars, on the same axes as <id>_localization_byrun_bins.png, so the two can be
%   compared directly. If the session bin table <id>_localization_byrun_bins.csv exists in paths.results.behavior,
%   the two sessions' binned medians are drawn behind the calibration curve in their usual colours.
%
%   calibration_angles(paths)
%   calibration_angles(paths, 'subjectID', 'sub005')          % if the ID cannot be read from paths
%   calibration_angles(paths, 'file', '/path/to/sub005_sonicom_calibration_result.mat')
%
%   Where the file is looked for, in order: paths.calibrationResult (add it to effort_auditory_paths.m:
%   paths.calibrationResult = fullfile(dataRoot, subjectID, sprintf('%s_sonicom_calibration_result.mat', subjectID));
%   i.e. .../handgrip_pupil_integrated/data/<id>/<id>_sonicom_calibration_result.mat), then data/<id>/ and
%   data/<id>/behavior/ next to any data folder named in paths, then paths.sounds.calibrationDataDir.
%   calibration_angles(paths, 'overlaySessions', false)       % calibration only
%   out = calibration_angles(...)                             % per-angle table and overall numbers
%
%   Panels: (1) every sound as a dot, median per angle with IQR bars, identity line, sessions behind;
%           (2) error per angle (reported - true, same sign as localization_byrun), median with IQR bars,
%               with the raw d' between each pair of neighbouring angles (20 deg apart) written below;
%               d' = 1 (green/red) is only an illustrative cutoff, not a formal discrimination criterion;
%           (3) first half vs second half of the block (learning with feedback).
%   Writes <id>_calibration_angles.png and <id>_calibration_angles.csv to paths.results.behavior.
%
%   Median and IQR are used, as in localization_byrun, because a few wild clicks (left-right confusions)
%   move a mean and its SD a lot in a bin of 8 and leave the median and IQR almost untouched. The d' column
%   uses means and SDs because that is how d' is defined.

%% ---------------- options ----------------
opt.subjectID       = '';
opt.file            = '';
opt.overlaySessions = true;
opt.save            = true;
opt.fontSize        = 18;
for k = 1:2:numel(varargin), opt.(varargin{k}) = varargin{k+1}; end

%% ---------------- find the file ----------------
id = opt.subjectID;
if isempty(id), id = local_subject_id(paths); end
if isempty(opt.file), opt.file = local_find_result(paths, id); end
if exist(opt.file, 'file') ~= 2, error('calibration_angles: file not found: %s', opt.file); end
S = load(opt.file, 'result'); R = S.result;
if isempty(id) && isfield(R, 'subjectID'), id = R.subjectID; end
outDir = '';
if isfield(paths, 'results') && isfield(paths.results, 'behavior'), outDir = paths.results.behavior; end
if isempty(outDir), outDir = fileparts(opt.file); end
if ~exist(outDir, 'dir'), mkdir(outDir); end

%% ---------------- trials in task degrees ----------------
if ~isfield(R, 'trials') || isempty(R.trials) || ~any(isfinite(R.trials.responseAngle))
    fprintf('%s: no control-block trials in %s (aborted = %d).\n', id, opt.file, local_field(R, 'aborted', 0));
    out = []; return;
end
T   = R.trials(isfinite(R.trials.responseAngle), :);
tru = double(T.trueAngle) + 180;          % calibration -90..90 -> task 90..270
rep = double(T.responseAngle) + 180;
err = rep - tru;                           % reported - true, as in localization_byrun
ang = unique(tru);
nA  = numel(ang);
half = double(T.trial) <= median(double(T.trial));   % first half of the block, in the order played

profile = local_field(R, 'selectedHRTF', '?'); stim = local_field(R, 'stimulusName', '?');
poor = logical(local_field(R, 'poorCalibrationFlag', false));

%% ---------------- per-angle table ----------------
[n, med, q25, q75, mn, sd, bMed, bq25, bq75, dnext, d15] = deal(nan(nA, 1));
for i = 1:nA
    m = tru == ang(i); r = rep(m); e = err(m);
    n(i) = sum(m); med(i) = median(r); q25(i) = prctile(r, 25); q75(i) = prctile(r, 75);
    mn(i) = mean(r); sd(i) = std(r);
    bMed(i) = median(e); bq25(i) = prctile(e, 25); bq75(i) = prctile(e, 75);
end
for i = 1:nA - 1
    a = rep(tru == ang(i)); b = rep(tru == ang(i + 1));
    if numel(a) >= 2 && numel(b) >= 2
        sp = sqrt((var(a) + var(b)) / 2);
        if sp > 0, dnext(i) = abs(mean(b) - mean(a)) / sp; d15(i) = dnext(i) * 15 / (ang(i + 1) - ang(i)); end
    end
end
C = table(ang, n, med, q25, q75, mn, sd, bMed, bq25, bq75, dnext, d15, 'VariableNames', ...
    {'taskAngle', 'n', 'medianReport', 'q25Report', 'q75Report', 'meanReport', 'sdReport', 'medianError', 'q25Error', 'q75Error', 'dprimeToNext', 'dprimePer15'});

slopeAll = polyfit(tru, rep, 1); slopeAll = slopeAll(1);
overall = struct('n', numel(tru), 'meanAbsErr', mean(abs(err)), 'medianAbsErr', median(abs(err)), 'medianErr', median(err), ...
    'slope', slopeAll, 'meanAbsErrFirstHalf', mean(abs(err(half))), 'meanAbsErrSecondHalf', mean(abs(err(~half))));

%% ---------------- printout ----------------
fprintf('\nCalibration control block, %s: profile %s, sounds %s, %d sounds%s\n', id, profile, stim, numel(tru), local_iff(poor, ' (POOR flag set)', ''));
fprintf('  task angle (180 = front):  n   median   IQR      error(median)   d'' to next [per 15 deg]\n');
for i = 1:nA
    if isfinite(dnext(i)), ds = sprintf('%5.2f [%4.2f]', dnext(i), d15(i)); else, ds = '    -'; end
    fprintf('  %6d                   %3d   %6.1f   %5.1f      %+6.1f          %s\n', ang(i), n(i), med(i), q75(i) - q25(i), bMed(i), ds);
end
fprintf('  overall: slope %.2f, mean |error| %.1f deg (first half %.1f, second half %.1f), median error %+.1f\n', ...
    overall.slope, overall.meanAbsErr, overall.meanAbsErrFirstHalf, overall.meanAbsErrSecondHalf, overall.medianErr);
ok = find(d15 >= 1);
if isempty(ok), fprintf('  neighbouring angles told apart (d'' per 15 >= 1): none\n');
else, fprintf('  neighbouring angles told apart (d'' per 15 >= 1): %s\n', strjoin(arrayfun(@(k) sprintf('%d/%d', ang(k), ang(k + 1)), ok', 'UniformOutput', false), ', ')); end

%% ---------------- sessions to overlay ----------------
sess = struct('name', {}, 'x', {}, 'y', {}, 'lo', {}, 'hi', {}, 'col', {});
binsFile = fullfile(outDir, sprintf('%s_localization_byrun_bins.csv', id));
if opt.overlaySessions && exist(binsFile, 'file') == 2
    try
        B = readtable(binsFile);
        vn = B.Properties.VariableNames;
        cx = local_pick(vn, {'binCenter', 'binCentre', 'center', 'centre'}); cy = local_pick(vn, {'medReport', 'medianReport', 'median'});
        clo = local_pick(vn, {'q25Report', 'q25'}); chi = local_pick(vn, {'q75Report', 'q75'}); cn = local_pick(vn, {'n'}); cr = local_pick(vn, {'run'});
        if ~isempty(cx) && ~isempty(cy) && ~isempty(cr)
            runs = unique(string(B.(cr)), 'stable');
            cols = struct('training', [0.5 0.5 0.5], 'session1', [0.85 0.33 0.10], 'session2', [0.49 0.18 0.56]);
            for r = 1:numel(runs)
                if runs(r) == "training", continue; end          % sessions only; training has ~4 sounds per bin
                m = string(B.(cr)) == runs(r);
                if ~isempty(cn), m = m & B.(cn) >= 5; end
                s = struct('name', char(runs(r)), 'x', B.(cx)(m), 'y', B.(cy)(m), 'lo', [], 'hi', [], 'col', [0.6 0.6 0.6]);
                if ~isempty(clo) && ~isempty(chi), s.lo = B.(clo)(m); s.hi = B.(chi)(m); end
                if isfield(cols, s.name), s.col = cols.(s.name); end
                sess(end + 1) = s; %#ok<AGROW>
            end
        end
    catch e
        fprintf('  (session overlay skipped: %s)\n', e.message);
    end
end

%% ---------------- figure ----------------
calCol = [0.00 0.45 0.74];
f = figure('Position', [60 60 1500 520], 'Color', 'w');
ticks = 90:20:270;

% panel 1: response curve
ax1 = subplot(1, 3, 1); hold(ax1, 'on');
plot(ax1, [90 270], [90 270], 'k--', 'LineWidth', 1.2);
legH = gobjects(0); legT = {};
for r = 1:numel(sess)
    h = plot(ax1, sess(r).x, sess(r).y, '-o', 'Color', sess(r).col, 'MarkerFaceColor', sess(r).col, 'MarkerEdgeColor', 'none', 'MarkerSize', 4, 'LineWidth', 1.2);
    legH(end + 1) = h; legT{end + 1} = sprintf('%s (binned medians)', sess(r).name); %#ok<AGROW>
end
scatter(ax1, tru + 2.5 * (rand(size(tru)) - 0.5) * 2, rep, 18, calCol, 'filled', 'MarkerFaceAlpha', 0.30);
h = errorbar(ax1, ang, med, med - q25, q75 - med, '-o', 'Color', calCol, 'MarkerFaceColor', 'w', 'MarkerEdgeColor', calCol, 'LineWidth', 1.8, 'MarkerSize', 7, 'CapSize', 6);
legH(end + 1) = h; legT{end + 1} = 'calibration: median, bars = IQR';
for i = 1:nA, text(ax1, ang(i) + 4, med(i) - 6, sprintf('%.0f', med(i)), 'FontSize', opt.fontSize - 2, 'Color', calCol); end
axis(ax1, [85 275 85 275]); axis(ax1, 'square'); grid(ax1, 'on'); box(ax1, 'on'); xticks(ax1, ticks); yticks(ax1, ticks);
xlabel(ax1, 'True location (deg)'); ylabel(ax1, 'Reported location (deg)');
legend(ax1, legH, legT, 'Location', 'northwest', 'FontSize', opt.fontSize - 2);
title(ax1, sprintf('Control (%d x %d)', nA, round(mean(n))), 'FontSize', opt.fontSize - 6);
set(ax1, 'FontSize', opt.fontSize);

% panel 2: error per angle, with d'
ax2 = subplot(1, 3, 2); hold(ax2, 'on');
plot(ax2, [85 275], [0 0], 'k--', 'LineWidth', 1.2);
errorbar(ax2, ang, bMed, bMed - bq25, bq75 - bMed, '-o', 'Color', calCol, 'MarkerFaceColor', 'w', 'MarkerEdgeColor', calCol, 'LineWidth', 1.8, 'MarkerSize', 7, 'CapSize', 6);
yl = max(40, ceil(max(abs([bq25; bq75])) / 10) * 10 + 5);
for i = 1:nA - 1
    if isfinite(dnext(i))
        c = local_iff(dnext(i) >= 1, [0.13 0.55 0.25], [0.75 0.15 0.15]);
        text(ax2, (ang(i) + ang(i + 1)) / 2, -yl + 6, sprintf('%.1f', dnext(i)), 'HorizontalAlignment', 'center', 'FontSize', opt.fontSize - 2, 'Color', c, 'FontWeight', 'bold');
    end
end
text(ax2, 88, -yl + 14, 'd'' between neighboring angles', 'FontSize', opt.fontSize - 3, 'Color', [0.3 0.3 0.3]);
axis(ax2, [85 275 -yl yl]); grid(ax2, 'on'); box(ax2, 'on'); xticks(ax2, ticks);
xlabel(ax2, 'True location (deg)'); ylabel(ax2, 'Reported - true (deg): median, bars = IQR', 'FontSize', opt.fontSize - 5);
title(ax2, 'Error per angle (+ = answered further right)', 'FontSize', opt.fontSize - 6);
set(ax2, 'FontSize', opt.fontSize);

% panel 3: first vs second half
ax3 = subplot(1, 3, 3); hold(ax3, 'on');
plot(ax3, [90 270], [90 270], 'k--', 'LineWidth', 1.2);
halfCol = [0.55 0.55 0.55; calCol]; labels = {'first half', 'second half'};
for h2 = 1:2
    if h2 == 1, m = half; else, m = ~half; end
    [mh, lo, hi] = deal(nan(nA, 1));
    for i = 1:nA
        r = rep(m & tru == ang(i));
        if numel(r) >= 2, mh(i) = median(r); lo(i) = prctile(r, 25); hi(i) = prctile(r, 75); end
    end
    errorbar(ax3, ang, mh, mh - lo, hi - mh, '-o', 'Color', halfCol(h2, :), 'MarkerFaceColor', halfCol(h2, :), 'LineWidth', 1.6, 'MarkerSize', 6, 'CapSize', 5);
end
axis(ax3, [85 275 85 275]); axis(ax3, 'square'); grid(ax3, 'on'); box(ax3, 'on'); xticks(ax3, ticks); yticks(ax3, ticks);
xlabel(ax3, 'True location (deg)'); ylabel(ax3, 'Reported location (deg)');
legend(ax3, {'identity', sprintf('%s (|err| %.1f)', labels{1}, overall.meanAbsErrFirstHalf), sprintf('%s (|err| %.1f)', labels{2}, overall.meanAbsErrSecondHalf)}, 'Location', 'northwest', 'FontSize', opt.fontSize - 2);
title(ax3, 'Learning within the block', 'FontSize', opt.fontSize);
set(ax3, 'FontSize', opt.fontSize);

sgtitle(sprintf('%s: calibration control block, profile %s, %s%s   (task degrees: 90 = left, 180 = front, 270 = right)', ...
    id, profile, stim, local_iff(poor, ', POOR flag', '')), 'Interpreter', 'none', 'FontSize', opt.fontSize + 1);

%% ---------------- save ----------------
if opt.save
    pngFile = fullfile(outDir, sprintf('%s_calibration_angles.png', id));
    csvFile = fullfile(outDir, sprintf('%s_calibration_angles.csv', id));
    saveas(f, pngFile); writetable(C, csvFile);
    fprintf('  saved %s\n        %s\n', pngFile, csvFile);
end
out = struct('subjectID', id, 'profile', profile, 'stimulus', stim, 'poorFlag', poor, 'table', C, 'overall', overall, 'file', opt.file);
end


%% ======================================================================
function id = local_subject_id(paths)
id = '';
for f = {'subjectID', 'subject', 'subjID', 'subj', 'id'}
    if isfield(paths, f{1}) && ~isempty(paths.(f{1})), id = char(paths.(f{1})); return; end
end
% fall back to a sub### token in the behavior results folder or any string field
cands = {};
if isfield(paths, 'results') && isstruct(paths.results)
    fn = fieldnames(paths.results);
    for k = 1:numel(fn), if ischar(paths.results.(fn{k})), cands{end + 1} = paths.results.(fn{k}); end, end %#ok<AGROW>
end
fn = fieldnames(paths);
for k = 1:numel(fn), if ischar(paths.(fn{k})), cands{end + 1} = paths.(fn{k}); end, end %#ok<AGROW>
for k = 1:numel(cands)
    t = regexp(cands{k}, 'sub\d{3}', 'match', 'once');
    if ~isempty(t), id = t; return; end
end
error('calibration_angles: could not read the subject ID from paths; pass ''subjectID''.');
end

function f = local_find_result(paths, id)
% the calibration result file: paths.calibrationResult, else data/<id>/ (or /behavior) next to any data path, else the task folder
fname = sprintf('%s_sonicom_calibration_result.mat', id);
if isfield(paths, 'calibrationResult') && ~isempty(paths.calibrationResult)
    f = paths.calibrationResult;
    if exist(f, 'dir') == 7, f = fullfile(f, fname); end
    return;
end
cands = {};
strs = local_all_strings(paths);
for k = 1:numel(strs)
    t = regexp(strs{k}, ['^(.*[/\\]data[/\\]' id ')'], 'tokens', 'once');   % prefix up to data/<id>
    if ~isempty(t), cands{end + 1} = fullfile(t{1}, fname); cands{end + 1} = fullfile(t{1}, 'behavior', fname); end %#ok<AGROW>
    t = regexp(strs{k}, '^(.*[/\\]data)[/\\]', 'tokens', 'once');             % any data root
    if ~isempty(t), cands{end + 1} = fullfile(t{1}, id, fname); cands{end + 1} = fullfile(t{1}, id, 'behavior', fname); end %#ok<AGROW>
end
if isfield(paths, 'sounds') && isfield(paths.sounds, 'calibrationDataDir') && ~isempty(paths.sounds.calibrationDataDir)
    cands{end + 1} = fullfile(paths.sounds.calibrationDataDir, fname);
end
cands = unique(cands, 'stable');
for k = 1:numel(cands)
    if exist(cands{k}, 'file') == 2, f = cands{k}; return; end
end
error(['calibration_angles: %s not found. Add paths.calibrationResult to effort_auditory_paths.m or pass ''file''.\n  Looked in:\n    %s'], ...
    fname, strjoin(cands, sprintf('\n    ')));
end

function strs = local_all_strings(s)
% every char field of a struct, one level of nesting
strs = {};
if ~isstruct(s), return; end
fn = fieldnames(s);
for k = 1:numel(fn)
    v = s.(fn{k});
    if ischar(v), strs{end + 1} = v; %#ok<AGROW>
    elseif isstring(v) && isscalar(v), strs{end + 1} = char(v); %#ok<AGROW>
    elseif isstruct(v) && isscalar(v)
        sub = local_all_strings(v); strs = [strs, sub]; %#ok<AGROW>
    end
end
end

function c = local_pick(vn, names)
c = '';
for k = 1:numel(names)
    m = strcmpi(vn, names{k});
    if any(m), c = vn{find(m, 1)}; return; end
end
end

function v = local_field(s, f, d)
if isstruct(s) && isfield(s, f) && ~isempty(s.(f)), v = s.(f); else, v = d; end
end

function s = local_iff(c, a, b)
if c, s = a; else, s = b; end
end
