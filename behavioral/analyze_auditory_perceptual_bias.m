function analyze_auditory_perceptual_bias(paths)
% Perceptual bias: regress the perceptual error on sound i onto the prediction error made for it
% (prediction after sound i-1), per environment, split normal vs surprise and by effort.
%   Positive slope: perceptual report shifts in the direction of the prediction (bias toward prior)
%   Slope ~ 0     : reports do not depend on prediction error (veridical perception)
%   Negative      : report shifts away from the prediction
% Usage: analyze_auditory_perceptual_bias(paths)
%
% Trial pairing (consecutive delivered sounds within one session and subblock, prediction asked)
% comes from effort_pair_trials; the merged file must be merge_sessions v2 (unique subblock index).

handgripMatPath = paths.mergedGripMat;
outDir          = paths.results.behavior;
if ~isfile(handgripMatPath)
    error('Merged grip mat not found: %s\nRun merge_sessions(paths) first.', handgripMatPath);
end
if ~exist(outDir, 'dir'), mkdir(outDir); end

minTrialsRegress = 5;

%% Colors (same palette)
color_high     = [0.3, 0.5, 0.3];
color_low      = [0.2, 0.3, 0.5];
color_normal   = [0.3, 0.35, 0.45];
color_surprise = [0.7, 0.2, 0.5];

%% Load + pair
S = load(handgripMatPath, 'data');
assert(isfield(S, 'data') && isfield(S.data, 'trials'), 'Expected merged-task MAT with data.trials');
P = effort_pair_trials(S.data);

isCP = P.subblockType == "CHANGEPOINT";
isOB = P.subblockType == "ODDBALL";
fprintf('Perceptual bias paired trials (sound with previous prediction):\n');
fprintf('  CHANGEPOINT: %d (%d surprise)\n', sum(isCP), sum(isCP & P.isSurprise));
fprintf('  ODDBALL: %d (%d surprise)\n',     sum(isOB), sum(isOB & P.isSurprise));

%% Figures 1 and 2: normal vs surprise, all effort, one per environment
local_normal_vs_surprise(P(isCP, :), 'CHANGEPOINT', fullfile(outDir, 'perceptual_bias_changepoint_normal_vs_surprise_allEffort.png'), ...
    minTrialsRegress, color_normal, color_surprise);
local_normal_vs_surprise(P(isOB, :), 'ODDBALL', fullfile(outDir, 'perceptual_bias_oddball_normal_vs_surprise_allEffort.png'), ...
    minTrialsRegress, color_normal, color_surprise);

%% Figure 3: overall slope by effort (no normal/surprise split), one panel per environment
figure('Position', [120 120 1300 600]);
subplot(1, 2, 1);
local_effort_slopes(P(isCP, :), 'CHANGEPOINT', minTrialsRegress, color_low, color_high);
subplot(1, 2, 2);
local_effort_slopes(P(isOB, :), 'ODDBALL', minTrialsRegress, color_low, color_high);
saveas(gcf, fullfile(outDir, 'perceptual_bias_effort_slopes_overall.png'));

fprintf('Saved figures to: %s\n', outDir);
end


%% ------------------------------------------------------------------------
function local_normal_vs_surprise(Psub, labelTxt, outFile, minN, color_normal, color_surprise)
figure('Position', [100 100 1100 900]);
hold on;
isSur = logical(Psub.isSurprise);
Xn = double(Psub.predictionError(~isSur)); Yn = double(Psub.perceptualError(~isSur));
Xs = double(Psub.predictionError(isSur));  Ys = double(Psub.perceptualError(isSur));

plot(Xn, Yn, 'o', 'MarkerSize', 8, 'MarkerFaceColor', color_normal,   'MarkerEdgeColor', [0 0 0]);
plot(Xs, Ys, 'o', 'MarkerSize', 8, 'MarkerFaceColor', color_surprise, 'MarkerEdgeColor', [0 0 0]);

[bN, bintN, okN] = local_fit(Xn, Yn, minN);
[bS, bintS, okS] = local_fit(Xs, Ys, minN);

xL = [min(double(Psub.predictionError)), max(double(Psub.predictionError))];
if numel(Psub.predictionError) >= 2 && all(isfinite(xL)) && xL(1) < xL(2)
    xfit = linspace(xL(1), xL(2), 200);
    if okN, plot(xfit, bN(1) + bN(2) * xfit, '-', 'Color', color_normal,   'LineWidth', 2.5); end
    if okS, plot(xfit, bS(1) + bS(2) * xfit, '-', 'Color', color_surprise, 'LineWidth', 2.5); end
end
if ~okN, fprintf('%s normal: too few trials for regress (n=%d)\n', labelTxt, numel(Xn)); end
if ~okS, fprintf('%s surprise: too few trials for regress (n=%d)\n', labelTxt, numel(Xs)); end

xline(0, '--k', 'LineWidth', 1.5);
yline(0, '--k', 'LineWidth', 1.5);
xlabel('Prediction Error (true - predicted, deg)', 'FontSize', 22);
ylabel('Perceptual Error (true - reported, deg)', 'FontSize', 22);
title(sprintf('%s Bias: Normal vs Surprise (all effort)', labelTxt), 'FontSize', 28);
grid on;
set(gca, 'FontSize', 20, 'LineWidth', 1.5);
legEntries = {'Normal trials', 'Surprise trials'};
if okN, legEntries{end+1} = sprintf('Normal slope = %.3f', bN(2)); end
if okS, legEntries{end+1} = sprintf('Surprise slope = %.3f', bS(2)); end
legend(legEntries, 'Location', 'best', 'FontSize', 16);
hold off;
saveas(gcf, outFile);

if okN, fprintf('%s normal slope = %.4f (95%% CI [%.4f, %.4f], n=%d)\n', labelTxt, bN(2), bintN(2,1), bintN(2,2), numel(Xn)); end
if okS, fprintf('%s surprise slope = %.4f (95%% CI [%.4f, %.4f], n=%d)\n', labelTxt, bS(2), bintS(2,1), bintS(2,2), numel(Xs)); end
end

function local_effort_slopes(Psub, labelTxt, minN, color_low, color_high)
effNames = {"LOW_EFFORT", "HIGH_EFFORT"};
colors   = {color_low, color_high};
slopes = nan(1, 2); lo = nan(1, 2); hi = nan(1, 2); ns = zeros(1, 2);
hold on;
for i = 1:2
    m = Psub.effortType == effNames{i};
    X = double(Psub.predictionError(m)); Y = double(Psub.perceptualError(m));
    ns(i) = numel(X);
    [b, bint, ok] = local_fit(X, Y, minN);
    if ok
        slopes(i) = b(2); lo(i) = bint(2,1); hi(i) = bint(2,2);
        errorbar(i, slopes(i), slopes(i) - lo(i), hi(i) - slopes(i), 'o', ...
            'Color', colors{i}, 'MarkerFaceColor', colors{i}, 'MarkerSize', 10, 'LineWidth', 2, 'CapSize', 10);
        fprintf('%s %s slope = %.4f (95%% CI [%.4f, %.4f], n=%d)\n', labelTxt, effNames{i}, slopes(i), lo(i), hi(i), ns(i));
    else
        fprintf('%s %s: too few trials for regress (n=%d)\n', labelTxt, effNames{i}, ns(i));
    end
end
yline(0, '--k', 'LineWidth', 1.5);
xlim([0.5 2.5]); xticks(1:2); xticklabels({'LOW', 'HIGH'});
ylabel('Perceptual Bias Slope', 'FontSize', 22);
title(sprintf('%s: Overall Bias by Effort', labelTxt), 'FontSize', 26);
set(gca, 'FontSize', 20, 'LineWidth', 1.5);
grid on;
hold off;
end

function [b, bint, ok] = local_fit(X, Y, minN)
b = [NaN; NaN]; bint = nan(2, 2); ok = false;
good = isfinite(X) & isfinite(Y);
X = X(good); Y = Y(good);
if numel(X) >= minN && std(X) >= 1e-9
    try
        [b, bint] = regress(Y(:), [ones(numel(X), 1), X(:)]);
        ok = true;
    catch
        ok = false;
    end
end
end
