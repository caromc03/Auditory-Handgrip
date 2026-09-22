function ERP = effort_erp(paths, id, doPlot, includeTraining)
%EFFORT_ERP  Sound-onset ERPs for HIGH vs LOW effort, with a HIGH-LOW contrast.
%   IN:   paths   - paths struct. EEG is recorded per run, so this loads every preprocessed
%                   sound-onset-epoched file that exists among
%                     paths.finalpreprocSession{1,2}  (<id>_EEG_finalpreproc_session1/2, MAIN sessions)
%                     paths.finalpreproc              (legacy single file)
%                     paths.training.finalpreproc     (only if includeTraining = 1)
%                   and concatenates their epochs (same channels and time axis required).
%                   Figures go to paths.figures.erp if present, else next to the data file.
%         id      - subject identifier, e.g. 'sub001'
%         doPlot  - 1 to plot & save figures (default), 0 to compute only
%         includeTraining - 0 (default): main-session sound onsets only (codes 72/73 LOW, 75/76 HIGH);
%                   1: also the training run's RANDOM sounds (71 LOW, 74 HIGH) and its file.
%   OUT:  ERP     - struct with per-condition ERPs, SEMs, and the difference wave
%
%   Labels each epoch LOW or HIGH effort from its sound-onset trigger (SOUND_ONSET
%   base 70 + combo: LOW+CP 72, LOW+OB 73, HIGH+CP 75, HIGH+OB 76; training RANDOM
%   71 / 74), averages to ERPs, and saves a LOW-vs-HIGH effort contrast
%   (difference wave, weights [1 -1] on [HIGH LOW]) in the subject folder.
%   Styling (colors, shaded SEM, fonts) matches analyze_pupil_handgrip.

if nargin < 3 || isempty(doPlot), doPlot = 1; end
if nargin < 4 || isempty(includeTraining), includeTraining = 0; end

%% ----------------------- options -----------------------
plotChannels = {'Cz','CPz','Pz'};   % channels to plot (auditory ERP: central/midline)
baselineMs   = [-100 0];            % pre-sound baseline window (ms)
lowCodes     = [72 73];             % SOUND_ONSET, LOW effort : LOW+CHANGEPOINT, LOW+ODDBALL
highCodes    = [75 76];             % SOUND_ONSET, HIGH effort: HIGH+CHANGEPOINT, HIGH+ODDBALL
if includeTraining
    lowCodes  = [71 lowCodes];      % LOW+RANDOM (training run)
    highCodes = [74 highCodes];     % HIGH+RANDOM
end
if isfield(paths,'erpPlotChannels'), plotChannels = paths.erpPlotChannels; end

% colors + style matched to the pupil figures
color_high = [0.3, 0.5, 0.3];
color_low  = [0.2, 0.3, 0.5];
color_diff = [0.15 0.15 0.15];

%% ----------------------- load (one file per recorded run) -----------------------
files = {};
if isfield(paths, 'finalpreprocSession'), files = [files, paths.finalpreprocSession(:)']; end
if isfield(paths, 'finalpreproc'),        files{end+1} = paths.finalpreproc; end
if includeTraining && isfield(paths, 'training') && isfield(paths.training, 'finalpreproc')
    files{end+1} = paths.training.finalpreproc;
end
[EEG, loaded] = local_load_epochs(files);
fprintf('%s: loaded %d epochs from %d file(s):\n', id, EEG.trials, numel(loaded)); fprintf('   %s\n', loaded{:});
[outDir,~] = fileparts(loaded{1});
if isfield(paths, 'figures') && isfield(paths.figures, 'erp') && ~isempty(paths.figures.erp), figDir = paths.figures.erp; else, figDir = outDir; end
if ~exist(figDir,'dir'), mkdir(figDir); end

times = EEG.times;                              % ms, sound onset = 0
eegCh = find(strcmpi({EEG.chanlocs.type},'EEG'));   % scalp + Cz, excludes ECG (eye already removed)

%% ----------------------- per-epoch effort label -----------------------
effort = strings(EEG.trials,1);
for k = 1:EEG.trials
    types = EEG.epoch(k).eventtype;    if ~iscell(types), types = {types}; end
    lats  = EEG.epoch(k).eventlatency; if iscell(lats),  lats  = cell2mat(lats); end
    c = cellfun(@(t) str2double(char(string(t))), types);   % event types may be char or numeric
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


function [EEG, loaded] = local_load_epochs(files)
% Load every existing preprocessed file (with or without the .mat extension) and concatenate
% epochs. Channel labels and the time axis must match across files.
loaded = {}; EEG = [];
seen = {};
for i = 1:numel(files)
    f = files{i};
    if isempty(f), continue; end
    if exist(f, 'file') ~= 2 && exist([f '.mat'], 'file') == 2, f = [f '.mat']; end
    if exist(f, 'file') ~= 2 || any(strcmp(f, seen)), continue; end
    seen{end+1} = f; %#ok<AGROW>
    S = load(f);
    if ~isfield(S, 'EEG'), warning('effort_erp: %s has no EEG variable; skipped.', f); continue; end
    E = S.EEG;
    if isempty(EEG)
        EEG = E;
    else
        if numel(E.times) ~= numel(EEG.times) || max(abs(E.times - EEG.times)) > 1e-6
            error('effort_erp: time axis of %s differs from %s.', f, loaded{1});
        end
        if ~isequal({E.chanlocs.labels}, {EEG.chanlocs.labels})
            error('effort_erp: channel set of %s differs from %s.', f, loaded{1});
        end
        EEG.data   = cat(3, EEG.data, E.data);
        EEG.epoch  = [EEG.epoch(:)', E.epoch(:)'];
        EEG.trials = EEG.trials + E.trials;
    end
    loaded{end+1} = f; %#ok<AGROW>
end
if isempty(EEG)
    error('effort_erp: no preprocessed EEG file found. Looked for:\n  %s', strjoin(files, sprintf('\n  ')));
end
end
