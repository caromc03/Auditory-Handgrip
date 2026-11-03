function plot_task_sequence(paths)
% Sound angles across all delivered MAIN trials, in presentation order (session 1 then 2).
% Background shading = effort subblock (LOW- or HIGH-dominant; effort is mixed per trial, so the
% per-trial effort is shown by marker outline: blue = LOW, green = HIGH).
% Pink markers = surprise events (hazardTrue == 1). Hazard rate and sigma are read from the file.
% Usage: plot_task_sequence(paths)

handgripMatPath = paths.mergedGripMat;
outDir          = paths.results.behavior;
if ~isfile(handgripMatPath)
    error('Merged grip mat not found: %s\nRun merge_sessions(paths) first.', handgripMatPath);
end
if ~exist(outDir, 'dir'), mkdir(outDir); end

%% Options
showReports = 1; % 1 = overlay perceptual reports alongside true sounds, 0 = sounds only

%% Load
S = load(handgripMatPath, 'data');
assert(isfield(S, 'data') && isfield(S.data, 'trials'), 'Expected merged-task MAT with data.trials');
T = S.data.trials;
vn = T.Properties.VariableNames;

hazardRate = NaN; sigma = NaN;
if isfield(S.data, 'prefs') && isfield(S.data.prefs, 'task')
    if isfield(S.data.prefs.task, 'hazardRate'), hazardRate = S.data.prefs.task.hazardRate; end
    if isfield(S.data.prefs.task, 'sigma'),      sigma      = S.data.prefs.task.sigma;      end
end

% Delivered MAIN sounds only
keep = true(height(T), 1);
if ismember('phase', vn),       keep = keep & strcmpi(cellstr(string(T.phase)), 'MAIN'); end
if ismember('soundPlayed', vn), keep = keep & logical(T.soundPlayed); end
keep = keep & isfinite(double(T.soundAngleDeg));
T = T(keep, :);
if ~ismember('sessionNum', vn), T.sessionNum = ones(height(T), 1); end

% Presentation order: session -> subblock -> planned sound index. (Never sort merged sessions by
% soundOnset: GetSecs restarts between days.)
if ismember('globalSubblockIndex', vn) && ismember('plannedSoundTrialIndex', vn)
    [~, ord] = sortrows([double(T.sessionNum), double(T.globalSubblockIndex), double(T.plannedSoundTrialIndex)]);
else
    [~, ord] = sortrows([double(T.sessionNum), double(T.soundOnset)]);
end
T = T(ord, :);

nTrials  = height(T);
trialNum = (1:nTrials)';
angles   = double(T.soundAngleDeg);

% Surprise events (hazardTrue == 1)
isSurprise = false(nTrials, 1);
if ismember('hazardTrue', vn)
    hz = T.hazardTrue;
    if isnumeric(hz) || islogical(hz)
        isSurprise = double(hz) == 1;
    else
        isSurprise = upper(string(hz)) == "1" | upper(string(hz)) == "TRUE";
    end
    isSurprise = logical(isSurprise(:));
end

% Labels
effortType   = upper(string(T.effortType));            % per trial
subblockType = upper(string(T.subblockType));
if ismember('dominantEffortType', vn)
    dominant = upper(string(T.dominantEffortType));    % per subblock
else
    dominant = effortType;
end
subShort = strings(nTrials, 1);
subShort(subblockType == "CHANGEPOINT") = "CP";
subShort(subblockType == "ODDBALL")     = "OB";
subShort(subblockType == "RANDOM")      = "RND";
domShort = strings(nTrials, 1);
domShort(dominant == "LOW_EFFORT")  = "LOW-dom";
domShort(dominant == "HIGH_EFFORT") = "HIGH-dom";
sessLbl  = string(arrayfun(@(v) sprintf('S%d', v), double(T.sessionNum), 'UniformOutput', false));

% Blocks = effort subblocks (session, unique subblock index)
if ismember('globalSubblockIndex', vn)
    blockKey = [double(T.sessionNum), double(T.globalSubblockIndex)];
else
    blockKey = [double(T.sessionNum), zeros(nTrials, 1)];
end
blockStarts = 1;
for i = 2:nTrials
    if any(blockKey(i, :) ~= blockKey(i-1, :)), blockStarts(end+1) = i; end %#ok<AGROW>
end
blockEnds = [blockStarts(2:end) - 1, nTrials];
nBlocks   = numel(blockStarts);

%% Colors
color_normal   = [0.3, 0.3, 0.6];
color_surprise = [0.85, 0.15, 0.5];
color_report   = [0.1, 0.7, 0.4];
edge_low       = [0.2, 0.3, 0.5];
edge_high      = [0.3, 0.5, 0.3];
shade_low      = [0.85, 0.85, 0.95];   % LOW-dominant subblock
shade_high     = [0.85, 0.95, 0.85];   % HIGH-dominant subblock
shade_default  = [0.93, 0.93, 0.93];

%% Plot
figure('Position', [50 50 1800 700]);
hold on;
for bl = 1:nBlocks
    xL = blockStarts(bl) - 0.5; xR = blockEnds(bl) + 0.5;
    switch dominant(blockStarts(bl))
        case "LOW_EFFORT",  c = shade_low;
        case "HIGH_EFFORT", c = shade_high;
        otherwise,          c = shade_default;
    end
    fill([xL xR xR xL], [90 90 270 270], c, 'EdgeColor', 'none', 'FaceAlpha', 0.5, 'HandleVisibility', 'off');
end

plot(trialNum, angles, '-', 'Color', [0.6 0.6 0.6 0.4], 'LineWidth', 0.8, 'HandleVisibility', 'off');

isLow  = effortType == "LOW_EFFORT";
isHigh = effortType == "HIGH_EFFORT";
hNormLow  = plot(trialNum(~isSurprise & isLow),  angles(~isSurprise & isLow),  'o', 'MarkerSize', 7, 'MarkerFaceColor', color_normal, 'MarkerEdgeColor', edge_low,  'LineWidth', 1.2);
hNormHigh = plot(trialNum(~isSurprise & isHigh), angles(~isSurprise & isHigh), 'o', 'MarkerSize', 7, 'MarkerFaceColor', color_normal, 'MarkerEdgeColor', edge_high, 'LineWidth', 1.2);
hSur      = plot(trialNum(isSurprise), angles(isSurprise), 'o', 'MarkerSize', 10, 'MarkerFaceColor', color_surprise, 'MarkerEdgeColor', [0 0 0], 'LineWidth', 1.2);

hReport = [];
if showReports && ismember('perceptualReportDeg', vn)
    reports   = double(T.perceptualReportDeg);
    hasReport = isfinite(reports);
    xOffset   = 0.25;
    plot(trialNum(hasReport) + xOffset, reports(hasReport), '-', 'Color', [0.1 0.7 0.4 0.3], 'LineWidth', 0.8, 'HandleVisibility', 'off');
    hReport = plot(trialNum(hasReport) + xOffset, reports(hasReport), 'd', 'MarkerSize', 6, 'MarkerFaceColor', color_report, 'MarkerEdgeColor', [0 0 0], 'LineWidth', 0.4);
    fprintf('Perceptual reports plotted: %d / %d trials\n', sum(hasReport), nTrials);
end

tickPos    = zeros(nBlocks, 1);
tickLabels = cell(nBlocks, 1);
for bl = 1:nBlocks
    i0 = blockStarts(bl);
    tickPos(bl)    = (blockStarts(bl) + blockEnds(bl)) / 2;
    tickLabels{bl} = sprintf('%s %s\n%s', char(sessLbl(i0)), char(subShort(i0)), char(domShort(i0)));
    if bl > 1
        xline(blockStarts(bl) - 0.5, '-', 'Color', [0.4 0.4 0.4], 'LineWidth', 1.2, 'HandleVisibility', 'off');
    end
end

xlim([0.5, nTrials + 0.5]);
ylim([85, 275]);
yticks([90 135 180 225 270]);
xticks(tickPos);
xticklabels(tickLabels);

xlabel('Session / block / effort subblock', 'FontSize', 20);
ylabel('Sound Angle (deg, internal: 90 = left, 180 = front, 270 = right)', 'FontSize', 16);
title(sprintf('Task Sequence: Sound Angles Across Trials  (hazard = %.2f, sigma = %g deg)', hazardRate, sigma), 'FontSize', 24);
set(gca, 'FontSize', 14, 'LineWidth', 1.2);
grid on;

hs = [hNormLow, hNormHigh, hSur];
ls = {'True sound (LOW trial)', 'True sound (HIGH trial)', 'Surprise (hazard = 1)'};
if ~isempty(hReport), hs(end+1) = hReport; ls{end+1} = 'Perceptual report'; end
legend(hs, ls, 'Location', 'best', 'FontSize', 14);
hold off;

fprintf('Total MAIN sound trials: %d\n', nTrials);
fprintf('Surprise events (hazard=1): %d (%.1f%%)\n', sum(isSurprise), 100 * sum(isSurprise) / max(1, nTrials));
fprintf('\nBlock breakdown:\n');
for bl = 1:nBlocks
    i0 = blockStarts(bl);
    nB = blockEnds(bl) - blockStarts(bl) + 1;
    nSur = sum(isSurprise(blockStarts(bl):blockEnds(bl)));
    nHighTrials = sum(isHigh(blockStarts(bl):blockEnds(bl)));
    fprintf('  Block %2d: trials %3d-%3d | %s %s %s | n=%d (HIGH trials %d) | surprise=%d\n', ...
        bl, blockStarts(bl), blockEnds(bl), char(sessLbl(i0)), char(subShort(i0)), char(domShort(i0)), nB, nHighTrials, nSur);
end

saveas(gcf, fullfile(outDir, 'task_sequence_sound_angles.png'));
fprintf('\nSaved to: %s\n', fullfile(outDir, 'task_sequence_sound_angles.png'));
end
