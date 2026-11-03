function runEcgDemo(showPlots)
% runEcgDemo  Run the ECG pipeline on two synthetic demo signals.
%
%   runEcgDemo          — opens plots when a display is available
%   runEcgDemo(false)   — silent (no figures), useful for batch runs

if nargin < 1
    showPlots = usejava('desktop');
end

baseDir = fileparts(mfilename('fullpath'));
addpath(baseDir);

for iSample = 1:2
    data    = generateDemoEcg(iSample);
    results = runEcgAnalysis(data, struct('showPlots', showPlots));
    fprintf('Synthetic sample %d: R=%d, T=%d, RT=%d, meanRT=%.4f s\n', ...
        iSample, numel(results.idxRPeak), numel(results.idxTPeak), ...
        numel(results.diffRT), mean(results.diffRT));
end

end