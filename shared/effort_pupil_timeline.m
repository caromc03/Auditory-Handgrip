function L = effort_pupil_timeline(paths, session)
% effort_pupil_timeline  Load grip data, cleaned pupil and trigger alignment for one or both
% sessions and put EVERYTHING on one common time axis.
%
%   L = effort_pupil_timeline(paths, 'both')   merged grip mat (paths.mergedGripMat), sessions 1 + 2
%   L = effort_pupil_timeline(paths, '1')      session 1 grip mat only
%   L = effort_pupil_timeline(paths, '2')      session 2 grip mat only
%
% Time axis of every output (trial time columns, pupil, effort log, continuous effort):
%     t = seconds from that session's task start + (k - 1) * L.SESSION_SHIFT_SEC
% where k = 1 for the first session loaded and 2 for the second. So a trial and a pupil sample
% are comparable with plain subtraction whichever session they come from, and two sessions can
% never overlap on the axis (the task clock, GetSecs, restarts between days, so raw session-1 and
% session-2 timestamps CAN overlap; the merged file keeps each session's own taskStart in
% data.sessions(k).taskStart, which is what is subtracted here).
%
% Pupil samples: EyeLink time is first moved onto the task clock with the per-session offset from
% check_trigger_alignment (threshold-cross codes 61-66, fallback effort-cue codes 51-56), then
% re-based like everything else.
%
% Output L (column vectors unless noted):
%   .mode, .sessionNums, .SESSION_SHIFT_SEC
%   .data            the loaded grip struct (untouched)
%   .trials          data.trials with the time columns re-based, plus sessionNum and originalRow
%   .timeColumns     which columns were re-based
%   .pupilTime, .pupilDiam, .pupilSession
%   .hasEffort, .effortTime, .effortV, .effortSession          (data.effortLog, gate windows)
%   .hasContinuous, .ceTime, .ceV, .cePhase, .ceSession        (data.continuousEffort)
%   .lowThr, .highThr, .zeroOffset, .effortRecordingVersion   (data.calibration; units, see below)
%   .gripTime, .gripV    effortLog + continuousEffort together (eff units), for window tests only
% All effort values (effortV, ceV, gripV) are in eff units = max(0, raw - zeroOffset), the scale of
% lowThr / highThr, whatever the file version (v1 files are converted here).
%   .sessions(k)     sessionNum, taskStart, shift, offsetSec, offsetFamily, offsetCodes, nPupil,
%                    pupilCsv, triggerAlignMat, T (the alignment table)

if nargin < 2 || isempty(session), session = 'both'; end
session = lower(char(string(session)));

PRIMARY_OFFSET_CODES  = 61:66;   % THRESHOLD_CROSS = 60 + combo (main sessions send 62/63/65/66)
FALLBACK_OFFSET_CODES = 51:56;   % EFFORT_CUE      = 50 + combo
SESSION_SHIFT_SEC     = 1e6;     % spacing between sessions on the common axis (a session lasts < 2 h)
EYE_TO_ANALYZE        = 'both';  % 'left' | 'right' | 'both' (= mean_pupil written by eyecleaning_handgrip)

%% Which files
switch session
    case 'both'
        gripMat = paths.mergedGripMat;
        sessionNums = [1 2];
        if ~isfile(gripMat)
            error('Merged grip mat not found: %s\nRun merge_sessions(paths) first.', gripMat);
        end
    case {'1', '2'}
        s = str2double(session);
        gripMat = paths.gripMat{s};
        sessionNums = s;
        if ~isfile(gripMat)
            error('Session %d grip mat not found: %s', s, gripMat);
        end
    otherwise
        error('session must be ''1'', ''2'' or ''both''. Got: %s', session);
end
K = numel(sessionNums);
files = cell(1, K);
for k = 1:K
    f = effort_run_files(paths, sessionNums(k));
    if ~isfile(f.pupilCsvClean)
        error('Session %d cleaned pupil CSV not found: %s\nRun eyecleaning_handgrip(paths, %d) first.', sessionNums(k), f.pupilCsvClean, sessionNums(k));
    end
    if ~isfile(f.triggerAlignMat)
        error('Session %d trigger alignment mat not found: %s\nRun check_trigger_alignment(paths, %d) first.', sessionNums(k), f.triggerAlignMat, sessionNums(k));
    end
    files{k} = f;
end

%% Grip data and per-session task start
S = load(gripMat, 'data');
if ~isfield(S, 'data') || ~isstruct(S.data) || ~isfield(S.data, 'trials') || ~istable(S.data.trials)
    error('%s: expected task output with data.trials.', gripMat);
end
data   = S.data;
trials = data.trials;
vn     = trials.Properties.VariableNames;

taskStart = nan(1, K);
if strcmp(session, 'both')
    if ~isfield(data, 'sessions') || ~ismember('sessionNum', vn) || ~isfield(data, 'mergeVersion') || data.mergeVersion < 2
        error(['%s was written by an older merge_sessions (no per-session provenance / sessionNum column).\n' ...
               'Re-run merge_sessions(paths) with the current version.'], gripMat);
    end
    for k = 1:K
        idx = find([data.sessions.sessionNum] == sessionNums(k), 1);
        if isempty(idx) || ~isfield(data.sessions, 'taskStart') || ~isscalar(data.sessions(idx).taskStart) || ~isfinite(data.sessions(idx).taskStart)
            error('%s: no taskStart for session %d in data.sessions.', gripMat, sessionNums(k));
        end
        taskStart(k) = double(data.sessions(idx).taskStart);
    end
else
    if ~isfield(data, 'taskStart') || ~isscalar(data.taskStart) || ~isfinite(data.taskStart)
        error('%s: data.taskStart missing or NaN, trial times cannot be put on a task-relative axis.', gripMat);
    end
    taskStart = double(data.taskStart);
    if ~ismember('sessionNum', vn)
        trials.sessionNum = sessionNums * ones(height(trials), 1);
    end
end
shift = -taskStart + (0:K-1) * SESSION_SHIFT_SEC;   % per session k: t_axis = t_GetSecs + shift(k)

%% Re-base the trial time columns (GetSecs -> common axis)
timeCols = {'trialStart', 'cueOnset', 'cueFlipTime', 'thresholdOnset', 'gateEnd', 'soundOnset', ...
            'localizationWindowOnset', 'localizationClickTime', 'predictionWindowOnset', 'predictionClickTime', 'trialEnd'};
timeCols = timeCols(ismember(timeCols, vn));
sessOfRow = double(trials.sessionNum);
for c = 1:numel(timeCols)
    v = double(trials.(timeCols{c}));
    for k = 1:K
        m = sessOfRow == sessionNums(k);
        v(m) = v(m) + shift(k);
    end
    trials.(timeCols{c}) = v;
end
trials.originalRow = (1:height(trials))';

%% Pupil: EyeLink ms -> task clock (offset) -> common axis (shift)
pupilTime = []; pupilDiam = []; pupilSession = [];
sessions = struct('sessionNum', {}, 'taskStart', {}, 'shift', {}, 'offsetSec', {}, 'offsetFamily', {}, ...
                  'offsetCodes', {}, 'nPupil', {}, 'pupilCsv', {}, 'triggerAlignMat', {}, 'T', {});
for k = 1:K
    f  = files{k};
    St = load(f.triggerAlignMat, 'T');
    if ~isfield(St, 'T'), error('%s: no variable T (run check_trigger_alignment again).', f.triggerAlignMat); end
    T  = St.T;
    [offsetSec, family, codes] = local_offset(T, PRIMARY_OFFSET_CODES, FALLBACK_OFFSET_CODES);
    if ~isfinite(offsetSec)
        error('Session %d: %s has no threshold-cross (61-66) or effort-cue (51-56) rows with pairs; cannot align the pupil clock.', ...
            sessionNums(k), f.triggerAlignMat);
    end
    P    = readtable(f.pupilCsvClean);
    diam = local_eye(P, EYE_TO_ANALYZE);
    t    = double(P.time) / 1000 + offsetSec + shift(k);
    keep = isfinite(t);
    pupilTime    = [pupilTime;    t(keep)];                                    %#ok<AGROW>
    pupilDiam    = [pupilDiam;    diam(keep)];                                 %#ok<AGROW>
    pupilSession = [pupilSession; sessionNums(k) * ones(sum(keep), 1)];        %#ok<AGROW>
    sessions(k).sessionNum      = sessionNums(k);
    sessions(k).taskStart       = taskStart(k);
    sessions(k).shift           = shift(k);
    sessions(k).offsetSec       = offsetSec;
    sessions(k).offsetFamily    = family;
    sessions(k).offsetCodes     = codes;
    sessions(k).nPupil          = sum(keep);
    sessions(k).pupilCsv        = f.pupilCsvClean;
    sessions(k).triggerAlignMat = f.triggerAlignMat;
    sessions(k).T               = T;
    fprintf('effort_pupil_timeline: session %d | clock offset %+.6f s (%s, codes %s) | %d pupil samples\n', ...
        sessionNums(k), offsetSec, family, mat2str(codes(:)'), sum(keep));
end

%% Effort log (gate windows) and continuous effort: t_task is already relative to each session's taskStart
[hasEffort, effortTime, effortV, effortSession] = local_rebase_log(data, 'effortLog', sessionNums, SESSION_SHIFT_SEC, gripMat);
[hasContinuous, ceTime, ceV, ceSession, cePhase] = local_rebase_log(data, 'continuousEffort', sessionNums, SESSION_SHIFT_SEC, gripMat);

%% Calibration and effort units
lowThr = NaN; highThr = NaN; zeroOffset = 0;
if isfield(data, 'calibration') && isstruct(data.calibration)
    if isfield(data.calibration, 'lowThr'),  lowThr  = double(data.calibration.lowThr);  end
    if isfield(data.calibration, 'highThr'), highThr = double(data.calibration.highThr); end
    if isfield(data.calibration, 'zeroOffset') && isfinite(data.calibration.zeroOffset)
        zeroOffset = double(data.calibration.zeroOffset);
    end
end
% effortRecordingVersion 2 (task build of 2026): effortLog AND every continuousEffort phase are in
% eff units = max(0, raw - zeroOffset), i.e. on the threshold scale. v1 files (<= June 2026) stored
% RAW volts in the non-gate continuousEffort phases; those are converted here so callers never
% subtract zeroOffset themselves.
effortRecordingVersion = 1;
if isfield(data, 'effortRecordingVersion') && ~isempty(data.effortRecordingVersion)
    effortRecordingVersion = double(data.effortRecordingVersion);
end
if effortRecordingVersion < 2 && hasContinuous
    isGate = cePhase == "gate";
    ceV(~isGate) = max(0, ceV(~isGate) - zeroOffset);
end
% Whole-run grip trace (gate windows + everything between them), eff units, for tests like
% 'did the subject grip during the cue?'. Not for interpolation: gate samples appear in both logs.
gripTime = [effortTime; ceTime]; gripV = [effortV; ceV];
[gripTime, order] = sort(gripTime); gripV = gripV(order);

%% Pack
L = struct();
L.mode              = session;
L.sessionNums       = sessionNums;
L.SESSION_SHIFT_SEC = SESSION_SHIFT_SEC;
L.gripMat           = gripMat;
L.data              = data;
L.trials            = trials;
L.timeColumns       = timeCols;
L.pupilTime         = pupilTime;
L.pupilDiam         = pupilDiam;
L.pupilSession      = pupilSession;
L.hasEffort         = hasEffort;
L.effortTime        = effortTime;
L.effortV           = effortV;
L.effortSession     = effortSession;
L.hasContinuous     = hasContinuous;
L.ceTime            = ceTime;
L.ceV               = ceV;
L.cePhase           = cePhase;
L.ceSession         = ceSession;
L.lowThr            = lowThr;
L.highThr           = highThr;
L.zeroOffset        = zeroOffset;
L.effortRecordingVersion = effortRecordingVersion;
L.gripTime          = gripTime;
L.gripV             = gripV;
L.sessions          = sessions;
end


%% ------------------------------------------------------------------------
function [offsetSec, family, codes] = local_offset(T, primary, fallback)
% Task clock = EyeLink clock + offsetSec. T.meanDiff_ms = EyeLink - Task per code (check_trigger_alignment).
offsetSec = NaN; family = ''; codes = [];
if ~istable(T) || ~all(ismember({'code', 'nPairs', 'meanDiff_ms'}, T.Properties.VariableNames)), return; end
code = double(T.code); n = double(T.nPairs); d = double(T.meanDiff_ms);
use = ismember(code, primary) & n > 0; family = 'threshold triggers';
if ~any(use), use = ismember(code, fallback) & n > 0; family = 'effort cue triggers'; end
if ~any(use), family = ''; return; end
offsetSec = -sum(d(use) .* n(use)) / sum(n(use)) / 1000;
codes = code(use);
end

function diam = local_eye(P, which)
vn = P.Properties.VariableNames;
switch lower(which)
    case 'left',  diam = double(P.left_pupil);
    case 'right', diam = double(P.right_pupil);
    case 'both'
        if ismember('mean_pupil', vn)
            diam = double(P.mean_pupil);
        else
            diam = (double(P.left_pupil) + double(P.right_pupil)) / 2;
        end
    otherwise
        error('effort_pupil_timeline: unknown EYE_TO_ANALYZE ''%s''.', which);
end
diam = diam(:);
end

function [has, t, v, sess, phase] = local_rebase_log(data, name, sessionNums, shiftSec, gripMat)
% Struct-of-arrays logs (effortLog, continuousEffort): t_task is seconds from that session's own
% taskStart. Add the session spacing so they sit on the common axis.
has = false; t = []; v = []; sess = []; phase = strings(0, 1);
if ~isfield(data, name) || ~isstruct(data.(name)), return; end
lg = data.(name);
if ~isfield(lg, 't_task') || ~isfield(lg, 'v') || isempty(lg.t_task), return; end
t = double(lg.t_task(:)); v = double(lg.v(:));
if isfield(lg, 'sessionNum') && numel(lg.sessionNum) == numel(t)
    sess = double(lg.sessionNum(:));
elseif numel(sessionNums) == 1
    sess = sessionNums * ones(size(t));
else
    error('%s: data.%s has no sessionNum (older merge). Re-run merge_sessions(paths).', gripMat, name);
end
for k = 1:numel(sessionNums)
    m = sess == sessionNums(k);
    t(m) = t(m) + (k - 1) * shiftSec;
end
keep = ismember(sess, sessionNums) & isfinite(t);
t = t(keep); v = v(keep); sess = sess(keep);
if isfield(lg, 'phase') && numel(lg.phase) == numel(keep)
    ph = lg.phase(:); phase = string(ph(keep));
end
has = ~isempty(t);
end
