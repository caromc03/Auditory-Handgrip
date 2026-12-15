function C = pitch_read_csv(file)
% PITCH_READ_CSV  Read one results file of the ONLINE pitch task (CSV) into a struct of columns.
%
%   C = pitch_read_csv(file)
%
% C.<columnName> is an N x 1 numeric column when every entry of that column is a number (or empty /
% NaN), otherwise an N x 1 cell array of text. C.nRows = N, C.columnNames = names in file order.
% The file is the one the browser task downloads (<id>_pitch_online_<part>_<date>_<time>.csv):
% comma separated, text containing commas in double quotes, first line = column names.
% Written without readtable so that every column keeps a predictable type.

if ~exist(file, 'file')
    error('pitch_read_csv: file not found: %s', file);
end
txt = fileread(file);
txt = strrep(txt, sprintf('\r\n'), sprintf('\n'));
txt = strrep(txt, sprintf('\r'), sprintf('\n'));
if ~isempty(txt) && double(txt(1)) == 65279          % byte-order mark
    txt = txt(2:end);
end
rowsTxt = strsplit(txt, sprintf('\n'));
rowsTxt = rowsTxt(~cellfun('isempty', strtrim(rowsTxt)));
if numel(rowsTxt) < 2
    error('pitch_read_csv: %s has no data rows.', file);
end

header = local_split(rowsTxt{1});
nCol = numel(header);
nRow = numel(rowsTxt) - 1;
raw = cell(nRow, nCol);
for r = 1:nRow
    f = local_split(rowsTxt{r + 1});
    if numel(f) ~= nCol
        error('pitch_read_csv: line %d of %s has %d fields, expected %d.', r + 1, file, numel(f), nCol);
    end
    raw(r, :) = f;
end

C = struct();
names = cell(1, nCol);
for c = 1:nCol
    name = regexprep(strtrim(header{c}), '[^A-Za-z0-9_]', '_');
    if isempty(name) || ~isletter(name(1)), name = ['col_' name]; end
    names{c} = name;
    col = raw(:, c);
    num = str2double(col);
    isBlank = cellfun('isempty', col) | strcmpi(col, 'NaN');
    looksLikeList = any(strncmp(col, '[', 1));                 % e.g. keysPlayedReport = [23 28]
    if ~looksLikeList && isreal(num) && all(isBlank | ~isnan(num))
        C.(name) = num;
    else
        C.(name) = col;
    end
end
C.columnNames = names;
C.nRows = nRow;
end


function fields = local_split(line)
% Split one CSV line at the commas that are not inside double quotes; strip the quotes.
isQuote = (line == '"');
q = find(isQuote);
inQuotes = false(size(line));
for k = 1:2:numel(q) - 1
    inQuotes(q(k):q(k + 1)) = true;
end
commaPos = find(line == ',' & ~inQuotes);
edges = [0, commaPos, numel(line) + 1];
fields = cell(1, numel(edges) - 1);
for j = 1:numel(fields)
    s = line(edges(j) + 1:edges(j + 1) - 1);
    if numel(s) >= 2 && s(1) == '"' && s(end) == '"'
        s = strrep(s(2:end - 1), '""', '"');
    end
    fields{j} = s;
end
end
