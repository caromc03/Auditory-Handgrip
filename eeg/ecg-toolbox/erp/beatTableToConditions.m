function conditions = beatTableToConditions(beatTimes, condLabels, blockNums, opts)
% beatTableToConditions  Convert a beat-level condition table into the
%   conditions struct array expected by runErpAnalysis.
%
%   conditions = beatTableToConditions(beatTimes, condLabels, blockNums)
%   conditions = beatTableToConditions(beatTimes, condLabels, blockNums, opts)
%
%   Your beat table has one row per detected heartbeat with columns:
%     col 1 — beat index        (ignored here)
%     col 2 — beat time (s)     → beatTimes
%     col 3 — condition label   → condLabels  (cell array of strings)
%     col 4 — condition code    (ignored here — label is used)
%     col 5 — block number      → blockNums   (consecutive integer per block)
%
%   Each unique block (identified by blockNums) defines a contiguous time
%   window from the first to the last beat in that block.  Blocks that
%   share the same condition label are pooled together into one condition
%   entry with multiple onset/offset pairs.
%
%   Conditions labelled 'NoCond' (case-insensitive) are excluded by default.
%
%   Inputs
%   ------
%   beatTimes   N x 1 numeric vector — beat times in seconds
%   condLabels  N x 1 cell array of strings — condition label per beat
%   blockNums   N x 1 numeric vector — block index per beat
%   opts        optional struct:
%                 .excludeLabels  cell array of label strings to ignore
%                                 (default {'NoCond'})
%                 .padOnset_s     seconds to subtract from each block onset
%                                 (default 0 — use first beat time)
%                 .padOffset_s    seconds to add to each block offset
%                                 (default 0 — use last beat time)
%                 .verbose        print summary (default true)
%
%   Output
%   ------
%   conditions  struct array — one element per unique (included) condition label:
%                 .label    string
%                 .onsets   vector of block start times (s)
%                 .offsets  vector of block end times   (s)
%
%   This output can be passed directly to runErpAnalysis.
%
%   Example
%   -------
%   % If your data is a numeric matrix T with a cell column for labels:
%   %   T = [beatIdx, beatTime, condCode, blockNum]
%   %   labels = {'NoCond'; 'Lock'; 'Dec'; ...}
%   conditions = beatTableToConditions(T(:,2), labels, T(:,4));
%   erpResults = runErpAnalysis(ecgResults, conditions);

% -------------------------------------------------------------------------
if nargin < 4, opts = struct(); end
if ~isfield(opts, 'excludeLabels'), opts.excludeLabels = {'NoCond'}; end
if ~isfield(opts, 'padOnset_s'),    opts.padOnset_s    = 0;          end
if ~isfield(opts, 'padOffset_s'),   opts.padOffset_s   = 0;          end
if ~isfield(opts, 'verbose'),       opts.verbose       = true;        end

% ---- Validate inputs ----------------------------------------------------
beatTimes  = beatTimes(:);
condLabels = condLabels(:);
blockNums  = blockNums(:);
N = numel(beatTimes);

if numel(condLabels) ~= N || numel(blockNums) ~= N
    error('beatTableToConditions:sizeMismatch', ...
        'beatTimes, condLabels and blockNums must all have the same length.');
end

% Normalise labels to plain char (strip surrounding quotes if present)
condLabels = cellfun(@(s) strtrim(strrep(strrep(char(s), '''', ''), '"', '')), ...
    condLabels, 'UniformOutput', false);

excludeSet = cellfun(@(s) lower(strtrim(s)), opts.excludeLabels, 'UniformOutput', false);

% ---- Find unique blocks in order of appearance --------------------------
[~, firstIdx]  = unique(blockNums, 'stable');   % first row of each block
blockOrder     = blockNums(firstIdx);            % block numbers in order

% ---- Build a map: blockNum → {label, onset, offset} --------------------
blockLabel  = cell(numel(blockOrder), 1);
blockOnset  = nan(numel(blockOrder), 1);
blockOffset = nan(numel(blockOrder), 1);

for b = 1:numel(blockOrder)
    mask           = (blockNums == blockOrder(b));
    times          = beatTimes(mask);
    blockLabel{b}  = condLabels{find(mask, 1)};
    blockOnset(b)  = min(times) - opts.padOnset_s;
    blockOffset(b) = max(times) + opts.padOffset_s;
end

% ---- Group blocks by label, excluding unwanted labels -------------------
uniqueLabels = unique(blockLabel, 'stable');
keepLabel    = ~ismember(lower(uniqueLabels), excludeSet);
uniqueLabels = uniqueLabels(keepLabel);

if isempty(uniqueLabels)
    warning('beatTableToConditions:noConditions', ...
        'All labels were excluded — conditions struct is empty.');
    conditions = struct('label', {}, 'onsets', {}, 'offsets', {});
    return;
end

conditions = struct('label', cell(1, numel(uniqueLabels)), ...
                    'onsets', cell(1, numel(uniqueLabels)), ...
                    'offsets', cell(1, numel(uniqueLabels)));

for c = 1:numel(uniqueLabels)
    lbl = uniqueLabels{c};
    match = strcmpi(blockLabel, lbl);
    conditions(c).label   = lbl;
    conditions(c).onsets  = blockOnset(match)';
    conditions(c).offsets = blockOffset(match)';
end

% ---- Print summary ------------------------------------------------------
if opts.verbose
    fprintf('\nbeatTableToConditions: %d condition(s) built from %d block(s)\n', ...
        numel(conditions), numel(blockOrder));
    fprintf('  %-14s  %6s  %10s  %10s\n', 'Label', 'Blocks', 'First on (s)', 'Last off (s)');
    fprintf('  %s\n', repmat('-', 1, 46));
    for c = 1:numel(conditions)
        fprintf('  %-14s  %6d  %10.2f  %10.2f\n', ...
            conditions(c).label, numel(conditions(c).onsets), ...
            conditions(c).onsets(1), conditions(c).offsets(end));
    end
    fprintf('\n');
end

end
