function analyze_auditory_bias_after_surprise(paths)
% Perceptual bias slope as a function of trials since the last surprise (lag 0 = the surprise
% trial itself, i.e. the changepoint / oddball sound), per environment, for LOW / HIGH effort and
% ALL trials. Slope = regression of perceptual error on the preceding prediction error.
% Usage: analyze_auditory_bias_after_surprise(paths)
%
% Pairs come from effort_pair_trials (consecutive delivered sounds within one session and subblock).
% Lags are counted along the delivered-sound sequence of each subblock and reset at the next surprise.

handgripMatPath = paths.mergedGripMat;
outDir          = paths.results.behavior;
if ~isfile(handgripMatPath)
    error('Merged grip mat not found: %s\nRun merge_sessions(paths) first.', handgripMatPath);
end
if ~exist(outDir, 'dir'), mkdir(outDir); end

lags = 0:4;
minTrialsRegress = 3;

%% Colors (same palette)
color_high = [0.3, 0.5, 0.3];
color_low  = [0.2, 0.3, 0.5];
color_avg  = [0.15, 0.15, 0.15];

%% Load + pair
S = load(handgripMatPath, 'data');
assert(isfield(S, 'data') && isfield(S.data, 'trials'), 'Expected merged-task MAT with data.trials');
P = effort_pair_trials(S.data);
P.lagAfterSurprise = local_lags(P, max(lags));

local_one_environment(P(P.subblockType == "CHANGEPOINT", :), 'CHANGEPOINT', ...
    fullfile(outDir, 'perceptual_bias_after_surprise_changepoint.png'), lags, minTrialsRegress, color_low, color_high, color_avg);
local_one_environment(P(P.subblockType == "ODDBALL", :), 'ODDBALL', ...
    fullfile(outDir, 'perceptual_bias_after_surprise_oddball.png'), lags, minTrialsRegress, color_low, color_high, color_avg);

fprintf('Saved figures to: %s\n', outDir);
end


%% ------------------------------------------------------------------------
function lag = local_lags(P, maxLag)
% Trials since the last surprise within each (session, subblock), in delivered-sound order.
% NaN = no surprise yet in this subblock, or more than maxLag trials after the last one.
n = height(P);
lag = nan(n, 1);
key = [double(P.sessionNum), double(P.globalSubblockIndex)];
[~, ~, grp] = unique(key, 'rows');
for g = 1:max(grp)
    idx = find(grp == g);
    [~, ord] = sort(double(P.soundTrialIndex(idx)));
    idx = idx(ord);
    sur = find(logical(P.isSurprise(idx)));
    for s = 1:numel(sur)
        i0 = sur(s);
        if s < numel(sur), nextSur = sur(s + 1); else, nextSur = inf; end
        last = min([i0 + maxLag, nextSur - 1, numel(idx)]);
        jj = i0:last;
        lag(idx(jj)) = jj - i0;
    end
end
end

function local_one_environment(Psub, subName, outFile, lags, minN, color_low, color_high, color_avg)
if isempty(Psub)
    fprintf('No paired rows for %s. Skipping.\n', subName);
    return;
end
fprintf('\n%s lag counts (all effort):\n', subName);
fprintf('  surprise events (hazard==1): %d\n', sum(Psub.isSurprise));
for L = lags
    fprintf('  lag %d: %d trials\n', L, sum(Psub.lagAfterSurprise == L));
end

condNames  = {"LOW_EFFORT", "HIGH_EFFORT", "ALL"};
condColors = {color_low, color_high, color_avg};
legLabels  = {'LOW EFFORT', 'HIGH EFFORT', 'AVERAGE'};
xJitter    = [-0.08, 0.00, 0.08];

nC = numel(condNames); nL = numel(lags);
slopes = nan(nC, nL); lo = nan(nC, nL); hi = nan(nC, nL); ns = zeros(nC, nL);
for c = 1:nC
    for k = 1:nL
        m = Psub.lagAfterSurprise == lags(k);
        if ~strcmp(condNames{c}, "ALL"), m = m & (Psub.effortType == condNames{c}); end
        X = double(Psub.predictionError(m)); Y = double(Psub.perceptualError(m));
        ns(c, k) = numel(X);
        [b, bint, ok] = local_fit(X, Y, minN);
        if ok
            slopes(c, k) = b(2); lo(c, k) = bint(2, 1); hi(c, k) = bint(2, 2);
        else
            fprintf('%s %s lag %d: too few trials for regress (n=%d)\n', subName, condNames{c}, lags(k), ns(c, k));
        end
    end
end

figure('Position', [120 120 1200 700]);
hold on;
hLeg = gobjects(1, nC);
for c = 1:nC
    hLeg(c) = plot(NaN, NaN, 'o-', 'Color', condColors{c}, 'MarkerFaceColor', condColors{c}, 'MarkerSize', 9, 'LineWidth', 2);
end
for c = 1:nC
    for k = 1:nL
        if ~isfinite(slopes(c, k)), continue; end
        x = lags(k) + xJitter(c);
        errorbar(x, slopes(c, k), slopes(c, k) - lo(c, k), hi(c, k) - slopes(c, k), 'o', ...
            'Color', condColors{c}, 'MarkerFaceColor', condColors{c}, 'MarkerSize', 9, 'LineWidth', 2, 'CapSize', 8, 'HandleVisibility', 'off');
    end
    ok = isfinite(slopes(c, :));
    if any(ok)
        plot(lags(ok) + xJitter(c), slopes(c, ok), '-', 'Color', condColors{c}, 'LineWidth', 2, 'HandleVisibility', 'off');
    end
end
yline(0, '--k', 'LineWidth', 1.5, 'HandleVisibility', 'off');
xlim([min(lags) - 0.4, max(lags) + 0.4]);
xticks(lags);
xlabel('Trials After Surprise (0 = surprise trial)', 'FontSize', 22);
ylabel('Perceptual Bias Slope', 'FontSize', 22);
title(sprintf('%s: Perceptual Bias After Surprise', strrep(subName, '_', ' ')), 'FontSize', 28);
set(gca, 'FontSize', 20, 'LineWidth', 1.5);
grid on;
legend(hLeg, legLabels, 'Location', 'best', 'FontSize', 16);
hold off;
saveas(gcf, outFile);

fprintf('\n%s slope summary by lag:\n', subName);
for c = 1:nC
    fprintf('  %s\n', condNames{c});
    for k = 1:nL
        if isfinite(slopes(c, k))
            fprintf('    lag %d: slope=%.4f CI=[%.4f %.4f] n=%d\n', lags(k), slopes(c, k), lo(c, k), hi(c, k), ns(c, k));
        else
            fprintf('    lag %d: slope=NaN n=%d\n', lags(k), ns(c, k));
        end
    end
end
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
