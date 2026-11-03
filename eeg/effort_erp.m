function ERP = effort_erp(paths, id, doPlot, includeTraining, baselineMs)
%EFFORT_ERP  Sound-onset ERPs for one subject: effort, surprise, and surprise by environment.
%   ERP = effort_erp(paths, id, doPlot, includeTraining, baselineMs)
%
%   paths            the subject's paths struct. Loads every per-run preprocessed file that exists among
%                      paths.finalpreprocSession{1,2}   (<id>_EEG_finalpreproc_session1 / _session2)
%                      paths.training.finalpreproc      (only if includeTraining = 1)
%                    written by effort_eeg_splitruns, plus the matching task files
%                    (effort_run_files(paths, run).gripMat) for the trial labels. Figures go to
%                    paths.results.erp if present, else next to the data.
%   id               subject identifier, e.g. 'sub003'
%   doPlot           1 = plot and save figures (default), 0 = compute only
%   includeTraining  0 (default) = main sessions only (codes 72/73 LOW, 75/76 HIGH); 1 = also the training
%                    run's RANDOM sounds (71 LOW, 74 HIGH), which carry no surprise label
%   baselineMs       pre-sound baseline window (ms). Omitted = the default in the options block; [] = none.
%                    The subject is squeezing during the pre-sound window and the motor activity there
%                    differs between LOW and HIGH by design, so a pre-sound baseline removes any effort
%                    difference that already existed before the sound. Run both: the baselined version for
%                    the auditory components (N1, P2, P3), the un-baselined one for sustained effects.
%                    Output files carry a tag (bl-100to0 / nobl) so both versions coexist.
%
% Every epoch gets three labels:
%   effort    HIGH / LOW, from its sound-onset code (SOUND_ONSET = 70 + combo)
%   env       CP (changepoint, codes 72/75), OB (oddball, 73/76) or RANDOM (71/74, training)
%   surprise  SURPRISE = the sound at a changepoint or oddball (hazardTrue in the task's trial table);
%             STANDARD = at least standardFrom sounds after the last event; "" = the sounds in between while
%             the belief settles, repeats in double-squeeze trials, training sounds, unmatched epochs
% The epoch-to-trial mapping uses epochNumbers (the k-th kept epoch is the n-th sound onset of its run)
% and the trial table's nSoundsPlayed (sounds per trial, in order); the effort label read from the table
% must agree with the one from the code, which is checked.
%
% ERP holds the per-epoch labels, the ERP of every effort x env x surprise cell with its trial count
% (what mean_effort_erp pools across subjects), and the contrasts listed in `contrasts`: A, B and A-B
% with trial SEMs. Figures per contrast: the two conditions at plotChannels, their difference, and
% topographies (three rows A, B, A-B).

if nargin < 3 || isempty(doPlot), doPlot = 1; end
if nargin < 4 || isempty(includeTraining), includeTraining = 0; end

%% ----------------------- options (edit here) -----------------------
baselineDefault = [-100 0];       % pre-sound baseline (ms); [] = none. Overridden by the 5th input when given.
plotWindowMs = [-200 1000];       % x-axis of the ERP figures (ms); the epoch is -2000..2000, this is what is shown
if isempty(baselineMs), plotWindowMs = [-1500 1500]; end % for effort do no baseline and longer window

plotChannels = {'FCz','Cz','CPz','Pz','C3','C4'};   % FCz/Cz: N1-P2; CPz/Pz: P3; C4: motor cortex of the (left) squeezing hand
topoMs   = [-500 -200 100 200 400 700 1000 1400];   % topography latencies (ms)
topoHalf = 25;                                      % each map averages +/- topoHalf ms around its latency
contrasts = {'surprise', 'surprise_by_env'}; %,'effort', 'surprise', 'surprise_by_env'};   % plotted per subject; 'effort_x_surprise_by_env' only in mean_effort_erp
standardFrom = 3;    % a sound is STANDARD when at least this many sounds have passed since the last event (the event is 0)
minTrials    = 10;   % a condition with fewer trials is computed and saved but not plotted
lowCodes  = [72 73]; highCodes = [75 76];           % SOUND_ONSET: LOW (CP, OB), HIGH (CP, OB)
cpCodes = [72 75]; obCodes = [73 76]; randomCodes = [71 74];
if includeTraining
    lowCodes = [71 lowCodes]; highCodes = [74 highCodes];
end
if nargin < 5, baselineMs = baselineDefault; end
if isfield(paths, 'erpPlotChannels'), plotChannels = paths.erpPlotChannels; end
if isempty(baselineMs), blTag = 'nobl'; else, blTag = sprintf('bl%dto%d', baselineMs(1), baselineMs(2)); end

%% ----------------------- load (one file per run of the recording) -----------------------
files = {};
if isfield(paths, 'finalpreprocSession'), files = [files, paths.finalpreprocSession(:)']; end
if includeTraining && isfield(paths, 'training') && isfield(paths.training, 'finalpreproc')
    files{end+1} = paths.training.finalpreproc;
end
[EEG, loaded, runTag, runNum, epochInRun, nSoundByRun] = local_load_epochs(files);
fprintf('%s: loaded %d epochs from %d file(s):\n', id, EEG.trials, numel(loaded)); fprintf('   %s\n', loaded{:});
if isempty(baselineMs), fprintf('%s: no baseline correction (%s)\n', id, blTag);
else,                   fprintf('%s: baseline %d to %d ms (%s)\n', id, baselineMs(1), baselineMs(2), blTag);
end
[outDir, ~] = fileparts(loaded{1});
if isfield(paths, 'results') && isfield(paths.results, 'erp') && ~isempty(paths.results.erp), figDir = paths.results.erp; else, figDir = outDir; end
if ~exist(figDir, 'dir'), mkdir(figDir); end

times = EEG.times;                                   % ms, sound onset = 0
eegCh = find(strcmpi({EEG.chanlocs.type}, 'EEG'));   % scalp + Cz, excludes ECG (eye channels already removed)
chanlocs = EEG.chanlocs(eegCh);
labels   = {chanlocs.labels};

%% ----------------------- per-epoch labels -----------------------
% effort and environment from the sound-onset code nearest t = 0
codeOf = nan(EEG.trials, 1);
for k = 1:EEG.trials
    types = EEG.epoch(k).eventtype;    if ~iscell(types), types = {types}; end
    lats  = EEG.epoch(k).eventlatency; if iscell(lats),  lats  = cell2mat(lats); end
    c = cellfun(@(t) str2double(char(string(t))), types);   % event types may be char or numeric
    isSnd = ismember(c, [lowCodes highCodes 71:76]);
    if any(isSnd)
        idx = find(isSnd); [~, j] = min(abs(lats(idx)));
        codeOf(k) = c(idx(j));
    end
end
effort = strings(EEG.trials, 1); env = strings(EEG.trials, 1);
effort(ismember(codeOf, lowCodes))  = "LOW";
effort(ismember(codeOf, highCodes)) = "HIGH";
env(ismember(codeOf, cpCodes))     = "CP";
env(ismember(codeOf, obCodes))     = "OB";
env(ismember(codeOf, randomCodes)) = "RANDOM";

% surprise from the task's trial table, through the epoch-to-trial mapping
[surprise, sinceEvent, trialRow] = local_surprise_labels(paths, id, runNum, epochInRun, nSoundByRun, effort, standardFrom);

isHigh = effort == "HIGH";  isLow = effort == "LOW";
isMain = env == "CP" | env == "OB";
isEvt  = surprise == "EVENT"    & isMain;
isStd  = surprise == "STANDARD" & isMain;
fprintf('%s: %d HIGH, %d LOW, %d unlabeled epochs | surprise: %d EVENT, %d STANDARD, %d other (transition, repeat, training, unmatched)\n', ...
    id, sum(isHigh), sum(isLow), sum(effort == ""), sum(isEvt), sum(isStd), sum(isMain & ~isEvt & ~isStd));

% trial counts per run and condition
[uRun, ~, ri] = unique(runTag);
nByRun = struct('run', {uRun}, 'nHigh', zeros(1, numel(uRun)), 'nLow', zeros(1, numel(uRun)), ...
                'nEvent', zeros(1, numel(uRun)), 'nStandard', zeros(1, numel(uRun)), 'nUnlabeled', zeros(1, numel(uRun)));
for u = 1:numel(uRun)
    m = ri(:) == u;
    nByRun.nHigh(u) = sum(isHigh & m); nByRun.nLow(u) = sum(isLow & m);
    nByRun.nEvent(u) = sum(isEvt & m); nByRun.nStandard(u) = sum(isStd & m); nByRun.nUnlabeled(u) = sum(effort == "" & m);
    fprintf('   %-9s HIGH %3d   LOW %3d   EVENT %3d (HIGH %2d / LOW %2d)   STANDARD %3d   unlabeled %3d\n', uRun{u}, ...
        nByRun.nHigh(u), nByRun.nLow(u), nByRun.nEvent(u), sum(isEvt & isHigh & m), sum(isEvt & isLow & m), nByRun.nStandard(u), nByRun.nUnlabeled(u));
end

%% ----------------------- baseline-correct -----------------------
D = double(EEG.data(eegCh, :, :));
if ~isempty(baselineMs)
    bl = times >= baselineMs(1) & times <= baselineMs(2);
    D  = D - mean(D(:, bl, :), 2);
end

%% ----------------------- cells: effort x env x surprise -----------------------
effLv = ["HIGH", "LOW"]; envLv = ["CP", "OB", "RANDOM"]; surLv = ["EVENT", "STANDARD", "OTHER"];
cells = struct('effort', {}, 'env', {}, 'surprise', {}, 'n', {}, 'erp', {}, 'sem', {});
for e = 1:2
    for v = 1:3
        for s = 1:3
            m = effort == effLv(e) & env == envLv(v);
            switch surLv(s)
                case "EVENT",    m = m & surprise == "EVENT";
                case "STANDARD", m = m & surprise == "STANDARD";
                otherwise,       m = m & surprise ~= "EVENT" & surprise ~= "STANDARD";
            end
            if ~any(m), continue; end
            [mu, se, n] = local_condition(D, m);
            cells(end + 1) = struct('effort', effLv(e), 'env', envLv(v), 'surprise', surLv(s), 'n', n, 'erp', mu, 'sem', se); %#ok<AGROW>
        end
    end
end

%% ----------------------- contrasts -----------------------
defs = local_contrast_defs(contrasts, isHigh, isLow, isEvt, isStd, env);
C = struct('name', {}, 'title', {}, 'labelA', {}, 'nA', {}, 'erpA', {}, 'semA', {}, 'labelB', {}, 'nB', {}, 'erpB', {}, 'semB', {}, 'diff', {}, 'diffSEM', {}, 'colors', {});
for i = 1:numel(defs)
    [muA, seA, nA] = local_condition(D, defs(i).maskA);
    [muB, seB, nB] = local_condition(D, defs(i).maskB);
    C(i) = struct('name', defs(i).name, 'title', defs(i).title, 'labelA', defs(i).labelA, 'nA', nA, 'erpA', muA, 'semA', seA, ...
                  'labelB', defs(i).labelB, 'nB', nB, 'erpB', muB, 'semB', seB, 'diff', muA - muB, 'diffSEM', sqrt(seA.^2 + seB.^2), ...
                  'colors', defs(i).colors);
    fprintf('   contrast %-14s %s n = %d, %s n = %d\n', defs(i).name, defs(i).labelA, nA, defs(i).labelB, nB);
end

%% ----------------------- save (subject folder) -----------------------
iEff = find(strcmp({C.name}, 'effort'), 1);
ERP = struct('id', id, 'times', times, 'chanlocs', chanlocs, 'labels', {labels}, ...
    'effort', effort, 'env', env, 'surprise', surprise, 'sinceEvent', sinceEvent, 'trialRow', trialRow, ...
    'runTag', {runTag}, 'files', {loaded}, 'cells', cells, 'contrasts', C, 'nByRun', nByRun, ...
    'standardFrom', standardFrom, 'baselineMs', baselineMs, 'baselineTag', blTag, 'nHigh', sum(isHigh), 'nLow', sum(isLow));
if ~isempty(iEff)      % kept for scripts that read the effort contrast directly
    ERP.highERP = C(iEff).erpA; ERP.lowERP = C(iEff).erpB; ERP.diffWave = C(iEff).diff; ERP.contrastLabel = 'HIGH - LOW (effort)';
end
erpFile = fullfile(outDir, sprintf('%s_effortERP_%s.mat', id, blTag));
save(erpFile, 'ERP', '-v7.3');
fprintf('Saved ERPs, cells and contrasts: %s\n', erpFile);

if ~doPlot, return; end

%% ----------------------- figures -----------------------
for i = 1:numel(C)
    if C(i).nA < minTrials || C(i).nB < minTrials
        fprintf('   %s: not plotted (%s n = %d, %s n = %d, under %d)\n', C(i).name, C(i).labelA, C(i).nA, C(i).labelB, C(i).nB, minTrials);
        continue;
    end
    nStr = sprintf('%s n=%d, %s n=%d', C(i).labelA, C(i).nA, C(i).labelB, C(i).nB);
    local_plot_overlay(times, C(i), labels, plotChannels, plotWindowMs, sprintf('%s: %s (%s)', id, C(i).title, blTag), nStr, ...
        fullfile(figDir, sprintf('%s_erp_%s_%s.png', id, C(i).name, blTag)));
    local_plot_diff(times, C(i), labels, plotChannels, plotWindowMs, sprintf('%s: %s, %s - %s (%s)', id, C(i).title, C(i).labelA, C(i).labelB, blTag), ...
        fullfile(figDir, sprintf('%s_erp_%s_diff_%s.png', id, C(i).name, blTag)));
    local_plot_topo(times, C(i), chanlocs, topoMs, topoHalf, sprintf('%s %s (%s)', id, C(i).name, blTag), ...
        fullfile(figDir, sprintf('%s_erp_%s_topo_%s.png', id, C(i).name, blTag)));
end
fprintf('Saved ERP figures to %s\n', figDir);
end


%% ========================================================================
function [mu, se, n] = local_condition(D, m)
n = sum(m);
if n == 0, mu = nan(size(D, 1), size(D, 2)); se = mu; return; end
mu = mean(D(:, :, m), 3);
se = std(D(:, :, m), 0, 3) / sqrt(n);
end

function defs = local_contrast_defs(names, isHigh, isLow, isEvt, isStd, env)
% A and B masks of every requested contrast. Colours: A, B rows.
cH = [0.3 0.5 0.3]; cL = [0.2 0.3 0.5]; cE = [0.75 0.25 0.2]; cS = [0.35 0.35 0.55];
defs = struct('name', {}, 'title', {}, 'labelA', {}, 'maskA', {}, 'labelB', {}, 'maskB', {}, 'colors', {});
for i = 1:numel(names)
    switch names{i}
        case 'effort'
            defs(end + 1) = struct('name', 'effort', 'title', 'Effort, all sounds', 'labelA', 'HIGH', 'maskA', isHigh, ...
                                   'labelB', 'LOW', 'maskB', isLow, 'colors', [cH; cL]); %#ok<AGROW>
        case 'surprise'
            defs(end + 1) = struct('name', 'surprise', 'title', 'Surprise, both environments', 'labelA', 'SURPRISE', 'maskA', isEvt, ...
                                   'labelB', 'STANDARD', 'maskB', isStd, 'colors', [cE; cS]); %#ok<AGROW>
        case 'surprise_by_env'
            for v = ["CP", "OB"]
                defs(end + 1) = struct('name', sprintf('surprise_%s', v), 'title', sprintf('Surprise, %s', local_envname(v)), ...
                                       'labelA', 'SURPRISE', 'maskA', isEvt & env == v, 'labelB', 'STANDARD', 'maskB', isStd & env == v, ...
                                       'colors', [cE; cS]); %#ok<AGROW>
            end
        case 'effort_x_surprise_by_env'
            error('effort_erp: ''effort_x_surprise_by_env'' is a group contrast (mean_effort_erp); too few trials per cell for one subject.');
        otherwise
            error('effort_erp: unknown contrast ''%s''.', names{i});
    end
end
end

function s = local_envname(v)
if v == "CP", s = 'changepoint'; elseif v == "OB", s = 'oddball'; else, s = char(v); end
end

function [surprise, sinceEvent, trialRow] = local_surprise_labels(paths, id, runNum, epochInRun, nSoundByRun, effort, standardFrom)
% Map every epoch to its trial row in the run's task file and read the event label (hazardTrue).
% The n-th sound onset of a run belongs to the trial row where the cumulative nSoundsPlayed reaches n.
nE = numel(runNum);
surprise = strings(nE, 1); sinceEvent = nan(nE, 1); trialRow = nan(nE, 1);
runs = unique(runNum(isfinite(runNum)));
if isempty(runs)
    warning('effort_erp:noRunInfo', '%s: the final files carry no run / epoch numbers (older pipeline); no surprise labels.', id);
    return;
end
for r = runs(:)'
    rf = effort_run_files(paths, r);
    if ~isfile(rf.gripMat)
        warning('effort_erp:noTaskFile', '%s run %d: task file not found (%s); no surprise labels for this run.', id, r, rf.gripMat);
        continue;
    end
    S = load(rf.gripMat, 'data');
    T = S.data.trials; vn = T.Properties.VariableNames;
    if ismember('nSoundsPlayed', vn)
        ns = double(T.nSoundsPlayed);
    elseif ismember('soundPlayed', vn)
        ns = double(double(T.soundPlayed) == 1);
    else
        warning('effort_erp:noSoundCount', '%s run %d: trial table has no nSoundsPlayed / soundPlayed; no surprise labels for this run.', id, r);
        continue;
    end
    ns(~isfinite(ns)) = 0;
    total = sum(ns);
    nEEG  = nSoundByRun(runs == r);
    if isfinite(nEEG) && nEEG ~= total
        warning('effort_erp:soundCount', '%s run %d: %d sound onsets in the EEG but %d sounds in the trial table; epoch-to-trial mapping skipped for this run.', id, r, nEEG, total);
        continue;
    end
    csum  = cumsum(ns);
    rowOf = arrayfun(@(n) find(csum >= n, 1, 'first'), 1:total);
    first = [true, diff(rowOf) ~= 0];                 % first sound of its trial (a second one is a repeat)
    ev = false(height(T), 1);
    if ismember('hazardTrue', vn), ev = double(T.hazardTrue) == 1; end
    isMainRow = true(height(T), 1);
    if ismember('phase', vn), isMainRow = strcmpi(cellstr(string(T.phase)), 'MAIN'); end
    since = nan(height(T), 1); k = 0;
    for row = find(ns > 0)'
        if ev(row), k = 0; else, k = k + 1; end
        since(row) = k;
    end
    effTab = strings(height(T), 1);
    if ismember('effortType', vn), effTab = upper(string(T.effortType)); end

    idx = find(runNum == r);
    nMismatch = 0;
    for k = idx(:)'
        n = epochInRun(k);
        if ~isfinite(n) || n < 1 || n > total, continue; end
        row = rowOf(n);
        trialRow(k)   = row;
        sinceEvent(k) = since(row);
        if ~isMainRow(row) || ~first(n), continue; end
        if ev(row),                         surprise(k) = "EVENT";
        elseif since(row) >= standardFrom,  surprise(k) = "STANDARD";
        end
        if effort(k) ~= "" && effTab(row) ~= "" && ~contains(effTab(row), effort(k)), nMismatch = nMismatch + 1; end
    end
    if nMismatch > 0
        warning('effort_erp:effortMismatch', '%s run %d: effort label from the code and from the trial table disagree on %d epochs; check the epoch-to-trial mapping.', id, r, nMismatch);
    end
    fprintf('%s run %d: %d sound onsets mapped to %d trial rows (%d events in the table)\n', id, r, total, numel(unique(rowOf)), sum(ev & ns > 0));
end
end

function [EEG, loaded, runTag, runNum, epochInRun, nSoundByRun] = local_load_epochs(files)
% Load every existing per-run preprocessed file (with or without the .mat extension) and concatenate
% epochs. Channel labels and the time axis must match across files. Per epoch: run tag, run number and
% the epoch's number within its run (runInfo / epochNumbers written by effort_eeg_splitruns; NaN for
% older files). nSoundByRun: sound onsets of each run (in the order of unique(runNum)).
loaded = {}; EEG = []; runTag = {}; runNum = []; epochInRun = []; nSound = containers.Map('KeyType', 'double', 'ValueType', 'double');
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
    if isfield(S, 'runInfo') && isfield(S.runInfo, 'tag'), tag = S.runInfo.tag; else, [~, tag] = fileparts(f); end
    r = NaN; nIn = nan(1, E.trials);
    if isfield(S, 'runInfo') && isfield(S.runInfo, 'run'), r = double(S.runInfo.run); end
    if isfield(S, 'epochNumbers') && numel(S.epochNumbers) == E.trials, nIn = double(S.epochNumbers(:)'); end
    if isfinite(r) && isfield(S, 'runInfo') && isfield(S.runInfo, 'nSoundOnsets'), nSound(r) = double(S.runInfo.nSoundOnsets); end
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
    runTag     = [runTag, repmat({tag}, 1, E.trials)]; %#ok<AGROW>
    runNum     = [runNum, r * ones(1, E.trials)];      %#ok<AGROW>
    epochInRun = [epochInRun, nIn];                    %#ok<AGROW>
    loaded{end+1} = f; %#ok<AGROW>
end
if isempty(EEG)
    error('effort_erp: no preprocessed EEG file found. Looked for:\n  %s', strjoin(files, sprintf('\n  ')));
end
runNum = runNum(:); epochInRun = epochInRun(:);
runs = unique(runNum(isfinite(runNum)));
nSoundByRun = nan(size(runs));
for i = 1:numel(runs)
    if isKey(nSound, runs(i)), nSoundByRun(i) = nSound(runs(i)); end
end
end

%% ----------------------- figures (shared layout with mean_effort_erp) -----------------------
function local_plot_overlay(times, C, labels, plotChannels, win, ttl, nStr, outFile)
nCh = numel(plotChannels); nCol = min(3, nCh); nRow = ceil(nCh / nCol);
figure('Position', [50 50 420 * nCol 320 * nRow + 60], 'Color', 'w');
for iCh = 1:nCh
    ci = find(strcmpi(labels, plotChannels{iCh}), 1);
    if isempty(ci), continue; end
    subplot(nRow, nCol, iCh); hold on;
    hA = shadedErrorBar(times, C.erpA(ci, :), C.semA(ci, :), {'-', 'Color', C.colors(1, :), 'LineWidth', 2}, 1);
    hB = shadedErrorBar(times, C.erpB(ci, :), C.semB(ci, :), {'-', 'Color', C.colors(2, :), 'LineWidth', 2}, 1);
    xl = xline(0, '--k', 'LineWidth', 1); xl.HandleVisibility = 'off';
    yline(0, '-', 'Color', [0.7 0.7 0.7], 'HandleVisibility', 'off');
    xlim(win); grid on;
    title(plotChannels{iCh}, 'FontSize', 14);
    if iCh > (nRow - 1) * nCol, xlabel('ms from sound', 'FontSize', 12); end
    if mod(iCh - 1, nCol) == 0, ylabel('\muV', 'FontSize', 12); end
    if iCh == 1, legend([hA.mainLine, hB.mainLine], {C.labelA, C.labelB}, 'Location', 'best', 'FontSize', 11); end
    set(gca, 'FontSize', 12, 'LineWidth', 1);
    hold off;
end
sgtitle(sprintf('%s   [%s]', ttl, nStr), 'FontSize', 15, 'Interpreter', 'none');
saveas(gcf, outFile);
end

function local_plot_diff(times, C, labels, plotChannels, win, ttl, outFile)
nCh = numel(plotChannels); nCol = min(3, nCh); nRow = ceil(nCh / nCol);
figure('Position', [50 50 420 * nCol 320 * nRow + 60], 'Color', 'w');
for iCh = 1:nCh
    ci = find(strcmpi(labels, plotChannels{iCh}), 1);
    if isempty(ci), continue; end
    subplot(nRow, nCol, iCh); hold on;
    shadedErrorBar(times, C.diff(ci, :), C.diffSEM(ci, :), {'-', 'Color', [0.15 0.15 0.15], 'LineWidth', 2}, 1);
    xl = xline(0, '--k', 'LineWidth', 1); xl.HandleVisibility = 'off';
    yline(0, '-', 'Color', [0.7 0.7 0.7], 'HandleVisibility', 'off');
    xlim(win); grid on;
    title(plotChannels{iCh}, 'FontSize', 14);
    if iCh > (nRow - 1) * nCol, xlabel('ms from sound', 'FontSize', 12); end
    if mod(iCh - 1, nCol) == 0, ylabel(sprintf('%s - %s (\\muV)', C.labelA, C.labelB), 'FontSize', 12); end
    set(gca, 'FontSize', 12, 'LineWidth', 1);
    hold off;
end
sgtitle(ttl, 'FontSize', 15, 'Interpreter', 'none');
saveas(gcf, outFile);
end

function local_plot_topo(times, C, chanlocs, topoMs, topoHalf, ttl, outFile)
% three rows (A, B, A-B), one map per latency (mean over +/- topoHalf ms), one symmetric scale per row
rows = {C.erpA, C.labelA; C.erpB, C.labelB; C.diff, sprintf('%s-%s', C.labelA, C.labelB)};
nTp  = numel(topoMs);
figure('Position', [50 50 200 * nTp 720], 'Name', ttl, 'Color', 'w');
for r = 1:3
    vals = zeros(size(C.erpA, 1), nTp);
    for t = 1:nTp
        w = times >= topoMs(t) - topoHalf & times <= topoMs(t) + topoHalf;
        vals(:, t) = mean(rows{r, 1}(:, w), 2);
    end
    lim = max(abs(vals(:))); if ~isfinite(lim) || lim == 0, lim = 1; end
    for t = 1:nTp
        ax = subplot(3, nTp, (r - 1) * nTp + t);
        topoplot(vals(:, t), chanlocs, 'maplimits', [-lim lim], 'electrodes', 'on', 'style', 'map');
        title(sprintf('%d ms', topoMs(t)), 'FontSize', 10);
        if t == 1
            yl = ylabel(rows{r, 2}, 'FontSize', 11, 'FontWeight', 'bold');
            yl.Visible = 'on';   % topoplot calls axis off, which hides ylabel (unlike title) by default
        end
    end
    pos = get(ax, 'Position');
    colorbar(ax);
    set(ax, 'Position', pos);                        % keep the last map the same size as the others
end
sgtitle(ttl, 'FontSize', 14, 'Interpreter', 'none');
saveas(gcf, outFile);
close all
end
