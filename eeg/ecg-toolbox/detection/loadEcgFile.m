function data = loadEcgFile(filePath)
% loadEcgFile  Load an ECG recording from a .mat or .csv/.txt file.
%
%   data = loadEcgFile(filePath)
%
%   Supported formats
%   -----------------
%   .mat    Searches variable names by pattern for the ECG signal, time
%           axis, and sampling rate.  Falls back to heuristics when no
%           standard name is found.
%
%   .csv / .txt   Expects one or two numeric columns:
%     Two columns — first = time (seconds), second = ECG signal.
%                   Sampling rate is derived from the time column.
%     One column  — ECG only; sampling rate MUST appear in a header
%                   comment, e.g.:  # fs = 500
%
%   Sampling rate is ALWAYS inferred from the file contents — it is never
%   read from ecgPipelineConfig.  An error is raised if it cannot be
%   determined.
%
%   Output struct (compatible with runEcgAnalysis):
%     .ecg          ECG signal (row vector)
%     .time         time axis in seconds (row vector)
%     .samplingrate sampling rate in Hz
%     .sourceFile   absolute path to the loaded file

if nargin < 1 || isempty(filePath)
    error('loadEcgFile:InvalidInput', 'filePath is required.');
end
filePath = char(filePath);
if ~isfile(filePath)
    error('loadEcgFile:FileNotFound', 'File not found: %s', filePath);
end

[~, ~, ext] = fileparts(filePath);
switch lower(ext)
    case '.mat'
        data = localLoadMat(filePath);
    case {'.csv', '.txt'}
        data = localLoadCsv(filePath);
    otherwise
        error('loadEcgFile:UnsupportedFormat', ...
              'Unsupported file extension ''%s''. Use .mat or .csv/.txt.', ext);
end

fprintf('loadEcgFile: ready — %.1f s of ECG at %.1f Hz (%d samples)\n', ...
    data.time(end) - data.time(1), data.samplingrate, numel(data.ecg));

end

% =========================================================================

function data = localLoadMat(filePath)

s      = load(filePath);
fields = fieldnames(s);

%% --- Detect ECG signal ------------------------------------------------
ecgNamePatterns = {'^ecg$','^ecgdata$','^ECG$','^ecgData$','^signal$','^data$','^eeg$'};
ecgField = localFindField(fields, ecgNamePatterns);

if isempty(ecgField)
    ecgField = localLongestNumericVector(s, fields);
end
if isempty(ecgField)
    error('loadEcgFile:NoEcgFound', ...
        'Could not identify an ECG signal in %s.\nAvailable fields: %s', ...
        filePath, strjoin(fields, ', '));
end

ecg = double(s.(ecgField));
ecg = ecg(:).';
fprintf('loadEcgFile: ECG signal  => field ''%s''  (%d samples)\n', ecgField, numel(ecg));

%% --- Detect sampling rate ---------------------------------------------
fsNamePatterns = {'^fs$','^Fs$','^samplingrate$','^samplerate$','^sample_rate$','^srate$','^sr$','^Srate$'};
fsField        = localFindField(fields, fsNamePatterns);
samplingrate   = [];

if ~isempty(fsField)
    v = s.(fsField);
    if isscalar(v) && isnumeric(v) && v > 0
        samplingrate = double(v);
        fprintf('loadEcgFile: sampling rate => field ''%s''  (%.1f Hz)\n', fsField, samplingrate);
    end
end

%% --- Detect time axis -------------------------------------------------
timeNamePatterns = {'^ecgtime$','^ecgTime$','^time$','^Time$','^t$','^times$'};
timeField        = localFindField(fields, timeNamePatterns);
myTime           = [];

if ~isempty(timeField)
    v = double(s.(timeField));
    v = v(:).';
    if numel(v) == numel(ecg) && isnumeric(v)
        myTime = v;
        fprintf('loadEcgFile: time axis    => field ''%s''\n', timeField);
        if isempty(samplingrate)
            samplingrate = 1 / mean(diff(myTime));
            fprintf('loadEcgFile: sampling rate derived from time vector: %.1f Hz\n', samplingrate);
        end
    end
end

if isempty(samplingrate)
    error('loadEcgFile:NoSamplingRate', ...
          ['Could not infer sampling rate from ''%s''.\n' ...
           'The file must contain an ''fs'' / ''samplingrate'' variable, or a ' ...
           'time vector from which it can be derived.'], filePath);
end

if isempty(myTime)
    myTime = (0:numel(ecg)-1) / samplingrate;
    fprintf('loadEcgFile: time axis computed from sampling rate.\n');
end

data = struct('ecg', ecg, 'time', myTime, ...
              'samplingrate', samplingrate, 'sourceFile', filePath);
end

% =========================================================================

function data = localLoadCsv(filePath)
% Load a CSV/TXT file with ECG data.
%
%   Two columns:  [time(s), ECG] — sampling rate derived from time.
%   One column:   ECG only — sampling rate must appear in a header comment:
%                   # fs = 500
%                   # samplingrate = 500

% --- Parse header comments for embedded sampling rate ------------------
samplingrate = [];
fid = fopen(filePath, 'r');
while true
    line = fgetl(fid);
    if ~ischar(line), break; end
    line = strtrim(line);
    if ~isempty(line) && (line(1) == '#' || line(1) == '%')
        tok = regexp(line, ...
            '(?:fs|samplingrate|sample_rate|srate)\s*=\s*([0-9.]+)', ...
            'tokens', 'ignorecase');
        if ~isempty(tok)
            samplingrate = str2double(tok{1}{1});
        end
    elseif ~isempty(line) && (line(1) >= '0' && line(1) <= '9' || line(1) == '-')
        break;  % reached numeric data
    end
end
fclose(fid);

% --- Load numeric data --------------------------------------------------
iopts = detectImportOptions(filePath);
m = readmatrix(filePath, iopts);

if isempty(m) || ~isnumeric(m)
    error('loadEcgFile:BadCsv', 'Could not read numeric data from ''%s''.', filePath);
end

if size(m, 2) >= 2
    myTime = double(m(:, 1)).';
    ecg    = double(m(:, 2)).';
    if isempty(samplingrate) && numel(myTime) > 1
        dt = mean(diff(myTime));
        if dt > 0
            samplingrate = 1 / dt;
            fprintf('loadEcgFile: sampling rate derived from time column: %.1f Hz\n', samplingrate);
        end
    end
else
    ecg = double(m(:, 1)).';
    if isempty(samplingrate)
        error('loadEcgFile:NoSamplingRate', ...
              ['CSV file ''%s'' has a single ECG column but no sampling-rate header.\n' ...
               'Add a comment line such as:  # fs = 500'], filePath);
    end
    myTime = (0:numel(ecg)-1) / samplingrate;
end

if isempty(samplingrate)
    error('loadEcgFile:NoSamplingRate', ...
          'Could not infer sampling rate from ''%s''.', filePath);
end

fprintf('loadEcgFile: CSV — %d samples, %.1f Hz\n', numel(ecg), samplingrate);
data = struct('ecg', ecg, 'time', myTime, ...
              'samplingrate', samplingrate, 'sourceFile', filePath);
end

% =========================================================================

function match = localFindField(fields, patterns)
match = '';
for p = 1:numel(patterns)
    for f = 1:numel(fields)
        if ~isempty(regexp(lower(fields{f}), lower(patterns{p}), 'once'))
            match = fields{f};
            return;
        end
    end
end
end

function best = localLongestNumericVector(s, fields)
best  = '';
bestN = 0;
for f = 1:numel(fields)
    v = s.(fields{f});
    if isnumeric(v) && isvector(v) && numel(v) > bestN
        bestN = numel(v);
        best  = fields{f};
    end
end
end
