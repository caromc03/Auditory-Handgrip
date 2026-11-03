function runEcgTests()
% runEcgTests  Run regression and error-handling checks for the ECG toolbox.
%
%   runEcgTests()
%
%   Prints "runEcgTests: all checks passed" on success.
%   Throws an assertion error if any check fails.

baseDir = fileparts(mfilename('fullpath'));
addpath(baseDir);
set(0, 'DefaultFigureVisible', 'off');

for iSample = 1:2
    data    = generateDemoEcg(iSample);
    results = runEcgAnalysis(data, struct('showPlots', false));
    assert(~isempty(results.idxRPeak),                              'R peaks should not be empty.');
    assert(~isempty(results.idxTPeak),                              'T peaks should not be empty.');
    assert(~isempty(results.diffRT),                                'RT intervals should not be empty.');
    assert(numel(results.idxTPeak) <= numel(results.idxRPeak),      'T peaks should not exceed R peaks.');
    assert(all(results.diffRT(~isnan(results.diffRT)) > 0),         'RT intervals (valid beats) should be positive.');
end

assertThrows(@() runEcgAnalysis([],                                         struct('showPlots', false)), 'runEcgAnalysis:InvalidInput');
assertThrows(@() detectRPeaks([],                   500),                                               'detectRPeaks:InvalidInput');
assertThrows(@() detectTPeaks(1,                    [],    500, false),                                 'detectTPeaks:InvalidInput');
assertThrows(@() computeRtIntervals(1,              1,     [],  false),                                'computeRtIntervals:InvalidInput');
assertThrows(@() runEcgAnalysis(struct('ecg', [1 NaN 2], 'samplingrate', 500), struct('showPlots', false)), 'runEcgAnalysis:InvalidInput');

fprintf('runEcgTests: all checks passed\n');

end

function assertThrows(funHandle, expectedIdentifier)

thrown = false;
try
    funHandle();
catch exception
    thrown = true;
    assert(strcmp(exception.identifier, expectedIdentifier), ...
        sprintf('Expected %s but got %s', expectedIdentifier, exception.identifier));
end
assert(thrown, sprintf('Expected exception %s was not thrown.', expectedIdentifier));

end