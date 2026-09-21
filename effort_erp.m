function ERP = effort_erp(paths, id, doPlot)
%EFFORT_ERP  Sound-onset ERPs for HIGH vs LOW effort, with a HIGH-LOW contrast.
%   IN:   paths   - paths struct (needs paths.finalpreproc; uses paths.figureDir
%                   if present, else saves figures next to the data file)
%         id      - subject identifier, e.g. 'sub001'
%         doPlot  - 1 to plot & save figures (default), 0 to compute only
%   OUT:  ERP     - struct with per-condition ERPs, SEMs, and the difference wave
%
%   Loads the final preprocessed, sound-onset-epoched EEG, labels each epoch
%   LOW or HIGH effort from its sound-onset trigger (71/72/73 = LOW,
%   74/75/76 = HIGH), averages to ERPs, and saves a LOW-vs-HIGH effort contrast
%   (difference wave, weights [1 -1] on [HIGH LOW]) in the subject folder.
%   Styling (colors, shaded SEM, fonts) matches analyze_pupil_handgrip.

if nargin < 3, doPlot = 1; end

%% ----------------------- options -----------------------
plotChannels = {'Cz','CPz','Pz'};   % channels to plot (auditory ERP: central/midline)
baselineMs   = [-100 0];            % pre-sound baseline window (ms)
lowCodes     = [71 72 73];          % SOUND_ONSET, LOW effort  , includes training for now (71 and 74)
highCodes    = [74 75 76];          % SOUND_ONSET, HIGH effort (combos 4-6)
if isfield(paths,'erpPlotChannels'), plotChannels = paths.erpPlotChannels; end

% colors + style matched to the pupil figures
color_high = [0.3, 0.5, 0.3];
color_low  = [0.2, 0.3, 0.5];
color_diff = [0.15 0.15 0.15];

%% ----------------------- load -----------------------
S = load(paths.finalpreproc);
EEG = S.EEG;
[outDir,~] = fileparts(paths.finalpreproc);
if isfield(paths,'figures.erp') && ~isempty(paths.figureDir), figDir = paths.figures.erp; else, figDir = outDir; end
if ~exist(figDir,'dir'), mkdir(figDir); end

times = EEG.times;                              % ms, sound onset = 0
eegCh = find(strcmpi({EEG.chanlocs.type},'EEG'));   % scalp + Cz, excludes ECG (eye already removed)

%% ----------------------- per-epoch effort label -----------------------
effort = strings(EEG.trials,1);
for k = 1:EEG.trials
    types = EEG.epoch(k).eventtype;    if ~iscell(types), types = {types}; end
    lats  = EEG.epoch(k).eventlatency; if iscell(lats),  lats  = cell2mat(lats); end
    c = cellfun(@(t) str2double(string(t)), types);
    isSnd = ismember(c, [lowCodes highCodes]);
    if any(isSnd)
        idx = find(isSnd); [~,j] = min(abs(lats(idx)));   % sound event nearest t=0
        code = c(idx(j));
        if ismember(code, lowCodes),  effort(k) = "LOW";  end
        if ismember(code, highCodes), effort(k) = "HIGH"; end
    end
end
isLow  = effort=="LOW";
isHigh = effort=="HIGH";
fprintf('%s: %d HIGH, %d LOW, %d unlabeled epochs\n', id, sum(isHigh), sum(isLow), sum(effort==""));

%% ----------------------- baseline-correct then average -----------------------
D  = double(EEG.data(eegCh,:,:));
if ~isempty(baselineMs)
    bl = times>=baselineMs(1) & times<=baselineMs(2);
    D  = D - mean(D(:,bl,:),2);
end

highERP = mean(D(:,:,isHigh),3);                % chan x time
lowERP  = mean(D(:,:,isLow), 3);
highSEM = std(D(:,:,isHigh),0,3) / sqrt(max(1,sum(isHigh)));
lowSEM  = std(D(:,:,isLow), 0,3) / sqrt(max(1,sum(isLow)));

% difference wave: weights [1 -1] on [HIGH LOW]  ->  HIGH - LOW (effort effect)
diffWave = highERP - lowERP;
diffSEM  = sqrt(highSEM.^2 + lowSEM.^2);        % SEM of difference (independent groups)

%% ----------------------- save ERPs + contrast (subject folder) -----------------------
ERP = struct('id', id, 'times', times, 'chanlocs', {EEG.chanlocs(eegCh)}, ...
    'highERP', highERP, 'lowERP', lowERP, 'highSEM', highSEM, 'lowSEM', lowSEM, ...
    'diffWave', diffWave, 'diffSEM', diffSEM, ...
    'nHigh', sum(isHigh), 'nLow', sum(isLow), ...
    'baselineMs', baselineMs, 'contrastLabel', 'HIGH - LOW (effort)');
erpFile  = fullfile(outDir, [id '_effortERP.mat']);
save(erpFile, 'ERP', '-v7.3');
fprintf('Saved ERPs + HIGH-LOW contrast: %s\n', erpFile);

if ~doPlot, return; end

%% ----------------------- plots (styled like pupil figures) -----------------------
for iCh = 1:numel(plotChannels)
    ch = plotChannels{iCh};
    ci = find(strcmpi({EEG.chanlocs(eegCh).labels}, ch), 1);
    if isempty(ci)
        warning('Channel %s not found - skipping.', ch); continue;
    end

    % --- HIGH vs LOW ERP ---
    figure('Position', [100 100 1200 500]); hold on;
    H_high = shadedErrorBar(times, highERP(ci,:), highSEM(ci,:), ...
        {'-', 'Color', color_high, 'LineWidth', 2}, 0);
    H_low  = shadedErrorBar(times, lowERP(ci,:),  lowSEM(ci,:),  ...
        {'-', 'Color', color_low,  'LineWidth', 2}, 0);
    xl = xline(0, '--k', 'Sound', 'LineWidth', 1.5, ...
        'LabelVerticalAlignment','bottom', 'FontSize', 14); xl.HandleVisibility = 'off';
    xlabel('Time from Sound Onset (ms)', 'FontSize', 22);
    ylabel('Amplitude (\muV)', 'FontSize', 22);
    title(sprintf('%s: Sound-Onset ERP (%s)', id, ch), 'FontSize', 26);
    legend([H_high.mainLine, H_low.mainLine], ...
        {sprintf('HIGH (n=%d)',sum(isHigh)), sprintf('LOW (n=%d)',sum(isLow))}, ...
        'Location','best', 'FontSize', 18);
    xlim([min(times) max(times)]);
    set(gca, 'FontSize', 20, 'LineWidth', 1.5); grid on; hold off;
    saveas(gcf, fullfile(figDir, sprintf('%s_effortERP_%s.png', id, ch)));

    % --- HIGH - LOW difference wave ---
    figure('Position', [100 100 1200 500]); hold on;
    Hd = shadedErrorBar(times, diffWave(ci,:), diffSEM(ci,:), ...
        {'-', 'Color', color_diff, 'LineWidth', 2}, 0);
    xl = xline(0, '--k', 'Sound', 'LineWidth', 1.5, ...
        'LabelVerticalAlignment','bottom', 'FontSize', 14); xl.HandleVisibility = 'off';
    yline(0, '-', 'Color', [0.6 0.6 0.6], 'LineWidth', 1, 'HandleVisibility','off');
    xlabel('Time from Sound Onset (ms)', 'FontSize', 22);
    ylabel('HIGH - LOW (\muV)', 'FontSize', 22);
    title(sprintf('%s: Effort Contrast (%s)', id, ch), 'FontSize', 26);
    legend(Hd.mainLine, {'HIGH - LOW'}, 'Location','best', 'FontSize', 18);
    xlim([min(times) max(times)]);
    set(gca, 'FontSize', 20, 'LineWidth', 1.5); grid on; hold off;
    saveas(gcf, fullfile(figDir, sprintf('%s_effortERP_diff_%s.png', id, ch)));
end
fprintf('Saved ERP + contrast figures to %s\n', figDir);

end
