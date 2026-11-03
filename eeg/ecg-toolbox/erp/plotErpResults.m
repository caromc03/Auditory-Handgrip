function plotErpResults(erpResults)
% plotErpResults  Visualise cardiac ERP and parameter distributions per condition.
%
%   plotErpResults(erpResults)
%
%   Generates two figures:
%
%   Figure 1 — Cardiac ERP waveforms
%     One panel showing the mean ECG epoch (baseline-corrected to the
%     pre-R-peak window) per condition, with ±1 SEM shading and a vertical
%     line at R-peak (t = 0).
%
%   Figure 2 — Cardiac parameter distributions
%     One panel per parameter (RR, RT, TT, HR, systole fraction) showing
%     violin + box plots per condition, with significance annotations.
%
%   Input
%   -----
%   erpResults   struct from runErpAnalysis

nCond  = erpResults.nCond;
erp    = erpResults.erp;
stats  = erpResults.stats;

% Colour palette: one colour per condition
cmap   = lines(max(nCond, 2));

% =========================================================================
% Figure 1: ERP waveforms
% =========================================================================
figure('Name', 'Cardiac ERP per condition', ...
       'Position', [100 100 900 420], 'Color', 'w');
ax = axes();
hold(ax, 'on'); grid(ax, 'on'); box(ax, 'on');

for c = 1:nCond
    t    = erp(c).timeAxis_s * 1000;   % → ms
    mu   = erp(c).meanWave;
    sem  = erp(c).semWave;
    col  = cmap(c,:);

    if isempty(mu) || all(isnan(mu)), continue; end

    % SEM shading
    fill(ax, [t, fliplr(t)], [mu+sem, fliplr(mu-sem)], col, ...
        'FaceAlpha', 0.15, 'EdgeColor', 'none', 'HandleVisibility', 'off');

    % Mean waveform
    plot(ax, t, mu, 'Color', col, 'LineWidth', 2, ...
        'DisplayName', sprintf('%s  (n=%d)', erp(c).label, erp(c).nBeats));
end

xline(ax, 0, 'k--', 'LineWidth', 1, 'Label', 'R-peak', ...
    'HandleVisibility', 'off');
xlabel(ax, 'Time relative to R-peak (ms)');
ylabel(ax, 'ECG amplitude (baseline corrected)');
title(ax, 'Mean cardiac waveform per condition  (±1 SEM)');
legend(ax, 'Location', 'best');
set(ax, 'FontSize', 11);

% =========================================================================
% Figure 2: Parameter distributions (boxplot per condition)
% =========================================================================
params   = {'rr_ms',  'rt_ms',  'tt_ms',  'hr_bpm',  'systoleFrac'};
pLabels  = {'RR (ms)', 'RT (ms)', 'TT (ms)', 'HR (bpm)', 'Systole frac.'};
nParams  = numel(params);

figure('Name', 'Cardiac parameters per condition', ...
       'Position', [120 120 1200 600], 'Color', 'w');

for p = 1:nParams
    ax = subplot(2, 3, p);
    hold(ax, 'on'); grid(ax, 'on'); box(ax, 'on');

    groupData  = cell(1, nCond);
    groupNames = cell(1, nCond);
    for c = 1:nCond
        d = erp(c).(params{p});
        groupData{c}  = d(isfinite(d));
        groupNames{c} = erp(c).label;
    end

    % Violin + box plot
    localViolinBox(ax, groupData, groupNames, cmap(1:nCond,:));

    ylabel(ax, pLabels{p});
    title(ax, pLabels{p});
    set(ax, 'XTickLabel', groupNames, 'FontSize', 10);

    % Significance annotation
    if p <= numel(stats) && stats(p).h
        pVal = stats(p).p;
        if pVal < 0.001,    sig = '***';
        elseif pVal < 0.01, sig = '**';
        else,               sig = '*';
        end
        yLim = ylim(ax);
        yTop = yLim(2) + 0.05 * diff(yLim);
        text(ax, (1 + nCond) / 2, yTop, sig, ...
            'HorizontalAlignment', 'center', 'FontSize', 14, ...
            'FontWeight', 'bold', 'Color', [0.7 0 0]);
        ylim(ax, [yLim(1), yTop + 0.05 * diff(yLim)]);
    end
end

% Summary text in last panel
ax = subplot(2, 3, nParams + 1);
axis(ax, 'off');
lines_ = {'Statistical tests:'};
for p = 1:numel(stats)
    sig = 'n.s.';
    if stats(p).h
        pv = stats(p).p;
        if pv < 0.001, sig = '***'; elseif pv < 0.01, sig = '**'; else, sig = '*'; end
    end
    lines_{end+1} = sprintf('%-16s p=%.4f  %s', stats(p).param, stats(p).p, sig); %#ok<AGROW>
end
text(ax, 0.05, 0.95, strjoin(lines_, '\n'), ...
    'Units', 'normalized', 'VerticalAlignment', 'top', ...
    'FontSize', 9, 'FontName', 'Courier');

sgtitle(sprintf('Cardiac parameters — %d conditions', nCond), 'FontWeight', 'bold');

end

% =========================================================================
% Local helpers
% =========================================================================

function localViolinBox(ax, groupData, groupNames, cmap)
% Draw a simple violin + box for each group.
    nG = numel(groupData);
    for g = 1:nG
        d = groupData{g};
        if numel(d) < 3
            % Not enough data — just plot a scatter
            scatter(ax, repmat(g, numel(d), 1), d, 20, cmap(g,:), 'filled');
            continue;
        end
        col = cmap(g,:);

        % Kernel density estimate for violin
        [f, xi] = ksdensity(d);
        f = f / max(f) * 0.35;   % normalise width to 0.35 data units

        % Fill violin
        fill(ax, [g - f, fliplr(g + f)], [xi, fliplr(xi)], col, ...
            'FaceAlpha', 0.25, 'EdgeColor', col * 0.7, 'LineWidth', 0.5);

        % Interquartile box
        q = quantile(d, [0.25 0.50 0.75]);
        iqr_h = q(3) - q(1);
        patch(ax, [g-0.15, g+0.15, g+0.15, g-0.15], ...
            [q(1), q(1), q(3), q(3)], col, ...
            'FaceAlpha', 0.6, 'EdgeColor', col * 0.6, 'LineWidth', 1.2);

        % Median line
        plot(ax, [g-0.15, g+0.15], [q(2), q(2)], '-', ...
            'Color', col * 0.5, 'LineWidth', 2);

        % Whiskers (1.5×IQR)
        lo = max(min(d), q(1) - 1.5 * iqr_h);
        hi = min(max(d), q(3) + 1.5 * iqr_h);
        plot(ax, [g g], [lo q(1)], '-', 'Color', col * 0.7, 'LineWidth', 1);
        plot(ax, [g g], [q(3) hi], '-', 'Color', col * 0.7, 'LineWidth', 1);

        % Outliers
        out = d(d < lo | d > hi);
        if ~isempty(out)
            scatter(ax, repmat(g, numel(out), 1), out, 12, col * 0.6, ...
                'filled', 'MarkerFaceAlpha', 0.5);
        end
    end
    xlim(ax, [0.4, nG + 0.6]);
    set(ax, 'XTick', 1:nG, 'XTickLabel', groupNames);
end
