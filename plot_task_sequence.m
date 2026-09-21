function plot_task_sequence(paths)
% sound angles across all trials
% Pink markers = surprise events (hazardTrue == 1), hazard rate is 0.33, sigma is 15 deg
% Usage: plot_task_sequence(paths)

handgripMatPath = paths.mergedGripMat;
outDir          = paths.figureDir;
if ~isfile(handgripMatPath)
    error('Merged grip mat not found: %s\nRun merge_sessions(paths) first.', handgripMatPath);
end
if ~exist(outDir, 'dir'), mkdir(outDir); end

%% Options
showReports = 1; % 1 = overlay perceptual reports alongside true sounds, 0 = sounds only

%% Load
S = load(handgripMatPath);
assert(isfield(S, 'data') && isfield(S.data, 'trials'), 'Expected merged-task MAT with data.trials');
T = S.data.trials;

% Keep only MAIN phase trials with a sound played
keep = true(height(T),1);
if ismember('phase', T.Properties.VariableNames)
    keep = keep & strcmpi(string(T.phase), 'MAIN');
end
if ismember('soundPlayed', T.Properties.VariableNames)
    keep = keep & logical(T.soundPlayed);
end
keep = keep & isfinite(T.soundAngleDeg);
T = T(keep,:);

% Sort by presentation order
if ismember('soundOnset', T.Properties.VariableNames) && any(isfinite(T.soundOnset))
    [~, ord] = sort(double(T.soundOnset));
    T = T(ord,:);
elseif ismember('plannedSoundTrialIndex', T.Properties.VariableNames)
    [~, ord] = sort(double(T.plannedSoundTrialIndex));
    T = T(ord,:);
end

nTrials = height(T);
trialNum = (1:nTrials)';
angles = double(T.soundAngleDeg);

% Identify surprise events (hazardTrue == 1)
isSurprise = false(nTrials,1);
if ismember('hazardTrue', T.Properties.VariableNames)
    hz = T.hazardTrue;
    if isnumeric(hz) || islogical(hz)
        isSurprise = double(hz) == 1 & isfinite(double(hz));
    else
        isSurprise = upper(string(hz)) == "1" | upper(string(hz)) == "TRUE";
    end
end

% Build condition label per trial: e.g. "NO\nCP" for NO_EFFORT + CHANGEPOINT
effortType = upper(string(T.effortType));
subblockType = upper(string(T.subblockType));

effortShort = repmat("", nTrials, 1);
effortShort(effortType == "NO_EFFORT") = "NO";
effortShort(effortType == "LOW_EFFORT") = "LOW";
effortShort(effortType == "HIGH_EFFORT") = "HIGH";

subShort = repmat("", nTrials, 1);
subShort(subblockType == "CHANGEPOINT") = "CP";
subShort(subblockType == "ODDBALL") = "OB";
subShort(subblockType == "RANDOM") = "RND";

condLabel = effortShort + " " + subShort;

% Detect block boundaries (where condition changes)
blockStarts = [1];
blockEnds = [];
for i = 2:nTrials
    if condLabel(i) ~= condLabel(i-1)
        blockStarts(end+1) = i; %#ok<AGROW>
        blockEnds(end+1) = i - 1; %#ok<AGROW>
    end
end
blockEnds(end+1) = nTrials;
nBlocks = numel(blockStarts);

%% Colors
color_normal = [0.3, 0.3, 0.6];
color_surprise = [0.85, 0.15, 0.5];
color_report = [0.1, 0.7, 0.4];

% Background shading colors per effort (light pastel)
shade_no   = [0.95, 0.85, 0.85];   % light red
shade_low  = [0.85, 0.85, 0.95];   % light blue
shade_high = [0.85, 0.95, 0.85];   % light green
shade_default = [0.93, 0.93, 0.93];

%% Plot
figure('Position', [50 50 1800 700]);
hold on;

% Draw background shading per block
for bl = 1:nBlocks
    xL = blockStarts(bl) - 0.5;
    xR = blockEnds(bl) + 0.5;

    eff = effortType(blockStarts(bl));
    if eff == "NO_EFFORT"
        c = shade_no;
    elseif eff == "LOW_EFFORT"
        c = shade_low;
    elseif eff == "HIGH_EFFORT"
        c = shade_high;
    else
        c = shade_default;
    end

    fill([xL xR xR xL], [90 90 270 270], c, 'EdgeColor', 'none', 'FaceAlpha', 0.5, 'HandleVisibility', 'off');
end

% Connect consecutive trials with a thin line
plot(trialNum, angles, '-', 'Color', [0.6 0.6 0.6 0.4], 'LineWidth', 0.8, 'HandleVisibility', 'off');

% Plot normal trials
isNorm = ~isSurprise;
hNorm = plot(trialNum(isNorm), angles(isNorm), 'o', ...
    'MarkerSize', 7, 'MarkerFaceColor', color_normal, 'MarkerEdgeColor', [0 0 0], 'LineWidth', 0.5);

% Plot surprise trials
hSur = plot(trialNum(isSurprise), angles(isSurprise), 'o', ...
    'MarkerSize', 10, 'MarkerFaceColor', color_surprise, 'MarkerEdgeColor', [0 0 0], 'LineWidth', 1.2);

% Overlay perceptual reports if enabled
hReport = [];
if showReports && ismember('perceptualReportDeg', T.Properties.VariableNames)
    reports = double(T.perceptualReportDeg);
    hasReport = isfinite(reports);

    % Offset report dots slightly to the right so they sit side by side
    xOffset = 0.25;

    plot(trialNum(hasReport) + xOffset, reports(hasReport), '-', ...
        'Color', [0.1 0.7 0.4 0.3], 'LineWidth', 0.8, 'HandleVisibility', 'off');
    hReport = plot(trialNum(hasReport) + xOffset, reports(hasReport), 'd', ...
        'MarkerSize', 6, 'MarkerFaceColor', color_report, 'MarkerEdgeColor', [0 0 0], 'LineWidth', 0.4);

    fprintf('Perceptual reports plotted: %d / %d trials\n', sum(hasReport), nTrials);
end

% Block boundary lines and x-axis tick labels
tickPos = zeros(nBlocks,1);
tickLabels = strings(nBlocks,1);
for bl = 1:nBlocks
    tickPos(bl) = (blockStarts(bl) + blockEnds(bl)) / 2;
    tickLabels(bl) = effortShort(blockStarts(bl)) + " " + subShort(blockStarts(bl));

    if bl > 1
        xline(blockStarts(bl) - 0.5, '-', 'Color', [0.4 0.4 0.4], 'LineWidth', 1.2, 'HandleVisibility', 'off');
    end
end

xlim([0.5, nTrials + 0.5]);
ylim([85, 275]);
yticks([90 135 180 225 270]);
xticks(tickPos);
xticklabels(tickLabels);

xlabel('Block (Effort + Subblock)', 'FontSize', 20);
ylabel('Sound Angle (deg)', 'FontSize', 20);
title('Task Sequence: Sound Angles Across Trials', 'FontSize', 26);
set(gca, 'FontSize', 14, 'LineWidth', 1.2);
grid on;

if ~isempty(hReport)
    legend([hNorm, hSur, hReport], {'True sound','Surprise (hazard=1)','Perceptual report'}, 'Location', 'best', 'FontSize', 14);
else
    legend([hNorm, hSur], {'Normal','Surprise (hazard=1)'}, 'Location', 'best', 'FontSize', 14);
end
hold off;

% Print summary
fprintf('Total MAIN sound trials: %d\n', nTrials);
fprintf('Surprise events (hazard=1): %d (%.1f%%)\n', sum(isSurprise), 100*sum(isSurprise)/nTrials);
fprintf('\nBlock breakdown:\n');
for bl = 1:nBlocks
    nB = blockEnds(bl) - blockStarts(bl) + 1;
    nSur = sum(isSurprise(blockStarts(bl):blockEnds(bl)));
    fprintf('  Block %2d: trials %3d-%3d | %s | n=%d | surprise=%d\n', ...
        bl, blockStarts(bl), blockEnds(bl), tickLabels(bl), nB, nSur);
end

saveas(gcf, fullfile(outDir, 'task_sequence_sound_angles.png'));
fprintf('\nSaved to: %s\n', fullfile(outDir, 'task_sequence_sound_angles.png'));
end 