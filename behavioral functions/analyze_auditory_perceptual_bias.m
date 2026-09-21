function analyze_auditory_perceptual_bias(paths)
% Perceptual bias
% Positive slope: perceptual report shifts in direction of prediction (bias towards prior)
% Slope ≈ 0: perceptual reports don't depend on prediction errors (perception is veridical, no bias)
% Negative: prediction was to the left of the actual sound, but report went to the right (opposite direction)
% Usage: analyze_auditory_perceptual_bias(paths)

handgripMatPath = paths.mergedGripMat;
outDir          = paths.figureDir;
if ~isfile(handgripMatPath)
    error('Merged grip mat not found: %s\nRun merge_sessions(paths) first.', handgripMatPath);
end
if ~exist(outDir, 'dir'), mkdir(outDir); end

minTrialsRegress = 5;

%% Colors (same palette)
color_high = [0.3, 0.5, 0.3];
color_low = [0.2, 0.3, 0.5];
color_no = [0.7, 0.2, 0.2];
color_normal = [0.3, 0.35, 0.45];
color_surprise = [0.7, 0.2, 0.5];

%% Load + build paired trial table
S = load(handgripMatPath);
assert(isfield(S, 'data') && isfield(S.data, 'trials'), 'Expected merged-task MAT with data.trials');
T = S.data.trials;

keep = true(height(T),1);
if ismember('phase', T.Properties.VariableNames)
    keep = keep & strcmpi(string(T.phase), 'MAIN');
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
T = T(keep,:);

assert(ismember('globalSubblockIndex', T.Properties.VariableNames), 'Expected globalSubblockIndex in data.trials');

P = table();
uBlocks = unique(double(T.globalSubblockIndex));

for b = 1:numel(uBlocks)
    Tb = T(double(T.globalSubblockIndex) == uBlocks(b), :);
    if isempty(Tb)
        continue;
    end

    if ismember('plannedSoundTrialIndex', Tb.Properties.VariableNames)
        [~, ord] = sort(double(Tb.plannedSoundTrialIndex));
        Tb = Tb(ord,:);
    elseif ismember('soundOnset', Tb.Properties.VariableNames)
        [~, ord] = sort(double(Tb.soundOnset));
        Tb = Tb(ord,:);
    end

    n = height(Tb);
    if n < 2
        continue;
    end

    for i = 2:n
        prev = Tb(i-1,:);
        cur = Tb(i,:);

        if ~ismember('predictionAsked', Tb.Properties.VariableNames) || ~logical(prev.predictionAsked)
            continue;
        end
        if ~isfinite(prev.predictedNextDeg) || ~isfinite(prev.predictionTargetAngleDeg)
            continue;
        end

        predErr = mod((double(prev.predictionTargetAngleDeg) - double(prev.predictedNextDeg)) + 180, 360) - 180;
        percErr = mod((double(cur.soundAngleDeg) - double(cur.perceptualReportDeg)) + 180, 360) - 180;

        row = table();
        row.subblockType = upper(string(cur.subblockType));
        row.effortType = upper(string(cur.effortType));
        row.globalSubblockIndex = double(cur.globalSubblockIndex);
        row.soundTrialIndex = double(cur.plannedSoundTrialIndex);
        row.isSurprise = logical(cur.hazardTrue);
        row.predictionError = predErr;
        row.perceptualError = percErr;

        P = [P; row]; %#ok<AGROW>
    end
end

isCP = P.subblockType == "CHANGEPOINT";
isOB = P.subblockType == "ODDBALL";

fprintf('Perceptual bias paired trials (sound with previous prediction):\n');
fprintf('  CHANGEPOINT: %d\n', sum(isCP));
fprintf('  ODDBALL: %d\n', sum(isOB));

%% Figure 1: Changepoint normal vs surprise (all effort)
Psub = P(isCP,:);
labelTxt = 'CHANGEPOINT';
outFile = fullfile(outDir, 'perceptual_bias_changepoint_normal_vs_surprise_allEffort.png');

figure('Position', [100 100 1100 900]);
hold on;

isSur = logical(Psub.isSurprise);
Xn = double(Psub.predictionError(~isSur));
Yn = double(Psub.perceptualError(~isSur));
Xs = double(Psub.predictionError(isSur));
Ys = double(Psub.perceptualError(isSur));

plot(Xn, Yn, 'o', 'MarkerSize', 8, 'MarkerFaceColor', color_normal, 'MarkerEdgeColor', [0 0 0]);
plot(Xs, Ys, 'o', 'MarkerSize', 8, 'MarkerFaceColor', color_surprise, 'MarkerEdgeColor', [0 0 0]);

okN = false;
bN = [NaN; NaN];
bintN = [NaN NaN; NaN NaN];
good = isfinite(Xn) & isfinite(Yn);
Xtmp = Xn(good);
Ytmp = Yn(good);
if numel(Xtmp) >= minTrialsRegress && std(Xtmp, 'omitnan') >= 1e-9
    Xmat = [ones(numel(Xtmp),1), Xtmp(:)];
    try
        [bN, bintN] = regress(Ytmp(:), Xmat);
        okN = true;
    catch
        okN = false;
    end
end

okS = false;
bS = [NaN; NaN];
bintS = [NaN NaN; NaN NaN];
good = isfinite(Xs) & isfinite(Ys);
Xtmp = Xs(good);
Ytmp = Ys(good);
if numel(Xtmp) >= minTrialsRegress && std(Xtmp, 'omitnan') >= 1e-9
    Xmat = [ones(numel(Xtmp),1), Xtmp(:)];
    try
        [bS, bintS] = regress(Ytmp(:), Xmat);
        okS = true;
    catch
        okS = false;
    end
end

xL = [min(double(Psub.predictionError), [], 'omitnan'), max(double(Psub.predictionError), [], 'omitnan')];
if all(isfinite(xL)) && xL(1) < xL(2)
    xfit = linspace(xL(1), xL(2), 200);
    if okN
        yfitN = bN(1) + bN(2) * xfit;
        plot(xfit, yfitN, '-', 'Color', color_normal, 'LineWidth', 2.5);
    else
        fprintf('%s normal: too few trials for regress (n=%d)\n', labelTxt, numel(Xn));
    end
    if okS
        yfitS = bS(1) + bS(2) * xfit;
        plot(xfit, yfitS, '-', 'Color', color_surprise, 'LineWidth', 2.5);
    else
        fprintf('%s surprise: too few trials for regress (n=%d)\n', labelTxt, numel(Xs));
    end
end

xline(0, '--k', 'LineWidth', 1.5);
yline(0, '--k', 'LineWidth', 1.5);

xlabel('Prediction Error (true - predicted, deg)', 'FontSize', 22);
ylabel('Perceptual Error (true - reported, deg)', 'FontSize', 22);
title(sprintf('%s Bias: Normal vs Surprise (all effort)', labelTxt), 'FontSize', 28);
grid on;
set(gca, 'FontSize', 20, 'LineWidth', 1.5);
legEntries = {'Normal trials','Surprise trials'};
if okN
    legEntries{end+1} = sprintf('Normal slope = %.3f', bN(2));
end
if okS
    legEntries{end+1} = sprintf('Surprise slope = %.3f', bS(2));
end
legend(legEntries, 'Location', 'best', 'FontSize', 16);
hold off;
saveas(gcf, outFile);

if okN
    fprintf('%s normal slope = %.4f (95%% CI [%.4f, %.4f], n=%d)\n', labelTxt, bN(2), bintN(2,1), bintN(2,2), numel(Xn));
end
if okS
    fprintf('%s surprise slope = %.4f (95%% CI [%.4f, %.4f], n=%d)\n', labelTxt, bS(2), bintS(2,1), bintS(2,2), numel(Xs));
end

%% Figure 2: Oddball normal vs surprise (all effort)
Psub = P(isOB,:);
labelTxt = 'ODDBALL';
outFile = fullfile(outDir, 'perceptual_bias_oddball_normal_vs_surprise_allEffort.png');

figure('Position', [100 100 1100 900]);
hold on;

isSur = logical(Psub.isSurprise);
Xn = double(Psub.predictionError(~isSur));
Yn = double(Psub.perceptualError(~isSur));
Xs = double(Psub.predictionError(isSur));
Ys = double(Psub.perceptualError(isSur));

plot(Xn, Yn, 'o', 'MarkerSize', 8, 'MarkerFaceColor', color_normal, 'MarkerEdgeColor', [0 0 0]);
plot(Xs, Ys, 'o', 'MarkerSize', 8, 'MarkerFaceColor', color_surprise, 'MarkerEdgeColor', [0 0 0]);

okN = false;
bN = [NaN; NaN];
bintN = [NaN NaN; NaN NaN];
good = isfinite(Xn) & isfinite(Yn);
Xtmp = Xn(good);
Ytmp = Yn(good);
if numel(Xtmp) >= minTrialsRegress && std(Xtmp, 'omitnan') >= 1e-9
    Xmat = [ones(numel(Xtmp),1), Xtmp(:)];
    try
        [bN, bintN] = regress(Ytmp(:), Xmat);
        okN = true;
    catch
        okN = false;
    end
end

okS = false;
bS = [NaN; NaN];
bintS = [NaN NaN; NaN NaN];
good = isfinite(Xs) & isfinite(Ys);
Xtmp = Xs(good);
Ytmp = Ys(good);
if numel(Xtmp) >= minTrialsRegress && std(Xtmp, 'omitnan') >= 1e-9
    Xmat = [ones(numel(Xtmp),1), Xtmp(:)];
    try
        [bS, bintS] = regress(Ytmp(:), Xmat);
        okS = true;
    catch
        okS = false;
    end
end

xL = [min(double(Psub.predictionError), [], 'omitnan'), max(double(Psub.predictionError), [], 'omitnan')];
if all(isfinite(xL)) && xL(1) < xL(2)
    xfit = linspace(xL(1), xL(2), 200);
    if okN
        yfitN = bN(1) + bN(2) * xfit;
        plot(xfit, yfitN, '-', 'Color', color_normal, 'LineWidth', 2.5);
    else
        fprintf('%s normal: too few trials for regress (n=%d)\n', labelTxt, numel(Xn));
    end
    if okS
        yfitS = bS(1) + bS(2) * xfit;
        plot(xfit, yfitS, '-', 'Color', color_surprise, 'LineWidth', 2.5);
    else
        fprintf('%s surprise: too few trials for regress (n=%d)\n', labelTxt, numel(Xs));
    end
end

xline(0, '--k', 'LineWidth', 1.5);
yline(0, '--k', 'LineWidth', 1.5);

xlabel('Prediction Error (true - predicted, deg)', 'FontSize', 22);
ylabel('Perceptual Error (true - reported, deg)', 'FontSize', 22);
title(sprintf('%s Bias: Normal vs Surprise (all effort)', labelTxt), 'FontSize', 28);
grid on;
set(gca, 'FontSize', 20, 'LineWidth', 1.5);
legEntries = {'Normal trials','Surprise trials'};
if okN
    legEntries{end+1} = sprintf('Normal slope = %.3f', bN(2));
end
if okS
    legEntries{end+1} = sprintf('Surprise slope = %.3f', bS(2));
end
legend(legEntries, 'Location', 'best', 'FontSize', 16);
hold off;
saveas(gcf, outFile);

if okN
    fprintf('%s normal slope = %.4f (95%% CI [%.4f, %.4f], n=%d)\n', labelTxt, bN(2), bintN(2,1), bintN(2,2), numel(Xn));
end
if okS
    fprintf('%s surprise slope = %.4f (95%% CI [%.4f, %.4f], n=%d)\n', labelTxt, bS(2), bintS(2,1), bintS(2,2), numel(Xs));
end

%% Figure 3: Effort-specific overall slopes (CP + OB; no normal/surprise split)
figure('Position', [120 120 1300 600]);
subplot(1,2,1);
Psub = P(isCP,:);
labelTxt = 'CHANGEPOINT';
effNames = {"LOW_EFFORT","HIGH_EFFORT"};
colors = {color_low, color_high};
slopes = nan(1,2);
lo = nan(1,2);
hi = nan(1,2);
ns = zeros(1,2);

hold on;
for i = 1:2
    m = upper(string(Psub.effortType)) == effNames{i};
    X = double(Psub.predictionError(m));
    Y = double(Psub.perceptualError(m));
    ns(i) = numel(X);

    ok = false;
    b = [NaN; NaN];
    bint = [NaN NaN; NaN NaN];
    good = isfinite(X) & isfinite(Y);
    Xtmp = X(good);
    Ytmp = Y(good);
    if numel(Xtmp) >= minTrialsRegress && std(Xtmp, 'omitnan') >= 1e-9
        Xmat = [ones(numel(Xtmp),1), Xtmp(:)];
        try
            [b, bint] = regress(Ytmp(:), Xmat);
            ok = true;
        catch
            ok = false;
        end
    end

    if ok
        slopes(i) = b(2);
        lo(i) = bint(2,1);
        hi(i) = bint(2,2);
    else
        fprintf('%s %s: too few trials for regress (n=%d)\n', labelTxt, effNames{i}, numel(X));
    end
end

for i = 1:2
    if ~isfinite(slopes(i))
        continue;
    end
    errorbar(i, slopes(i), slopes(i)-lo(i), hi(i)-slopes(i), 'o', ...
        'Color', colors{i}, 'MarkerFaceColor', colors{i}, 'MarkerSize', 10, 'LineWidth', 2, 'CapSize', 10);
end

yline(0, '--k', 'LineWidth', 1.5);
xlim([0.5 2.5]);
xticks(1:2);
xticklabels({'LOW','HIGH'});
ylabel('Perceptual Bias Slope', 'FontSize', 22);
title(sprintf('%s: Overall Bias by Effort', labelTxt), 'FontSize', 26);
set(gca, 'FontSize', 20, 'LineWidth', 1.5);
grid on;
hold off;

for i = 1:2
    if isfinite(slopes(i))
        fprintf('%s %s slope = %.4f (95%% CI [%.4f, %.4f], n=%d)\n', ...
            labelTxt, effNames{i}, slopes(i), lo(i), hi(i), ns(i));
    end
end
subplot(1,2,2);
Psub = P(isOB,:);
labelTxt = 'ODDBALL';
effNames = {"LOW_EFFORT","HIGH_EFFORT"};
colors = {color_low, color_high};
slopes = nan(1,2);
lo = nan(1,2);
hi = nan(1,2);
ns = zeros(1,2);

hold on;
for i = 1:2
    m = upper(string(Psub.effortType)) == effNames{i};
    X = double(Psub.predictionError(m));
    Y = double(Psub.perceptualError(m));
    ns(i) = numel(X);

    ok = false;
    b = [NaN; NaN];
    bint = [NaN NaN; NaN NaN];
    good = isfinite(X) & isfinite(Y);
    Xtmp = X(good);
    Ytmp = Y(good);
    if numel(Xtmp) >= minTrialsRegress && std(Xtmp, 'omitnan') >= 1e-9
        Xmat = [ones(numel(Xtmp),1), Xtmp(:)];
        try
            [b, bint] = regress(Ytmp(:), Xmat);
            ok = true;
        catch
            ok = false;
        end
    end

    if ok
        slopes(i) = b(2);
        lo(i) = bint(2,1);
        hi(i) = bint(2,2);
    else
        fprintf('%s %s: too few trials for regress (n=%d)\n', labelTxt, effNames{i}, numel(X));
    end
end

for i = 1:2
    if ~isfinite(slopes(i))
        continue;
    end
    errorbar(i, slopes(i), slopes(i)-lo(i), hi(i)-slopes(i), 'o', ...
        'Color', colors{i}, 'MarkerFaceColor', colors{i}, 'MarkerSize', 10, 'LineWidth', 2, 'CapSize', 10);
end

yline(0, '--k', 'LineWidth', 1.5);
xlim([0.5 2.5]);
xticks(1:2);
xticklabels({'LOW','HIGH'});
ylabel('Perceptual Bias Slope', 'FontSize', 22);
title(sprintf('%s: Overall Bias by Effort', labelTxt), 'FontSize', 26);
set(gca, 'FontSize', 20, 'LineWidth', 1.5);
grid on;
hold off;

for i = 1:2
    if isfinite(slopes(i))
        fprintf('%s %s slope = %.4f (95%% CI [%.4f, %.4f], n=%d)\n', ...
            labelTxt, effNames{i}, slopes(i), lo(i), hi(i), ns(i));
    end
end
saveas(gcf, fullfile(outDir, 'perceptual_bias_effort_slopes_overall.png'));

fprintf('Saved figures to: %s\n', outDir);
end 