function analyze_auditory_bias_after_surprise(paths)
%  Perceptual bias after surprise (lag 0 to 4)
% Lag 0 is the surprise trial itself.
% For each subblock type (CHANGEPOINT / ODDBALL): plot LOW / HIGH effort and ALL-effort average.
% Usage: analyze_auditory_bias_after_surprise(paths)

handgripMatPath = paths.mergedGripMat;
outDir          = paths.figureDir;
if ~isfile(handgripMatPath)
    error('Merged grip mat not found: %s\nRun merge_sessions(paths) first.', handgripMatPath);
end
if ~exist(outDir, 'dir'), mkdir(outDir); end

lags = 0:4;
minTrialsRegress = 3;

%% Colors (same palette)
color_high = [0.3, 0.5, 0.3];
color_low = [0.2, 0.3, 0.5];
color_no = [0.7, 0.2, 0.2];
color_avg = [0.15, 0.15, 0.15];

%% Load + build paired data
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
        hz = cur.hazardTrue;
        isHazOne = false;
        if isnumeric(hz) || islogical(hz)
            hzv = double(hz);
            isHazOne = isfinite(hzv) && (hzv == 1);
        else
            hzs = upper(string(hz));
            isHazOne = any(hzs == "1" | hzs == "TRUE");
        end
        row.isSurprise = isHazOne;
        row.predictionError = predErr;
        row.perceptualError = percErr;

        P = [P; row]; %#ok<AGROW>
    end
end

%% CHANGEPOINT figure
subName = "CHANGEPOINT";
outFile = fullfile(outDir, 'perceptual_bias_after_surprise_changepoint.png');
Psub = P(P.subblockType == subName, :);
if isempty(Psub)
    fprintf('No paired rows for %s. Skipping.\n', subName);
else
    Psub.lagAfterSurprise = nan(height(Psub),1);
    blocks = unique(double(Psub.globalSubblockIndex));
    for b = 1:numel(blocks)
        m = double(Psub.globalSubblockIndex) == blocks(b);
        idx = find(m);
        [~, ord] = sort(double(Psub.soundTrialIndex(m)));
        idx = idx(ord);

        surprise = logical(Psub.isSurprise(idx));
        lagVec = nan(numel(idx),1);

        surIdx = find(surprise);
        for s = 1:numel(surIdx)
            i0 = surIdx(s);
            lagVec(i0) = 0;

            if s < numel(surIdx)
                nextSur = surIdx(s+1);
            else
                nextSur = inf;
            end

            lastUsable = min([i0 + max(lags), nextSur - 1, numel(idx)]);
            if lastUsable >= i0 + 1
                jj = (i0 + 1):lastUsable;
                lagVec(jj) = jj - i0;
            end
        end

        idx = idx(:);
        lagVec = lagVec(:);
        if numel(idx) ~= numel(lagVec)
            error('Lag assignment mismatch: idx=%d, lagVec=%d', numel(idx), numel(lagVec));
        end
        lagTmp = Psub.lagAfterSurprise;
        lagTmp(idx) = lagVec;
        Psub.lagAfterSurprise = lagTmp;
    end

    fprintf('\n%s lag counts (all effort):\n', subName);
    fprintf('  surprise events (hazard==1): %d\n', sum(Psub.isSurprise));
    for L = lags
        fprintf('  lag %d: %d trials\n', L, sum(Psub.lagAfterSurprise == L));
    end

    condNames = {"LOW_EFFORT", "HIGH_EFFORT", "ALL"};
    condColors = {color_low, color_high, color_avg};
    xJitter = [-0.08, 0.00, 0.08];

    slopes = nan(numel(condNames), numel(lags));
    lo = nan(numel(condNames), numel(lags));
    hi = nan(numel(condNames), numel(lags));
    ns = zeros(numel(condNames), numel(lags));

    for c = 1:numel(condNames)
        for k = 1:numel(lags)
            L = lags(k);

            if condNames{c} == "ALL"
                m = Psub.lagAfterSurprise == L;
            else
                m = (upper(string(Psub.effortType)) == condNames{c}) & (Psub.lagAfterSurprise == L);
            end

            X = double(Psub.predictionError(m));
            Y = double(Psub.perceptualError(m));
            ns(c,k) = numel(X);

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
                slopes(c,k) = b(2);
                lo(c,k) = bint(2,1);
                hi(c,k) = bint(2,2);
            else
                fprintf('%s %s lag %d: too few trials for regress (n=%d)\n', subName, condNames{c}, L, numel(X));
            end
        end
    end

    figure('Position', [120 120 1200 700]);
    hold on;

    % Create invisible proxy handles for legend
    hLeg = gobjects(1, numel(condNames));
    legLabels = {'LOW EFFORT','HIGH EFFORT','AVERAGE'};
    for c = 1:numel(condNames)
        hLeg(c) = plot(NaN, NaN, 'o-', 'Color', condColors{c}, ...
            'MarkerFaceColor', condColors{c}, 'MarkerSize', 9, 'LineWidth', 2);
    end

    for c = 1:numel(condNames)
        for k = 1:numel(lags)
            if ~isfinite(slopes(c,k))
                continue;
            end
            x = lags(k) + xJitter(c);
            errorbar(x, slopes(c,k), slopes(c,k)-lo(c,k), hi(c,k)-slopes(c,k), 'o', ...
                'Color', condColors{c}, 'MarkerFaceColor', condColors{c}, ...
                'MarkerSize', 9, 'LineWidth', 2, 'CapSize', 8, 'HandleVisibility', 'off');
        end

        ok = isfinite(slopes(c,:));
        if any(ok)
            plot(lags(ok) + xJitter(c), slopes(c,ok), '-', 'Color', condColors{c}, 'LineWidth', 2, 'HandleVisibility', 'off');
        end
    end

    yline(0, '--k', 'LineWidth', 1.5, 'HandleVisibility', 'off');
    xlim([min(lags)-0.4, max(lags)+0.4]);
    xticks(lags);
    xlabel('Trials After Surprise (0 = surprise trial)', 'FontSize', 22);
    ylabel('Perceptual Bias Slope', 'FontSize', 22);
    title(sprintf('%s: Perceptual Bias After Surprise', strrep(char(subName), '_', ' ')), 'FontSize', 28);
    set(gca, 'FontSize', 20, 'LineWidth', 1.5);
    grid on;
    legend(hLeg, legLabels, 'Location', 'best', 'FontSize', 16);
    hold off;

    saveas(gcf, outFile);

    fprintf('\n%s slope summary by lag:\n', subName);
    for c = 1:numel(condNames)
        fprintf('  %s\n', condNames{c});
        for k = 1:numel(lags)
            if isfinite(slopes(c,k))
                fprintf('    lag %d: slope=%.4f CI=[%.4f %.4f] n=%d\n', lags(k), slopes(c,k), lo(c,k), hi(c,k), ns(c,k));
            else
                fprintf('    lag %d: slope=NaN n=%d\n', lags(k), ns(c,k));
            end
        end
    end
end

%% ODDBALL figure
subName = "ODDBALL";
outFile = fullfile(outDir, 'perceptual_bias_after_surprise_oddball.png');
Psub = P(P.subblockType == subName, :);
if isempty(Psub)
    fprintf('No paired rows for %s. Skipping.\n', subName);
else
    Psub.lagAfterSurprise = nan(height(Psub),1);
    blocks = unique(double(Psub.globalSubblockIndex));
    for b = 1:numel(blocks)
        m = double(Psub.globalSubblockIndex) == blocks(b);
        idx = find(m);
        [~, ord] = sort(double(Psub.soundTrialIndex(m)));
        idx = idx(ord);

        surprise = logical(Psub.isSurprise(idx));
        lagVec = nan(numel(idx),1);

        surIdx = find(surprise);
        for s = 1:numel(surIdx)
            i0 = surIdx(s);
            lagVec(i0) = 0;

            if s < numel(surIdx)
                nextSur = surIdx(s+1);
            else
                nextSur = inf;
            end

            lastUsable = min([i0 + max(lags), nextSur - 1, numel(idx)]);
            if lastUsable >= i0 + 1
                jj = (i0 + 1):lastUsable;
                lagVec(jj) = jj - i0;
            end
        end

        idx = idx(:);
        lagVec = lagVec(:);
        if numel(idx) ~= numel(lagVec)
            error('Lag assignment mismatch: idx=%d, lagVec=%d', numel(idx), numel(lagVec));
        end
        lagTmp = Psub.lagAfterSurprise;
        lagTmp(idx) = lagVec;
        Psub.lagAfterSurprise = lagTmp;
    end

    fprintf('\n%s lag counts (all effort):\n', subName);
    fprintf('  surprise events (hazard==1): %d\n', sum(Psub.isSurprise));
    for L = lags
        fprintf('  lag %d: %d trials\n', L, sum(Psub.lagAfterSurprise == L));
    end

    condNames = {"LOW_EFFORT", "HIGH_EFFORT", "ALL"};
    condColors = {color_low, color_high, color_avg};
    xJitter = [-0.08, 0.00, 0.08];

    slopes = nan(numel(condNames), numel(lags));
    lo = nan(numel(condNames), numel(lags));
    hi = nan(numel(condNames), numel(lags));
    ns = zeros(numel(condNames), numel(lags));

    for c = 1:numel(condNames)
        for k = 1:numel(lags)
            L = lags(k);

            if condNames{c} == "ALL"
                m = Psub.lagAfterSurprise == L;
            else
                m = (upper(string(Psub.effortType)) == condNames{c}) & (Psub.lagAfterSurprise == L);
            end

            X = double(Psub.predictionError(m));
            Y = double(Psub.perceptualError(m));
            ns(c,k) = numel(X);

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
                slopes(c,k) = b(2);
                lo(c,k) = bint(2,1);
                hi(c,k) = bint(2,2);
            else
                fprintf('%s %s lag %d: too few trials for regress (n=%d)\n', subName, condNames{c}, L, numel(X));
            end
        end
    end

    figure('Position', [120 120 1200 700]);
    hold on;

    % Create invisible proxy handles for legend
    hLeg = gobjects(1, numel(condNames));
    legLabels = {'LOW EFFORT','HIGH EFFORT','AVERAGE'};
    for c = 1:numel(condNames)
        hLeg(c) = plot(NaN, NaN, 'o-', 'Color', condColors{c}, ...
            'MarkerFaceColor', condColors{c}, 'MarkerSize', 9, 'LineWidth', 2);
    end

    for c = 1:numel(condNames)
        for k = 1:numel(lags)
            if ~isfinite(slopes(c,k))
                continue;
            end
            x = lags(k) + xJitter(c);
            errorbar(x, slopes(c,k), slopes(c,k)-lo(c,k), hi(c,k)-slopes(c,k), 'o', ...
                'Color', condColors{c}, 'MarkerFaceColor', condColors{c}, ...
                'MarkerSize', 9, 'LineWidth', 2, 'CapSize', 8, 'HandleVisibility', 'off');
        end

        ok = isfinite(slopes(c,:));
        if any(ok)
            plot(lags(ok) + xJitter(c), slopes(c,ok), '-', 'Color', condColors{c}, 'LineWidth', 2, 'HandleVisibility', 'off');
        end
    end

    yline(0, '--k', 'LineWidth', 1.5, 'HandleVisibility', 'off');
    xlim([min(lags)-0.4, max(lags)+0.4]);
    xticks(lags);
    xlabel('Trials After Surprise (0 = surprise trial)', 'FontSize', 22);
    ylabel('Perceptual Bias Slope', 'FontSize', 22);
    title(sprintf('%s: Perceptual Bias After Surprise', strrep(char(subName), '_', ' ')), 'FontSize', 28);
    set(gca, 'FontSize', 20, 'LineWidth', 1.5);
    grid on;
    legend(hLeg, legLabels, 'Location', 'best', 'FontSize', 16);
    hold off;

    saveas(gcf, outFile);

    fprintf('\n%s slope summary by lag:\n', subName);
    for c = 1:numel(condNames)
        fprintf('  %s\n', condNames{c});
        for k = 1:numel(lags)
            if isfinite(slopes(c,k))
                fprintf('    lag %d: slope=%.4f CI=[%.4f %.4f] n=%d\n', lags(k), slopes(c,k), lo(c,k), hi(c,k), ns(c,k));
            else
                fprintf('    lag %d: slope=NaN n=%d\n', lags(k), ns(c,k));
            end
        end
    end
end

fprintf('Saved figures to: %s\n', outDir);
end