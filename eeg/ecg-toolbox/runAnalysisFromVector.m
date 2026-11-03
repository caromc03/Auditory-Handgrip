function results = runAnalysisFromVector(ecg, samplingrate, showPlots, saveResults)
%% runAnalysisFromVector  Run the full ECG analysis pipeline from a raw vector.
%
%   results = runAnalysisFromVector(ecg, samplingrate)
%   results = runAnalysisFromVector(ecg, samplingrate, showPlots)
%   results = runAnalysisFromVector(ecg, samplingrate, showPlots, saveResults)
%
%   This is the sibling of runAnalysis.m for callers who already have the
%   ECG in memory (e.g. extracted from an EEG dataset) and don't need
%   loadEcgFile.  All steps and console output match runAnalysis.m.
%
%   Inputs
%   ------
%   ecg          numeric ECG vector (required)
%   samplingrate sampling rate in Hz (positive scalar; required)
%   showPlots    logical (default: true)
%   saveResults  logical override.  [] (default) → use cfg.saveResults
%                from ecgPipelineConfig.  Pass true/false to override.
%
%   Output
%   ------
%   results      struct produced by runEcgAnalysis (see that file)

if nargin < 3 || isempty(showPlots),  showPlots   = true; end
if nargin < 4,                        saveResults = [];   end

if isempty(ecg) || ~isvector(ecg) || ~isnumeric(ecg)
    error('runAnalysisFromVector:InvalidInput', ...
          'ecg must be a nonempty numeric vector.');
end
if isempty(samplingrate) || ~isscalar(samplingrate) || ...
        ~isnumeric(samplingrate) || samplingrate <= 0
    error('runAnalysisFromVector:InvalidInput', ...
          'samplingrate must be a positive scalar.');
end

% ecgPipelineConfig() also adds every toolbox subfolder to the path.
cfg = ecgPipelineConfig();
if isempty(saveResults)
    saveResults = cfg.saveResults;
end

data = struct('ecg', ecg(:).', 'samplingrate', samplingrate);
opts = struct('showPlots', showPlots);

% --- Pipeline (Steps 1-4 inside runEcgAnalysis) -----------------------
fprintf('=== ECG analysis: <vector input> ===\n');
results = runEcgAnalysis(data, opts);

fprintf('  R-peaks=%d  T-peaks=%d  valid=%d/%d  meanRR=%.3fs  meanRT=%.3fs  missed=%d\n', ...
    numel(results.idxRPeak), numel(results.idxTPeak), ...
    sum(results.isValidBeat), numel(results.isValidBeat), ...
    mean(results.diffRR, 'omitnan'), mean(results.diffRT, 'omitnan'), ...
    numel(results.missedBeats.gapIndex));

% --- Optional save ---------------------------------------------------
if saveResults
    fprintf('\n=== Step 6: Saving results ===\n');
    saveEcgResults(results, cfg.paths.results, 'vectorInput');
    fprintf('  Results written to: %s\n', cfg.paths.results);
else
    fprintf('\n=== Step 6: Saving skipped (saveResults = false) ===\n');
end

% --- Optional HR summary plot ---------------------------------------
if showPlots
    heartrateplot(results);
end

fprintf('\n=== Analysis complete ===\n');

end
