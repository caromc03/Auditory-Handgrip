function erpResults = runErpAnalysis(results, conditions, opts)
% runErpAnalysis  Compare ECG cardiac parameters across experimental conditions.
%
%   erpResults = runErpAnalysis(results, conditions)
%   erpResults = runErpAnalysis(results, conditions, opts)
%
%   Takes the output of runEcgAnalysis and a condition timing structure,
%   then performs two analyses:
%
%     1. Cardiac ERP — epochs the raw ECG around every R-peak in each
%        condition and averages to produce a mean waveform ± SEM.  This
%        reveals whether the shape of the cardiac cycle differs across
%        conditions (analogous to an EEG ERP).
%
%     2. Beat-level statistics — collects RR interval, RT interval, TT
%        interval, instantaneous HR, and systole fraction for each valid
%        beat assigned to a condition, then tests whether these parameters
%        differ significantly across conditions using non-parametric tests
%        (Wilcoxon rank-sum for 2 conditions; Kruskal-Wallis for >2).
%
%   Inputs
%   ------
%   results      struct from runEcgAnalysis (must contain: ecg, myTime,
%                samplingrate, idxRPeak, isValidBeat, diffRR, diffRT,
%                diffTT, cycleSystole_s, cycleDiastole_s, cycleSystoleFrac)
%
%   conditions   struct array — one element per condition — with fields:
%                  .label    string name, e.g. 'Fear' or 'Safe'
%                  .onsets   vector of block start times in seconds
%                  .offsets  vector of block end times in seconds
%                            (onsets and offsets must have the same length)
%
%                Example:
%                  conditions(1).label   = 'Fear';
%                  conditions(1).onsets  = [10 120 230];
%                  conditions(1).offsets = [70 180 290];
%                  conditions(2).label   = 'Safe';
%                  conditions(2).onsets  = [75 185];
%                  conditions(2).offsets = [115 225];
%
%   opts         optional struct:
%                  .epochPre_s   seconds before R-peak for ERP window (default 0.2)
%                  .epochPost_s  seconds after  R-peak for ERP window (default 0.6)
%                  .showPlots    true/false (default true)
%                  .alpha        significance threshold (default 0.05)
%                  .saveResults  save erpResults to disk (default false)
%                  .saveDir      output folder (default: cfg.paths.results)
%                  .savePrefix   filename prefix, e.g. 'EF053' (default 'erp')
%
%   Output
%   ------
%   erpResults   struct with fields:
%     .conditions    copy of input conditions struct array
%     .nCond         number of conditions
%     .erp           struct array (one per condition):
%                      .label         condition name
%                      .nBeats        number of valid beats in condition
%                      .meanWave      1 x nSamples mean ERP waveform (µV or a.u.)
%                      .semWave       1 x nSamples standard error of mean
%                      .timeAxis_s    1 x nSamples time axis relative to R-peak (s)
%                      .rr_ms         per-beat RR intervals (ms)
%                      .rt_ms         per-beat RT intervals (ms)
%                      .tt_ms         per-beat TT intervals (ms)
%                      .hr_bpm        per-beat instantaneous HR (bpm)
%                      .systoleFrac   per-beat systole fraction (0–1)
%                      .beatIdx       indices into results.idxRPeak
%     .stats         struct array (one per cardiac parameter):
%                      .param         parameter name string
%                      .test          test name ('Wilcoxon' or 'Kruskal-Wallis')
%                      .p             p-value
%                      .h             reject null at alpha (logical)
%                      .groupMeans    1 x nCond vector of group means
%                      .groupSDs      1 x nCond vector of group SDs
%                      .groupNs       1 x nCond vector of group sample sizes
%     .opts          options used

% -------------------------------------------------------------------------
if nargin < 3, opts = struct(); end
opts = localDefaultOpts(opts);

localValidateConditions(conditions);

nCond = numel(conditions);
fprintf('\n=== ERP Analysis: %d condition(s) ===\n', nCond);

% =========================================================================
% 1. Assign each valid R-peak to a condition
% =========================================================================
rTimes  = results.myTime(results.idxRPeak);   % time of each R-peak (s)
nBeats  = numel(rTimes);
iv      = results.isValidBeat(:);             % nBeats x 1

% condAssign(i) = condition index (1..nCond) or 0 = unassigned
condAssign = zeros(nBeats, 1);
for c = 1:nCond
    on  = conditions(c).onsets(:);
    off = conditions(c).offsets(:);
    for b = 1:nBeats
        if ~iv(b), continue; end
        for k = 1:numel(on)
            if rTimes(b) >= on(k) && rTimes(b) <= off(k)
                if condAssign(b) ~= 0
                    warning('runErpAnalysis:overlapConditions', ...
                        'Beat at %.3f s falls in multiple conditions; keeping first assignment.', ...
                        rTimes(b));
                else
                    condAssign(b) = c;
                end
            end
        end
    end
end

nAssigned = sum(condAssign > 0);
fprintf('  %d / %d valid beats assigned to a condition.\n', nAssigned, sum(iv));

% =========================================================================
% 2. Build per-condition beat-level parameter tables
% =========================================================================
% Beat-level parameters — these are indexed by beat number (length M or M-1)
% diffRR(k)         spans beats k and k+1  (length M-1)
% diffRT(k)         belongs to beat k      (length M-1, aligned to beat k)
% diffTT(k)         spans beats k and k+1  (length M-1)
% cycleSystoleFrac  spans beats k and k+1  (length M-1)
%
% Convention: assign interval-based measures to the EARLIER beat (index k).

diffRR_ms = results.diffRR(:).'  * 1000;    % 1 x M-1
diffRT_ms = results.diffRT(:).'  * 1000;    % 1 x M-1
diffTT_ms = results.diffTT(:).'  * 1000;    % 1 x M-1
sFrac     = results.cycleSystoleFrac(:).';  % 1 x M-1

erp = struct('label', {}, 'nBeats', {}, 'rr_ms', {}, 'rt_ms', {}, ...
             'tt_ms', {}, 'hr_bpm', {}, 'systoleFrac', {}, 'beatIdx', {}, ...
             'meanWave', {}, 'semWave', {}, 'timeAxis_s', {});

for c = 1:nCond
    beatMask = (condAssign == c);            % nBeats x 1 logical

    % Indices into the peak array (1-based beat index k)
    beatIdx  = find(beatMask);

    % For interval parameters indexed at beat k (length M-1), keep only
    % beats where k <= M-1 (the last beat has no following interval).
    intIdx   = beatIdx(beatIdx <= numel(diffRR_ms));

    rr  = diffRR_ms(intIdx);     rr(isnan(rr))  = [];   % drop NaN (invalid pairs)
    rt  = diffRT_ms(intIdx);     rt(isnan(rt))  = [];
    tt  = diffTT_ms(intIdx);     tt(isnan(tt))  = [];
    sf  = sFrac(intIdx);         sf(isnan(sf))  = [];
    hr  = 60 ./ (rr / 1000);    % instantaneous HR from RR (bpm)

    erp(c).label       = conditions(c).label;
    erp(c).nBeats      = sum(beatMask & iv);
    erp(c).rr_ms       = rr;
    erp(c).rt_ms       = rt;
    erp(c).tt_ms       = tt;
    erp(c).hr_bpm      = hr;
    erp(c).systoleFrac = sf;
    erp(c).beatIdx     = beatIdx;

    fprintf('  Condition "%s": %d beats  (mean HR=%.1f bpm, mean RR=%.1f ms)\n', ...
        erp(c).label, erp(c).nBeats, mean(hr,'omitnan'), mean(rr,'omitnan'));
end

% =========================================================================
% 3. Cardiac ERP — epoch ECG around R-peaks, average per condition
% =========================================================================
fs       = results.samplingrate;
preIdx   = round(opts.epochPre_s  * fs);   % samples before R-peak
postIdx  = round(opts.epochPost_s * fs);   % samples after  R-peak
nSamp    = preIdx + postIdx + 1;
tAxis    = (-preIdx:postIdx) / fs;         % time relative to R-peak (s)

ecg      = results.ecg(:).';
nEcg     = numel(ecg);

for c = 1:nCond
    beatMask = (condAssign == c) & iv;
    peakSamps = results.idxRPeak(beatMask);   % sample indices of R-peaks

    epochs = nan(numel(peakSamps), nSamp);
    for k = 1:numel(peakSamps)
        p = peakSamps(k);
        i1 = p - preIdx;
        i2 = p + postIdx;
        if i1 < 1 || i2 > nEcg, continue; end   % skip if epoch out of bounds
        epochs(k, :) = ecg(i1:i2);
    end

    % Baseline correct each epoch to the mean of the pre-R-peak window
    baseline = mean(epochs(:, 1:preIdx), 2, 'omitnan');
    epochs   = epochs - baseline;

    % Average
    erp(c).meanWave   = mean(epochs, 1, 'omitnan');
    erp(c).semWave    = std(epochs,  0, 1, 'omitnan') / sqrt(sum(~isnan(epochs(:,1))));
    erp(c).timeAxis_s = tAxis;

    fprintf('  ERP "%s": %d valid epochs (%.0f ms pre, %.0f ms post)\n', ...
        erp(c).label, sum(~isnan(epochs(:,1))), opts.epochPre_s*1000, opts.epochPost_s*1000);
end

% =========================================================================
% 4. Statistical comparison across conditions
% =========================================================================
params = {'rr_ms', 'rt_ms', 'tt_ms', 'hr_bpm', 'systoleFrac'};
pNames = {'RR interval (ms)', 'RT interval (ms)', 'TT interval (ms)', ...
          'Heart rate (bpm)', 'Systole fraction'};

stats = struct('param', {}, 'test', {}, 'p', {}, 'h', {}, ...
               'groupMeans', {}, 'groupSDs', {}, 'groupNs', {});
for p = 1:numel(params)
    fld  = params{p};
    data = cell(1, nCond);
    for c = 1:nCond
        data{c} = erp(c).(fld)(:);
        data{c} = data{c}(isfinite(data{c}));
    end

    s            = struct();
    s.param      = pNames{p};
    s.groupMeans = cellfun(@mean,   data);
    s.groupSDs   = cellfun(@std,    data);
    s.groupNs    = cellfun(@numel,  data);

    [s.p, s.h, s.test] = localRunTest(data, nCond, opts.alpha);
    stats(p) = s;
end

% =========================================================================
% 5. Print statistics summary
% =========================================================================
fprintf('\n--- Statistical comparison across conditions ---\n');
hdr = sprintf('%-25s  %-16s  %6s  %5s', 'Parameter', 'Test', 'p', 'Sig?');
fprintf('%s\n', hdr);
fprintf('%s\n', repmat('-', 1, numel(hdr)));
for p = 1:numel(stats)
    sig = 'n.s.';
    if stats(p).h, sig = '*'; end
    if stats(p).p < 0.01, sig = '**'; end
    if stats(p).p < 0.001, sig = '***'; end
    fprintf('%-25s  %-16s  %6.4f  %5s\n', ...
        stats(p).param, stats(p).test, stats(p).p, sig);
end
fprintf('\n');

% Per condition means
fprintf('%-25s', 'Parameter');
for c = 1:nCond
    fprintf('  %-18s', conditions(c).label);
end
fprintf('\n');
for p = 1:numel(stats)
    fprintf('%-25s', stats(p).param);
    for c = 1:nCond
        fprintf('  %7.2f ± %7.2f  ', stats(p).groupMeans(c), stats(p).groupSDs(c));
    end
    fprintf('\n');
end

% =========================================================================
% 6. Bundle output
% =========================================================================
erpResults            = struct();
erpResults.conditions = conditions;
erpResults.nCond      = nCond;
erpResults.erp        = erp;
erpResults.stats      = stats;
erpResults.opts       = opts;

% =========================================================================
% 7. Optional save
% =========================================================================
if opts.saveResults
    cfg     = ecgPipelineConfig();
    saveDir = opts.saveDir;
    if isempty(saveDir), saveDir = cfg.paths.results; end
    if ~isfolder(saveDir), mkdir(saveDir); end
    outFile = fullfile(saveDir, [opts.savePrefix '_erp_results.mat']);
    save(outFile, 'erpResults');
    fprintf('  ERP results saved to: %s\n', outFile);
end

% =========================================================================
% 8. Plots
% =========================================================================
if opts.showPlots
    plotErpResults(erpResults);
end

end

% =========================================================================
% Local helpers
% =========================================================================

function opts = localDefaultOpts(opts)
    cfg = ecgPipelineConfig();
    if ~isfield(opts, 'epochPre_s'),  opts.epochPre_s  = 0.2;              end
    if ~isfield(opts, 'epochPost_s'), opts.epochPost_s = 0.6;              end
    if ~isfield(opts, 'showPlots'),   opts.showPlots   = true;             end
    if ~isfield(opts, 'alpha'),       opts.alpha       = 0.05;             end
    if ~isfield(opts, 'saveResults'), opts.saveResults = cfg.saveResults;  end
    if ~isfield(opts, 'saveDir'),     opts.saveDir     = '';               end
    if ~isfield(opts, 'savePrefix'),  opts.savePrefix  = 'erp';            end
end

function localValidateConditions(conditions)
    if isempty(conditions) || ~isstruct(conditions)
        error('runErpAnalysis:invalidConditions', ...
            'conditions must be a nonempty struct array.');
    end
    required = {'label', 'onsets', 'offsets'};
    for f = 1:numel(required)
        if ~isfield(conditions, required{f})
            error('runErpAnalysis:invalidConditions', ...
                'conditions must have field: %s', required{f});
        end
    end
    for c = 1:numel(conditions)
        if numel(conditions(c).onsets) ~= numel(conditions(c).offsets)
            error('runErpAnalysis:invalidConditions', ...
                'conditions(%d): onsets and offsets must have the same length.', c);
        end
        if any(conditions(c).onsets >= conditions(c).offsets)
            error('runErpAnalysis:invalidConditions', ...
                'conditions(%d): all onsets must be < their corresponding offsets.', c);
        end
    end
end

function [p, h, testName] = localRunTest(data, nCond, alpha)
% Run appropriate non-parametric test across nCond groups.
    p        = NaN;
    h        = false;
    testName = 'n/a';

    % Check toolbox availability
    hasStats = license('test', 'statistics_toolbox');

    % Filter to groups with ≥2 observations
    validGroups = cellfun(@numel, data) >= 2;
    if sum(validGroups) < 2
        warning('runErpAnalysis:tooFewData', ...
            'Fewer than 2 groups have sufficient data — skipping test.');
        return;
    end

    try
        if nCond == 2
            testName = 'Wilcoxon';
            if hasStats
                p = ranksum(data{1}, data{2});
            else
                % Fallback: permutation test
                [p, testName] = localPermTest(data{1}, data{2});
            end
        else
            testName = 'Kruskal-Wallis';
            if hasStats
                % Concatenate all data with group labels
                allData   = vertcat(data{:});
                groupVec  = [];
                for c = 1:nCond
                    groupVec = [groupVec; repmat(c, numel(data{c}), 1)]; %#ok<AGROW>
                end
                p = kruskalwallis(allData, groupVec, 'off');
            else
                [p, testName] = localPermTestMulti(data);
            end
        end
        h = p < alpha;
    catch ME
        warning('runErpAnalysis:testFailed', ...
            'Statistical test failed (%s) — returning NaN.', ME.message);
    end
end

function [p, testName] = localPermTest(x, y, nPerm)
% Simple two-sample permutation test on difference of medians.
    if nargin < 3, nPerm = 2000; end
    testName = 'Permutation';
    observed = abs(median(x) - median(y));
    combined = [x(:); y(:)];
    n1       = numel(x);
    n        = numel(combined);
    count    = 0;
    for i = 1:nPerm
        perm  = combined(randperm(n));
        count = count + (abs(median(perm(1:n1)) - median(perm(n1+1:end))) >= observed);
    end
    p = (count + 1) / (nPerm + 1);
end

function [p, testName] = localPermTestMulti(data, nPerm)
% Permutation test for multiple groups (H-statistic analogue).
    if nargin < 2, nPerm = 2000; end
    testName = 'Permutation';
    % Use variance of group medians as test statistic
    obsStat  = var(cellfun(@median, data));
    combined = vertcat(data{:});
    ns       = cellfun(@numel, data);
    n        = numel(combined);
    count    = 0;
    for i = 1:nPerm
        perm = combined(randperm(n));
        idx  = 1;
        gMed = zeros(1, numel(data));
        for c = 1:numel(data)
            gMed(c) = median(perm(idx:idx+ns(c)-1));
            idx = idx + ns(c);
        end
        count = count + (var(gMed) >= obsStat);
    end
    p = (count + 1) / (nPerm + 1);
end
