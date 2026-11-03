function savedFiles = saveEcgResults(results, outputPath, prefix)
% saveEcgResults  Save ECG pipeline results to MAT and CSV files.
%
%   savedFiles = saveEcgResults(results)
%   savedFiles = saveEcgResults(results, outputPath)
%   savedFiles = saveEcgResults(results, outputPath, prefix)
%
%   results    - struct returned by runEcgAnalysis
%   outputPath - folder where files are written (default: <toolbox>/results)
%   prefix     - filename stem prepended to every output file, e.g. 'EF053'
%                When supplied, files are named  prefix_ecg_results.mat,
%                prefix_rr_intervals.csv, etc.
%                When empty or omitted, the original names are used.
%
%   Written files
%   -------------
%   [prefix_]ecg_results.mat       — full results struct (MATLAB-native)
%   [prefix_]rr_intervals.csv      — R-R intervals in seconds
%   [prefix_]tt_intervals.csv      — T-T intervals in seconds
%   [prefix_]rt_intervals.csv      — R-T intervals in seconds
%   [prefix_]systole_diastole.csv  — per-cycle systole / diastole
%
%   savedFiles  - struct with fields .mat, .rr, .tt, .rt, .systoleDiastole

if nargin < 2 || isempty(outputPath)
    outputPath = fullfile(fileparts(mfilename('fullpath')), 'results');
end
if nargin < 3
    prefix = '';
end
if ~ischar(outputPath) && ~isstring(outputPath)
    error('saveEcgResults:InvalidInput', 'outputPath must be a character or string.');
end
outputPath = char(outputPath);
if ~ischar(prefix) && ~isstring(prefix)
    error('saveEcgResults:InvalidInput', 'prefix must be a character or string.');
end
prefix = char(prefix);
if ~isempty(prefix)
    stem = [prefix '_'];   % e.g. 'EF053_'
else
    stem = '';             % original behaviour
end
if ~isfolder(outputPath)
    mkdir(outputPath);
end

if ~isstruct(results)
    error('saveEcgResults:InvalidInput', 'results must be a struct from runEcgAnalysis.');
end
requiredFields = {'idxRPeak', 'idxTPeak', 'diffRT', 'diffRR', 'diffTT'};
for k = 1:numel(requiredFields)
    if ~isfield(results, requiredFields{k})
        error('saveEcgResults:InvalidInput', ...
            'results is missing field ''%s''. Run runEcgAnalysis first.', requiredFields{k});
    end
end

%% MAT file — full results struct
matPath = fullfile(outputPath, [stem 'ecg_results.mat']);
save(matPath, '-struct', 'results');
fprintf('Saved MAT : %s\n', matPath);

%% CSV — R-R intervals
rrPath = fullfile(outputPath, [stem 'rr_intervals.csv']);
localWriteCsv(rrPath, results.diffRR(:), 'rr_interval_s');
fprintf('Saved CSV : %s  (%d values)\n', rrPath, numel(results.diffRR));

%% CSV — T-T intervals
ttPath = fullfile(outputPath, [stem 'tt_intervals.csv']);
localWriteCsv(ttPath, results.diffTT(:), 'tt_interval_s');
fprintf('Saved CSV : %s  (%d values)\n', ttPath, numel(results.diffTT));

%% CSV — R-T intervals
rtPath = fullfile(outputPath, [stem 'rt_intervals.csv']);
localWriteCsv(rtPath, results.diffRT(:), 'rt_interval_s');
fprintf('Saved CSV : %s  (%d values)\n', rtPath, numel(results.diffRT));

%% CSV — systole / diastole per cycle
sdPath = fullfile(outputPath, [stem 'systole_diastole.csv']);
if isfield(results, 'cycleSystole_s') && ~isempty(results.cycleSystole_s)
    sys  = results.cycleSystole_s(:);
    dia  = results.cycleDiastole_s(:);
    frac = results.cycleSystoleFrac(:);
    idx  = (1:numel(sys)).';
    fid  = fopen(sdPath, 'w');
    if fid < 0
        error('saveEcgResults:FileError', 'Cannot open file: %s', sdPath);
    end
    fprintf(fid, 'cycle_idx,systole_s,diastole_s,systole_fraction\n');
    for k = 1:numel(sys)
        fprintf(fid, '%d,%.6f,%.6f,%.6f\n', idx(k), sys(k), dia(k), frac(k));
    end
    fclose(fid);
    fprintf('Saved CSV : %s  (%d cycles)\n', sdPath, numel(sys));
end

savedFiles = struct('mat', matPath, 'rr', rrPath, 'tt', ttPath, 'rt', rtPath, ...
                    'systoleDiastole', sdPath);

end

% -------------------------------------------------------------------------

function localWriteCsv(filePath, values, headerName)
% Write a single-column numeric vector to a CSV with a header row.

fid = fopen(filePath, 'w');
if fid < 0
    error('saveEcgResults:FileError', 'Cannot open file for writing: %s', filePath);
end
fprintf(fid, '%s\n', headerName);
fprintf(fid, '%.6f\n', values);
fclose(fid);

end
