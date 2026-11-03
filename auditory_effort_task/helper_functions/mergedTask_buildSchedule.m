function schedule = mergedTask_buildSchedule(prefs)
% mergedTask_buildSchedule
%
% Each subblock has a per-trial effortSequence (cell array of
% 'LOW_EFFORT' / 'HIGH_EFFORT') generated from effortMixPct with a
% max-consecutive constraint. NO_EFFORT is removed.
%
% Training: 2 subblocks (nSoundTrials each), one LOW-dominant and one
% HIGH-dominant. Order follows the SESSION-1 main effort order
% (prefs.main.effortSubblockOrder; for the training run, sessionNum = 0,
% auditory_paths sets it to the session-1 order). Banners say "Practice block 1/2".
% The training run (prefs.isTraining / sessionNum 0) has NO main block.
%
% Main (sessions 1 and 2): 2 subblocks per session block. Banners say "Subblock 1/2".

schedule = struct('phase', {}, 'effortType', {}, 'dominantEffortType', {}, ...
    'subblockType', {}, 'mainBlockType', {}, 'doFeedback', {}, ...
    'doPrediction', {}, 'nSoundTrials', {}, 'mainBlockIndex', {}, ...
    'effortSubblockIndex', {}, 'effortBlockIndex', {}, ...
    'subblockIndexInEffort', {}, 'label', {}, 'effortSequence', {});

idx = 0;
mixPct     = local_pref(prefs.main, 'effortMixPct', 0.70);
trnMixPct  = local_pref(prefs.training, 'effortMixPct', mixPct);  % training can differ from main
maxCons    = local_pref(prefs.main, 'maxConsecutiveSameEffort', 10);

%% Training: 2 subblocks (LOW-dominant and HIGH-dominant)
%  Order follows the session-1 main effort order (set per-session in auditory_paths).
if prefs.training.enable
    if isfield(prefs.main, 'effortSubblockOrder') && ~isempty(prefs.main.effortSubblockOrder)
        trainOrder = cellstr(upper(string(prefs.main.effortSubblockOrder)));
    else
        trainOrder = {'LOW_EFFORT', 'HIGH_EFFORT'};
    end
    if numel(trainOrder) < 2
        trainOrder = {'LOW_EFFORT', 'HIGH_EFFORT'};
    end

    nTrain = prefs.training.nSoundTrials;  % per subblock
    for ti = 1:2
        dominant = trainOrder{ti};
        minority = local_other_effort(dominant);
        effortSeq = local_make_effort_sequence(dominant, minority, nTrain, trnMixPct, maxCons);
        idx = idx + 1;
        schedule(idx).phase               = 'TRAINING';
        schedule(idx).effortType          = dominant;
        schedule(idx).dominantEffortType  = dominant;
        schedule(idx).subblockType        = upper(prefs.training.subblockType);
        schedule(idx).mainBlockType       = upper(prefs.training.subblockType);
        schedule(idx).doFeedback          = logical(prefs.training.doFeedback);
        schedule(idx).doPrediction        = logical(prefs.training.doPrediction);
        schedule(idx).nSoundTrials        = nTrain;
        schedule(idx).mainBlockIndex      = 0;
        schedule(idx).effortSubblockIndex = ti;
        schedule(idx).effortBlockIndex    = 0;
        schedule(idx).subblockIndexInEffort = ti;
        schedule(idx).effortSequence      = effortSeq;
        schedule(idx).label               = sprintf('Practice block %d | %s', ti, upper(prefs.training.subblockType));
    end
end

%% Main blocks (none in the training run)
sessionNum = 1;
if isfield(prefs, 'sessionNum') && ~isempty(prefs.sessionNum)
    sessionNum = prefs.sessionNum;
end
isTraining = (isfield(prefs, 'isTraining') && ~isempty(prefs.isTraining) && logical(prefs.isTraining)) || sessionNum == 0;
if isTraining
    return;   % practice blocks only
end

validMain = cellstr(upper(string(prefs.canonicalMainBlockTypes)));
if isfield(prefs.main, 'includedMainBlockTypes') && ~isempty(prefs.main.includedMainBlockTypes)
    includedMain = cellstr(upper(string(prefs.main.includedMainBlockTypes)));
else
    includedMain = {'CHANGEPOINT', 'ODDBALL'};
end
if ~all(ismember(includedMain, validMain))
    bad = includedMain(~ismember(includedMain, validMain));
    error('Unknown main block type(s): %s', strjoin(bad, ', '));
end

if isfield(prefs.main, 'mainBlockOrder') && ~isempty(prefs.main.mainBlockOrder)
    mainOrder = cellstr(upper(string(prefs.main.mainBlockOrder)));
else
    mainOrder = includedMain;
end
mainBlocks = {};
for i = 1:numel(mainOrder)
    if ismember(mainOrder{i}, includedMain)
        mainBlocks{end+1} = mainOrder{i}; %#ok<AGROW>
    end
end
missingMain = setdiff(includedMain, mainBlocks, 'stable');
mainBlocks = [mainBlocks, missingMain];
if isempty(mainBlocks)
    error('At least one main auditory block type must be included.');
end

validEfforts = cellstr(upper(string(prefs.canonicalEffortTypes)));
if isfield(prefs.main, 'includedEffortSubblockTypes') && ~isempty(prefs.main.includedEffortSubblockTypes)
    includedEfforts = cellstr(upper(string(prefs.main.includedEffortSubblockTypes)));
else
    includedEfforts = {'LOW_EFFORT', 'HIGH_EFFORT'};
end
if ~all(ismember(includedEfforts, validEfforts))
    bad = includedEfforts(~ismember(includedEfforts, validEfforts));
    error('Unknown effort subblock type(s): %s', strjoin(bad, ', '));
end

if isfield(prefs.main, 'effortSubblockOrder') && ~isempty(prefs.main.effortSubblockOrder)
    effortOrder = cellstr(upper(string(prefs.main.effortSubblockOrder)));
else
    effortOrder = includedEfforts;
end
effortSubblocks = {};
for i = 1:numel(effortOrder)
    if ismember(effortOrder{i}, includedEfforts)
        effortSubblocks{end+1} = effortOrder{i}; %#ok<AGROW>
    end
end
missingEff = setdiff(includedEfforts, effortSubblocks, 'stable');
effortSubblocks = [effortSubblocks, missingEff];
if isempty(effortSubblocks)
    error('At least one effort subblock type must be included.');
end

if sessionNum < 1 || sessionNum > numel(mainBlocks)
    error('mergedTask_buildSchedule: sessionNum %d is out of range (1..%d).', sessionNum, numel(mainBlocks));
end

nMain = prefs.main.nSoundTrialsPerSubblock;

for b = 1:numel(mainBlocks)
    if b ~= sessionNum
        continue;
    end
    mainType = upper(mainBlocks{b});
    for s = 1:numel(effortSubblocks)
        dominant = upper(effortSubblocks{s});
        minority = local_other_effort(dominant);
        effortSeq = local_make_effort_sequence(dominant, minority, nMain, mixPct, maxCons);
        idx = idx + 1;
        schedule(idx).phase               = 'MAIN';
        schedule(idx).effortType          = dominant;
        schedule(idx).dominantEffortType  = dominant;
        schedule(idx).subblockType        = mainType;
        schedule(idx).mainBlockType       = mainType;
        schedule(idx).doFeedback          = false;
        schedule(idx).doPrediction        = logical(prefs.task.doPredict);
        schedule(idx).nSoundTrials        = nMain;
        schedule(idx).mainBlockIndex      = b;
        schedule(idx).effortSubblockIndex = s;
        schedule(idx).effortBlockIndex    = b;
        schedule(idx).subblockIndexInEffort = s;
        schedule(idx).effortSequence      = effortSeq;
        schedule(idx).label               = sprintf('BLOCK %d | %s | Subblock %d', b, mainType, s);
    end
end
end

% -------------------------------------------------------------------------
function minority = local_other_effort(dominant)
if strcmpi(dominant, 'LOW_EFFORT')
    minority = 'HIGH_EFFORT';
else
    minority = 'LOW_EFFORT';
end
end

function effortSeq = local_make_effort_sequence(dominant, minority, nTrials, mixPct, maxConsecutive)
% Generate a per-trial effort sequence with:
%   - round(nTrials * mixPct) dominant trials
%   - remaining minority trials
%   - no more than maxConsecutive consecutive same-effort trials
nDominant = round(nTrials * mixPct);
nMinority  = nTrials - nDominant;

maxAttempts = 10000;
effortSeq = [];
for attempt = 1:maxAttempts
    seq = [repmat({dominant}, nDominant, 1); repmat({minority}, nMinority, 1)];
    seq = seq(randperm(nTrials));
    if local_check_consecutive(seq, maxConsecutive)
        effortSeq = seq;
        return;
    end
end
% Fallback: repair runs that are too long
warning('mergedTask_buildSchedule: max-consecutive constraint not met after %d attempts. Repairing.', maxAttempts);
effortSeq = local_repair_consecutive(seq, maxConsecutive);
end

function ok = local_check_consecutive(seq, maxConsecutive)
count = 1;
for i = 2:numel(seq)
    if strcmpi(seq{i}, seq{i-1})
        count = count + 1;
        if count > maxConsecutive
            ok = false;
            return;
        end
    else
        count = 1;
    end
end
ok = true;
end

function seq = local_repair_consecutive(seq, maxConsecutive)
% Swap elements to break runs exceeding maxConsecutive.
n = numel(seq);
for i = maxConsecutive + 1:n
    allSame = true;
    for j = i - maxConsecutive:i - 1
        if ~strcmpi(seq{j}, seq{i})
            allSame = false;
            break;
        end
    end
    if allSame && strcmpi(seq{i}, seq{i-1})
        swapWith = 0;
        for k = i + 1:n
            if ~strcmpi(seq{k}, seq{i})
                swapWith = k;
                break;
            end
        end
        if swapWith > 0
            tmp        = seq{i};
            seq{i}     = seq{swapWith};
            seq{swapWith} = tmp;
        end
    end
end
end

function v = local_pref(s, fieldName, defaultValue)
if isstruct(s) && isfield(s, fieldName) && ~isempty(s.(fieldName))
    v = s.(fieldName);
else
    v = defaultValue;
end
end
