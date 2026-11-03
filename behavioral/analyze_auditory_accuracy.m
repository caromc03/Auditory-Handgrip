function analyze_auditory_accuracy(paths)
% Perceptual report accuracy
% True- Reported so positive means reported to LEFT of true angle
% Usage: analyze_auditory_accuracy(paths)

handgripMatPath = paths.mergedGripMat;
outDir          = paths.results.behavior;
if ~isfile(handgripMatPath)
    error('Merged grip mat not found: %s\nRun merge_sessions(paths) first.', handgripMatPath);
end
if ~exist(outDir, 'dir'), mkdir(outDir); end

%% Plot style colors (same palette as analyze_pupil_handgrip)
color_high = [0.3, 0.5, 0.3];
color_low = [0.2, 0.3, 0.5];
color_avg = [0.15, 0.15, 0.15];
color_cp = [0.2, 0.6, 0.8];
color_ob = [0.7, 0.2, 0.5];

%% Load
S = load(handgripMatPath);
assert(isfield(S, 'data') && isfield(S.data, 'trials'), 'Expected merged-task MAT with data.trials');
T = S.data.trials;

% Keep successful MAIN trials with perceptual report
keep = true(height(T),1);
if ismember('phase', T.Properties.VariableNames)
    keep = keep & strcmpi(cellstr(string(T.phase)), 'MAIN');
end
if ismember('success', T.Properties.VariableNames)
    keep = keep & logical(T.success);
end
if ismember('soundPlayed', T.Properties.VariableNames)
    keep = keep & logical(T.soundPlayed);
end
if ismember('nSoundsPlayed', T.Properties.VariableNames)
    keep = keep & (double(T.nSoundsPlayed) <= 1);
end
keep = keep & isfinite(T.soundAngleDeg) & isfinite(T.perceptualReportDeg);
T = T(keep, :);

subType = upper(string(T.subblockType));
effType = upper(string(T.effortType));

isCP = subType == "CHANGEPOINT";
isOB = subType == "ODDBALL";

fprintf('Perceptual accuracy trials:\n');
fprintf('  CHANGEPOINT: %d\n', sum(isCP));
fprintf('  ODDBALL: %d\n', sum(isOB));
if ismember('sessionNum', T.Properties.VariableNames)
    for sn = unique(double(T.sessionNum))'
        fprintf('  session %d: %d trials (%s)\n', sn, sum(double(T.sessionNum) == sn), strjoin(unique(cellstr(subType(double(T.sessionNum) == sn)))', '+'));
    end
end

%% Figure 1: CP vs OB pooled across effort
figure('Position', [100 100 1100 900]);
hold on;

plot(T.soundAngleDeg(isCP), T.perceptualReportDeg(isCP), 'o', ...
    'MarkerSize', 8, 'MarkerFaceColor', color_cp, 'MarkerEdgeColor', [0 0 0]);
plot(T.soundAngleDeg(isOB), T.perceptualReportDeg(isOB), 'o', ...
    'MarkerSize', 8, 'MarkerFaceColor', color_ob, 'MarkerEdgeColor', [0 0 0]);

plot([90 270], [90 270], '--k', 'LineWidth', 2);

xlabel('True Sound Location (deg)', 'FontSize', 22);
ylabel('Perceptual Report (deg)', 'FontSize', 22);
title('Perceptual Accuracy: Changepoint vs Oddball (all effort)', 'FontSize', 28);
xlim([90 270]); ylim([90 270]);
xticks([90 180 270]); yticks([90 180 270]);
grid on;
set(gca, 'FontSize', 20, 'LineWidth', 1.5);
legend({'Changepoint','Oddball'}, 'Location', 'best', 'FontSize', 18);
hold off;
saveas(gcf, fullfile(outDir, 'perceptual_accuracy_cp_vs_ob_allEffort.png'));

fprintf('\nFigure 1 perceptual report error (true - reported), pooled across efforts:\n');

Tin = T(isCP,:);
if isempty(Tin)
    fprintf('  %-11s n=0\n', 'CHANGEPOINT');
else
    err = mod((double(Tin.soundAngleDeg) - double(Tin.perceptualReportDeg)) + 180, 360) - 180;
    fprintf('  %-11s n=%3d | mean=%+6.2f deg | sd=%6.2f deg | mean|err|=%6.2f deg\n', ...
        'CHANGEPOINT', numel(err), mean(err, 'omitnan'), std(err, 'omitnan'), mean(abs(err), 'omitnan'));
end

Tin = T(isOB,:);
if isempty(Tin)
    fprintf('  %-11s n=0\n', 'ODDBALL');
else
    err = mod((double(Tin.soundAngleDeg) - double(Tin.perceptualReportDeg)) + 180, 360) - 180;
    fprintf('  %-11s n=%3d | mean=%+6.2f deg | sd=%6.2f deg | mean|err|=%6.2f deg\n', ...
        'ODDBALL', numel(err), mean(err, 'omitnan'), std(err, 'omitnan'), mean(abs(err), 'omitnan'));
end

%% Figure 2: All statistical conditions by effort (CP + OB pooled)
Tsub = T(isCP | isOB,:);
labelTxt = 'CHANGEPOINT + ODDBALL';
outFile = fullfile(outDir, 'perceptual_accuracy_by_effort_all.png');

if isempty(Tsub)
    fprintf('No trials for %s. Skipping figure.\n', labelTxt);
else
    isLow = upper(string(Tsub.effortType)) == "LOW_EFFORT";
    isHigh = upper(string(Tsub.effortType)) == "HIGH_EFFORT";

    figure('Position', [120 120 1100 900]);
    hold on;

    plot(Tsub.soundAngleDeg(isLow), Tsub.perceptualReportDeg(isLow), 'o', ...
        'MarkerSize', 8, 'MarkerFaceColor', color_low, 'MarkerEdgeColor', [0 0 0]);
    plot(Tsub.soundAngleDeg(isHigh), Tsub.perceptualReportDeg(isHigh), 'o', ...
        'MarkerSize', 8, 'MarkerFaceColor', color_high, 'MarkerEdgeColor', [0 0 0]);

    x = double(Tsub.soundAngleDeg(:));
    y = double(Tsub.perceptualReportDeg(:));
%     if numel(x) >= 5
%         p = polyfit(x, y, 1);
%         xfit = linspace(90, 270, 200);
%         yfit = polyval(p, xfit);
%         plot(xfit, yfit, '-', 'Color', color_avg, 'LineWidth', 2.5);
%     end

    plot([90 270], [90 270], '--k', 'LineWidth', 2);

    xlabel('True Sound Location (deg)', 'FontSize', 22);
    ylabel('Perceptual Report (deg)', 'FontSize', 22);
    title(sprintf('Perceptual Accuracy: %s by Effort', labelTxt), 'FontSize', 28);
    xlim([90 270]); ylim([90 270]);
    xticks([90 180 270]); yticks([90 180 270]);
    grid on;
    set(gca, 'FontSize', 20, 'LineWidth', 1.5);
    legend({'LOW EFFORT','HIGH EFFORT'}, 'Location', 'best', 'FontSize', 16);
    hold off;

    saveas(gcf, outFile);

    fprintf('\n%s perceptual report error (true - reported):\n', labelTxt);

    Tin = Tsub(isLow,:);
    if isempty(Tin)
        fprintf('  %-11s n=0\n', 'LOW_EFFORT');
    else
        err = mod((double(Tin.soundAngleDeg) - double(Tin.perceptualReportDeg)) + 180, 360) - 180;
        fprintf('  %-11s n=%3d | mean=%+6.2f deg | sd=%6.2f deg | mean|err|=%6.2f deg\n', 'LOW_EFFORT', numel(err), mean(err, 'omitnan'), std(err, 'omitnan'), mean(abs(err), 'omitnan'));
    end

    Tin = Tsub(isHigh,:);
    if isempty(Tin)
        fprintf('  %-11s n=0\n', 'HIGH_EFFORT');
    else
        err = mod((double(Tin.soundAngleDeg) - double(Tin.perceptualReportDeg)) + 180, 360) - 180;
        fprintf('  %-11s n=%3d | mean=%+6.2f deg | sd=%6.2f deg | mean|err|=%6.2f deg\n', 'HIGH_EFFORT', numel(err), mean(err, 'omitnan'), std(err, 'omitnan'), mean(abs(err), 'omitnan'));
    end

    Tin = Tsub;
    if isempty(Tin)
        fprintf('  %-11s n=0\n', 'ALL');
    else
        err = mod((double(Tin.soundAngleDeg) - double(Tin.perceptualReportDeg)) + 180, 360) - 180;
        fprintf('  %-11s n=%3d | mean=%+6.2f deg | sd=%6.2f deg | mean|err|=%6.2f deg\n', 'ALL', numel(err), mean(err, 'omitnan'), std(err, 'omitnan'), mean(abs(err), 'omitnan'));
    end
end

fprintf('Saved figures to: %s\n', outDir);
end