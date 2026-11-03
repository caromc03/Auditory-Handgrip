function [EEG, tbl] = effort_eeg_hbevents(EEG, hb, varargin)
%EFFORT_EEG_HBEVENTS  Heartbeats as events + cardiac phase of every event (step 4, before pop_epoch).
%
%   [EEG, tbl] = effort_eeg_hbevents(EEG, hb)
%   [EEG, tbl] = effort_eeg_hbevents(EEG, hb, 'rType', 'R')
%
%   EEG   continuous, with the task triggers already written to EEG.event: call it after
%         local_triggers and after the eye channels are appended, immediately before pop_epoch
%   hb    from effort_eeg_heartbeat, same recording (srate and pnts are checked)
%
% Adds one event per detected beat at its R-peak and gives EVERY event (task triggers and
% beats) these fields; pop_epoch copies them into the epoched EEG.event / EEG.epoch, so each
% trial carries the cardiac phase of its sound onset through the rest of the pipeline:
%   beatIdx    beat (index into hb.R) whose cycle contains the event; NaN outside the beats
%   tSinceR    ms from that R-peak to the event
%   rr         ms, RR interval of that cycle
%   phase      tSinceR / rr: 0 at the R-peak, 1 at the next R-peak
%   systole    1 = event at or before the T-end of its cycle, 0 = after it (diastole),
%              NaN = that cycle has no T-end, or the event lies outside the detected beats
%   beatValid  1 = cycle not flagged ectopic by the toolbox, 0 = flagged
% The beat events get type rType: 'R' when the existing event types are strings, 200 when
% they are numbers (no task code is 200), so EEGLAB does not reformat the trigger types.
% tbl lists every event after insertion (continuous latencies and the fields above).
% After epoching, effort_eeg_trialcardiac(EEG) gives the same fields per trial.

opt = struct('rType', []);
for i = 1:2:numel(varargin)
    assert(isfield(opt, varargin{i}), 'effort_eeg_hbevents: unknown option ''%s''.', varargin{i});
    opt.(varargin{i}) = varargin{i + 1};
end
assert(EEG.trials == 1, 'effort_eeg_hbevents: continuous data expected (before pop_epoch).');
assert(isstruct(hb) && isfield(hb, 'R') && isfield(hb, 'TEnd'), 'effort_eeg_hbevents: hb must come from effort_eeg_heartbeat.');
assert(EEG.srate == hb.srate && EEG.pnts == hb.pnts, ...
    'effort_eeg_hbevents: hb is for %d samples at %g Hz, this EEG has %d at %g; rerun effort_eeg_heartbeat on this recording.', ...
    hb.pnts, hb.srate, EEG.pnts, EEG.srate);
assert(~isempty(EEG.event), 'effort_eeg_hbevents: EEG.event is empty; the task triggers must be written first.');
assert(~isfield(EEG.event, 'systole'), 'effort_eeg_hbevents: cardiac fields already present; reload the step-3 data before re-running.');

typesAll = {EEG.event.type};
allNum   = all(cellfun(@(t) isnumeric(t) && isscalar(t), typesAll));
rType    = opt.rType;
if isempty(rType)
    if allNum, rType = 200; else, rType = 'R'; end
end
rStr    = char(string(rType));
typeStr = cellfun(@(t) char(string(t)), typesAll, 'UniformOutput', false);
assert(~any(strcmp(typeStr, rStr)), ...
    'effort_eeg_hbevents: events of type %s already exist; reload the step-3 data before re-running.', rStr);

% ---- tag the existing events ----------------------------------------------
fld = {'beatIdx', 'tSinceR', 'rr', 'phase', 'systole', 'beatValid'};
C   = local_cardiac(double([EEG.event.latency]), hb);
for i = 1:numel(EEG.event)
    for f = 1:numel(fld)
        EEG.event(i).(fld{f}) = C.(fld{f})(i);
    end
end

% ---- add the beats ----------------------------------------------------------
n0 = numel(EEG.event);
Cr = local_cardiac(hb.R, hb);
for k = 1:numel(hb.R)
    EEG.event(n0 + k).type    = rType;
    EEG.event(n0 + k).latency = hb.R(k);
    for f = 1:numel(fld)
        EEG.event(n0 + k).(fld{f}) = Cr.(fld{f})(k);
    end
end

% ---- sort, rebuild urevent, let EEGLAB check --------------------------------
if isfield(EEG.event, 'urevent'), EEG.event = rmfield(EEG.event, 'urevent'); end
EEG.urevent = [];
[~, ord]  = sort([EEG.event.latency]);
EEG.event = EEG.event(ord);
EEG = eeg_checkset(EEG, 'makeur');
EEG = eeg_checkset(EEG, 'eventconsistency');

% ---- table + printout --------------------------------------------------------
ev      = EEG.event;
typeStr = cellfun(@(t) char(string(t)), {ev.type}, 'UniformOutput', false);
isR     = strcmp(typeStr, rStr);
tbl = table((1:numel(ev))', [ev.latency]', typeStr(:), isR(:), ...
            local_col(ev, 'beatIdx'), local_col(ev, 'tSinceR'), local_col(ev, 'rr'), ...
            local_col(ev, 'phase'), local_col(ev, 'systole'), local_col(ev, 'beatValid'), ...
            'VariableNames', {'event', 'latency', 'type', 'isR', 'beatIdx', 'tSinceR', 'rr', 'phase', 'systole', 'beatValid'});

sysTask = tbl.systole(~isR);
fprintf('effort_eeg_hbevents: %d beats added as type %s; %d task events tagged, %d with a systole/diastole label (%.0f%% systole)\n', ...
        sum(isR), rStr, sum(~isR), sum(~isnan(sysTask)), 100 * mean(sysTask(~isnan(sysTask))));
code  = str2double(regexprep(typeStr, '\D', ''));
isSnd = ~isR(:) & ismember(code(:), 71:76);
s     = tbl.systole(isSnd);
fprintf('  sound onsets (71-76): %d, systole %d, diastole %d, unlabelled %d\n', ...
        sum(isSnd), sum(s == 1), sum(s == 0), sum(isnan(s)));
end

% ==========================================================================
function C = local_cardiac(lat, hb)
% cardiac fields for latencies (samples, continuous frame): cycle k is R(k) <= lat < R(k+1)
lat = double(lat(:)');
R   = double(hb.R(:)');
M   = numel(R);
n   = numel(lat);
k   = nan(1, n);
in  = lat >= R(1) & lat < R(M);
k(in) = discretize(lat(in), R);
C = struct('beatIdx', k, 'tSinceR', nan(1, n), 'rr', nan(1, n), 'phase', nan(1, n), ...
           'systole', nan(1, n), 'beatValid', nan(1, n));
ok = ~isnan(k);
kk = k(ok);
C.tSinceR(ok)   = (lat(ok) - R(kk)) / hb.srate * 1e3;
C.rr(ok)        = hb.rr(kk);
C.phase(ok)     = C.tSinceR(ok) ./ C.rr(ok);
C.beatValid(ok) = double(hb.valid(kk));
te    = hb.TEnd(kk);
latOk = lat(ok);
sys   = nan(1, numel(kk));
has   = ~isnan(te);
sys(has) = double(latOk(has) <= te(has));
C.systole(ok) = sys;
end

function v = local_col(ev, f)
v = nan(numel(ev), 1);
for i = 1:numel(ev)
    x = ev(i).(f);
    if ~isempty(x), v(i) = double(x); end
end
end
