function T = effort_eeg_trialcardiac(EEG, codes)
%EFFORT_EEG_TRIALCARDIAC  Cardiac phase of the time-locking event of every epoch.
%
%   T = effort_eeg_trialcardiac(EEG)           sound onsets, codes 71:76
%   T = effort_eeg_trialcardiac(EEG, codes)
%
% Works on any epoched file of the pipeline (step 4 onward, per-run final files included),
% provided effort_eeg_hbevents ran before pop_epoch. One row per epoch, in the file's
% current trial order:
%   epoch, code, beatIdx, tSinceR (ms since the R-peak), rr (ms), phase (0-1),
%   systole (1 systole / 0 diastole / NaN unlabelled), beatValid (0 = ectopic cycle)
% Example:  T = effort_eeg_trialcardiac(EEG);  sys = T.systole == 1;  dia = T.systole == 0;

if nargin < 2 || isempty(codes), codes = 71:76; end
assert(EEG.trials > 1 || ~isempty(EEG.epoch), 'effort_eeg_trialcardiac: epoched data expected.');
assert(isfield(EEG.event, 'systole') && isfield(EEG.event, 'epoch'), ...
    'effort_eeg_trialcardiac: no cardiac fields in EEG.event; effort_eeg_hbevents must run before pop_epoch.');

ev   = EEG.event;
nT   = EEG.trials;
t0   = round(-EEG.xmin * EEG.srate) + 1;            % sample of time zero inside an epoch
epo  = [ev.epoch];
latI = [ev.latency] - (epo - 1) * EEG.pnts;          % latency inside its epoch
code = cellfun(@local_code, {ev.type});
lock = abs(latI - t0) < 0.5 & ismember(code, codes);

vars = {'beatIdx', 'tSinceR', 'rr', 'phase', 'systole', 'beatValid'};
out  = nan(nT, numel(vars));
codeOut = nan(nT, 1);
nMulti  = 0;
for e = 1:nT
    i = find(lock & epo == e);
    if isempty(i), continue; end
    if numel(i) > 1, nMulti = nMulti + 1; i = i(1); end
    codeOut(e) = code(i);
    for v = 1:numel(vars)
        x = ev(i).(vars{v});
        if ~isempty(x), out(e, v) = double(x); end
    end
end
T = [table((1:nT)', codeOut, 'VariableNames', {'epoch', 'code'}), ...
     array2table(out, 'VariableNames', vars)];

nMiss = sum(isnan(codeOut));
if nMiss > 0
    warning('effort_eeg_trialcardiac:lock', '%d of %d epochs have no time-locking event with a code in [%s].', ...
            nMiss, nT, num2str(codes));
end
if nMulti > 0
    warning('effort_eeg_trialcardiac:multi', '%d epochs had several time-locking events; the first was used.', nMulti);
end
fprintf('effort_eeg_trialcardiac: %d epochs: systole %d, diastole %d, unlabelled %d\n', ...
        nT, sum(T.systole == 1), sum(T.systole == 0), sum(isnan(T.systole)));
end

function c = local_code(t)
if isnumeric(t)
    c = double(t);
    if isempty(c), c = NaN; end
    return
end
c = str2double(regexprep(char(string(t)), '\D', ''));
end
