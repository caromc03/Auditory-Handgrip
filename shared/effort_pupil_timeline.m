function L = effort_pupil_timeline(paths, session)
% effort_pupil_timeline  Load grip data, cleaned pupil and trigger alignment for one or both
% sessions, put EVERYTHING on one common time axis, choose the pupil signal per session and apply
% the pupil session rule.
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
% Pupil samples: EyeLink time is first moved onto the task clock, then re-based like everything
% else. The clock conversion is the linear fit saved by check_trigger_alignment
% (alignment.clockFit: task_s = taskRef_s + slope * (eye_s - eyeRef_s)), which removes the
% ~0.7 ms/min drift between the two computers. Alignment mats written by the old check script
% (no clockFit) fall back to the constant offset from the threshold-cross codes 61-66 (fallback
% effort-cue codes 51-56).
%
% Pupil signal (EYE_TO_ANALYZE below). eyecleaning_handgrip writes left_pupil, right_pupil and
% mean_pupil (two-eye average, NaN wherever either eye lost tracking) plus the lost_* / interp_*
% masks. 'auto' decides per session on trials, not on sample percentages: a trial is valid when
% its core window (CORE_WINDOW_SEC: analysis baseline start to sound-window end) has no lost
% sample and at most MAX_INTERP_FRAC of blink-interpolated samples; the two-eye mean is used
% unless it keeps fewer valid trials than the best single eye by more than BOTH_TOLERANCE, then
% that eye runs the whole session (one scale throughout: the two eyes read different arbitrary
% units, so switching mid-run would put a step in the trace). % The session rule then flags a session (sessions(k).excluded) when fewer than MIN_TRIAL_FRAC of its
% trials survive in either effort condition; the event trials are judged one by one by the trial
% rule, not as a group (MIN_EVENT_FRAC = []).
% Nothing is removed here: callers read the flag (analyze_pupil_handgrip drops the session in
% 'both' mode and labels it in single-session mode; group scripts skip it).
%
% Output L (column vectors unless noted):
%   .mode, .sessionNums, .SESSION_SHIFT_SEC
%   .data            the loaded grip struct (untouched)
%   .trials          data.trials with the time columns re-based, plus sessionNum, originalRow,
%                    analysisTrial (MAIN, success, one sound) and the core-window QC on the chosen
%                    signal: pupilCoreValid, pupilCoreLost, pupilCoreInterpFrac
%   .timeColumns     which columns were re-based
%   .pupilTime, .pupilDiam, .pupilSession   the chosen signal (NaN where lost)
%   .pupilLost, .pupilInterp                 logical masks of pupilDiam: tracking loss, blink-interpolated
%   .rules           the QC thresholds (eyeMode, bothTolerance, coreWindowSec, maxInterpFrac,
%                    minTrialFrac, minEventFrac, eventColumn), so every analysis applies the same ones
%   .hasEffort, .effortTime, .effortV, .effortSession          (data.effortLog, gate windows)
%   .hasContinuous, .ceTime, .ceV, .cePhase, .ceSession        (data.continuousEffort)
%   .lowThr, .highThr, .zeroOffset, .effortRecordingVersion   (data.calibration; units, see below)
%   .gripTime, .gripV    effortLog + continuousEffort together (eff units), for window tests only
% All effort values (effortV, ceV, gripV) are in eff units = max(0, raw - zeroOffset), the scale of
% lowThr / highThr, whatever the file version (v1 files are converted here).
%   .sessions(k)     sessionNum, taskStart, shift, offsetSec, offsetFamily, offsetCodes, clockFit
%                    ([] when the constant offset was used), nPupil, pupilCsv, triggerAlignMat,
%                    T (the alignment table), eyeUsed ('both' | 'left' | 'right'), eyeHow ('auto' |
%                    'set' | 'override'), eyeCounts (valid core-window trials for both / left / right),
%                    nCoreTrials, cond (per effort condition: nTrials, nValid, nEvents, nEventsValid),
%                    excluded, exclusionReason

if nargin < 2 || isempty(session), session = 'both'; end
session = lower(char(string(session)));

PRIMARY_OFFSET_CODES  = 61:66;   % THRESHOLD_CROSS = 60 + combo (main sessions send 62/63/65/66)
FALLBACK_OFFSET_CODES = 51:56;   % EFFORT_CUE      = 50 + combo
SESSION_SHIFT_SEC     = 1e6;     % spacing between sessions on the common axis (a session lasts < 2 h)

% ---- Pupil signal and QC rules (one place; analyze_pupil_handgrip reads them from L.rules) ----
EYE_TO_ANALYZE  = 'auto';        % 'auto' | 'both' | 'left' | 'right'; 'both' = mean_pupil (NaN wherever either eye is lost)
BOTH_TOLERANCE  = 0.05;          % 'auto': keep 'both' unless it loses more than this fraction of the trials the best single eye keeps
EYE_OVERRIDE    = {};            % manual per-session choice, beats 'auto': rows {sessionNum, eye}, e.g. {2, 'right'} or {1, 'both'; 2, 'right'}
CORE_WINDOW_SEC = [-0.3, 2.0];   % core trial window: cueOnset + (1) .. soundOnset + (2)
                                 % = analyze_pupil_handgrip's BASELINE_WINDOW_SEC(1) .. POST_SOUND_SEC, keep them equal
MAX_INTERP_FRAC = 0.30;          % trial dropped when more than this fraction of its window is blink-interpolated
MIN_TRIAL_FRAC  = 0.50;          % session excluded when fewer than this fraction of its trials survive in either effort condition
MIN_EVENT_FRAC  = [];           % ... or fewer than this fraction of its changepoint / oddball event trials, in either condition
EVENT_COLUMN    = 'hazardTrue';  % logical trials column marking the event trials ('' = no event rule)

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

% Trials the pupil analysis uses (same filter as analyze_pupil_handgrip, which reads this column)
if ~all(ismember({'cueOnset', 'soundOnset', 'effortType'}, vn))
    error('%s: data.trials needs cueOnset, soundOnset and effortType for the pupil trial rule.', gripMat);
end
trials.analysisTrial       = local_analysis_trials(trials);
trials.pupilCoreValid      = false(height(trials), 1);
trials.pupilCoreLost       = false(height(trials), 1);
trials.pupilCoreInterpFrac = nan(height(trials), 1);

%% Pupil: EyeLink ms -> task clock (linear fit, or constant offset) -> common axis (shift); eye choice; session rule
pupilTime = []; pupilDiam = []; pupilSession = []; pupilLost = false(0, 1); pupilInterp = false(0, 1);
sessions = struct('sessionNum', {}, 'taskStart', {}, 'shift', {}, 'offsetSec', {}, 'offsetFamily', {}, ...
                  'offsetCodes', {}, 'clockFit', {}, 'nPupil', {}, 'pupilCsv', {}, 'triggerAlignMat', {}, 'T', {}, ...
                  'eyeUsed', {}, 'eyeHow', {}, 'eyeCounts', {}, 'nCoreTrials', {}, 'cond', {}, 'excluded', {}, 'exclusionReason', {});
cand = {'both', 'left', 'right'};
for k = 1:K
    f  = files{k};
    St = load(f.triggerAlignMat, 'T', 'alignment');
    if ~isfield(St, 'T'), error('%s: no variable T (run check_trigger_alignment again).', f.triggerAlignMat); end
    T  = St.T;
    [offsetSec, family, codes] = local_offset(T, PRIMARY_OFFSET_CODES, FALLBACK_OFFSET_CODES);
    clockFit = [];
    if isfield(St, 'alignment') && isstruct(St.alignment) && isfield(St.alignment, 'clockFit') ...
            && isstruct(St.alignment.clockFit) && isfinite(St.alignment.clockFit.slope)
        clockFit = St.alignment.clockFit;
    elseif ~isfinite(offsetSec)
        error('Session %d: %s has neither a clock fit nor threshold-cross (61-66) / effort-cue (51-56) pairs; cannot align the pupil clock.', ...
            sessionNums(k), f.triggerAlignMat);
    end
    P     = readtable(f.pupilCsvClean);
    sig   = local_signals(P, f.pupilCsvClean);
    eye_s = double(P.time) / 1000;
    if ~isempty(clockFit)
        t = clockFit.taskRef_s + clockFit.slope * (eye_s - clockFit.eyeRef_s) + shift(k);
        clockStr = sprintf('linear clock fit, drift %+.1f ppm', (clockFit.slope - 1) * 1e6);
    else
        t = eye_s + offsetSec + shift(k);
        clockStr = sprintf('constant offset %+.6f s (%s, codes %s; old alignment mat, re-run check_trigger_alignment)', ...
            offsetSec, family, mat2str(codes(:)'));
    end
    keep = isfinite(t);
    tk   = t(keep);
    fprintf('effort_pupil_timeline: session %d | %s | %d pupil samples\n', sessionNums(k), clockStr, sum(keep));

    % --- core-window QC of every analysis trial of this session, for each candidate signal ---
    rows = find(trials.analysisTrial & sessOfRow == sessionNums(k));
    win  = [double(trials.cueOnset(rows)) + CORE_WINDOW_SEC(1), double(trials.soundOnset(rows)) + CORE_WINDOW_SEC(2)];
    lostM = cell(1, 3); interpM = cell(1, 3);
    for c = 1:3
        [lostM{c}, interpM{c}] = local_masks(sig, cand{c});
        lostM{c} = lostM{c}(keep); interpM{c} = interpM{c}(keep);
    end
    [isLost, frac, nSamp] = local_window_qc(tk, lostM, interpM, win);
    valid  = ~isLost & frac <= MAX_INTERP_FRAC & nSamp > 0;     % trials x candidates
    counts = sum(valid, 1);
    lostFrac = [mean(lostM{1}), mean(lostM{2}), mean(lostM{3})];

    % --- which signal runs this session ---
    [eyeUsed, eyeHow] = local_choose_eye(EYE_TO_ANALYZE, EYE_OVERRIDE, sessionNums(k), cand, counts, lostFrac, BOTH_TOLERANCE);
    c = find(strcmp(cand, eyeUsed), 1);
    diam = sig.(eyeUsed);
    trials.pupilCoreValid(rows)      = valid(:, c);
    trials.pupilCoreLost(rows)       = isLost(:, c);
    trials.pupilCoreInterpFrac(rows) = frac(:, c);

    % --- session rule on the chosen signal ---
    [excluded, reason, cond] = local_session_rule(trials, rows, valid(:, c), EVENT_COLUMN, MIN_TRIAL_FRAC, MIN_EVENT_FRAC);

    pupilTime    = [pupilTime;    tk];                                         %#ok<AGROW>
    pupilDiam    = [pupilDiam;    diam(keep)];                                 %#ok<AGROW>
    pupilSession = [pupilSession; sessionNums(k) * ones(sum(keep), 1)];        %#ok<AGROW>
    pupilLost    = [pupilLost;    lostM{c}];                                   %#ok<AGROW>
    pupilInterp  = [pupilInterp;  interpM{c}];                                 %#ok<AGROW>
    sessions(k).sessionNum      = sessionNums(k);
    sessions(k).taskStart       = taskStart(k);
    sessions(k).shift           = shift(k);
    sessions(k).offsetSec       = offsetSec;
    sessions(k).offsetFamily    = family;
    sessions(k).offsetCodes     = codes;
    sessions(k).clockFit        = clockFit;
    sessions(k).nPupil          = sum(keep);
    sessions(k).pupilCsv        = f.pupilCsvClean;
    sessions(k).triggerAlignMat = f.triggerAlignMat;
    sessions(k).T               = T;
    sessions(k).eyeUsed         = eyeUsed;
    sessions(k).eyeHow          = eyeHow;
    sessions(k).eyeCounts       = struct('both', counts(1), 'left', counts(2), 'right', counts(3));
    sessions(k).nCoreTrials     = numel(rows);
    sessions(k).cond            = cond;
    sessions(k).excluded        = excluded;
    sessions(k).exclusionReason = reason;

    fprintf('  pupil signal: %s (%s) | valid core-window trials: both %d/%d  left %d/%d  right %d/%d | lost samples: both %.1f%%  left %.1f%%  right %.1f%%\n', ...
        eyeUsed, eyeHow, counts(1), numel(rows), counts(2), numel(rows), counts(3), numel(rows), 100 * lostFrac);
    condStr = '';
    for e = 1:numel(cond)
        condStr = [condStr, sprintf('%s %d/%d valid', cond(e).label, cond(e).nValid, cond(e).nTrials)]; %#ok<AGROW>        
        if cond(e).hasEvents, condStr = [condStr, sprintf(' (events %d/%d)', cond(e).nEventsValid, cond(e).nEvents)]; end %#ok<AGROW>
        if e < numel(cond), condStr = [condStr, '  ']; end %#ok<AGROW>
    end
    if excluded
        fprintf('  %s | session EXCLUDED: %s\n', condStr, reason);
    else
        fprintf('  %s | session included\n', condStr);
    end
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
L.pupilLost         = pupilLost;
L.pupilInterp       = pupilInterp;
L.rules             = struct('eyeMode', EYE_TO_ANALYZE, 'bothTolerance', BOTH_TOLERANCE, 'coreWindowSec', CORE_WINDOW_SEC, ...
                             'maxInterpFrac', MAX_INTERP_FRAC, 'minTrialFrac', MIN_TRIAL_FRAC, 'minEventFrac', MIN_EVENT_FRAC, ...
                             'eventColumn', EVENT_COLUMN);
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

function sig = local_signals(P, csvName)
% The three candidate signals and their masks from the cleaned CSV (eyecleaning_handgrip).
vn = P.Properties.VariableNames;
sig.left  = double(P.left_pupil(:));
sig.right = double(P.right_pupil(:));
if ismember('mean_pupil', vn)
    sig.both = double(P.mean_pupil(:));
else
    sig.both = (sig.left + sig.right) / 2;
end
if all(ismember({'lost_left', 'lost_right', 'interp_left', 'interp_right'}, vn))
    sig.lostL   = logical(P.lost_left(:));
    sig.lostR   = logical(P.lost_right(:));
    sig.interpL = logical(P.interp_left(:));
    sig.interpR = logical(P.interp_right(:));
else
    warning('effort_pupil_timeline:oldCleaning', ...
        '%s was written by the old eyecleaning_handgrip (no lost_* / interp_* columns): loss = NaN samples, interpolation = is_blink. Re-run eyecleaning_handgrip.', csvName);
    sig.lostL = isnan(sig.left);
    sig.lostR = isnan(sig.right);
    if ismember('is_blink', vn), b = logical(P.is_blink(:)); else, b = false(size(sig.left)); end
    sig.interpL = b & ~sig.lostL;
    sig.interpR = b & ~sig.lostR;
end
end

function [lost, interpM] = local_masks(sig, eye)
switch eye
    case 'both',  lost = sig.lostL | sig.lostR; interpM = sig.interpL | sig.interpR;
    case 'left',  lost = sig.lostL;             interpM = sig.interpL;
    case 'right', lost = sig.lostR;             interpM = sig.interpR;
    otherwise,    error('effort_pupil_timeline: unknown eye ''%s''.', eye);
end
end

function [isLost, frac, n] = local_window_qc(t, lostM, interpM, win)
% Per trial window win(i, :) = [start end] on the axis of t: any lost sample, fraction of
% interpolated samples and sample count, for every candidate mask (columns).
nTr = size(win, 1); C = numel(lostM);
isLost = true(nTr, C); frac = nan(nTr, C); n = zeros(nTr, 1);
for i = 1:nTr
    if ~all(isfinite(win(i, :))) || win(i, 2) <= win(i, 1), continue; end
    m = t >= win(i, 1) & t <= win(i, 2);
    n(i) = nnz(m);
    if n(i) == 0, continue; end
    for c = 1:C
        isLost(i, c) = any(lostM{c}(m));
        frac(i, c)   = mean(interpM{c}(m));
    end
end
end

function [eyeUsed, how] = local_choose_eye(mode, override, sessionNum, cand, counts, lostFrac, tol)
% Which signal runs this session: manual override, a fixed setting, or 'auto' on valid-trial counts.
mode = lower(char(string(mode)));
if ~isempty(override)
    for r = 1:size(override, 1)
        if double(override{r, 1}) == sessionNum
            eyeUsed = lower(char(string(override{r, 2}))); how = 'override';
            if ~ismember(eyeUsed, cand), error('effort_pupil_timeline: EYE_OVERRIDE eye ''%s'' must be both, left or right.', eyeUsed); end
            return;
        end
    end
end
if ~strcmp(mode, 'auto')
    if ~ismember(mode, cand), error('effort_pupil_timeline: EYE_TO_ANALYZE must be auto, both, left or right. Got ''%s''.', mode); end
    eyeUsed = mode; how = 'set';
    return;
end
how = 'auto';
% best single eye: more valid trials; tie -> less tracking loss; tie -> left
if counts(2) > counts(3) || (counts(2) == counts(3) && lostFrac(2) <= lostFrac(3))
    best = 'left'; nBest = counts(2);
else
    best = 'right'; nBest = counts(3);
end
if nBest == 0 || counts(1) >= (1 - tol) * nBest
    eyeUsed = 'both';
else
    eyeUsed = best;
end
end

function [excluded, reason, cond] = local_session_rule(trials, rows, valid, eventCol, minTrialFrac, minEventFrac)
% Session rule on the chosen signal: per effort condition, enough valid trials and enough valid
% event trials (changepoint / oddball, column eventCol when it exists).
eff    = upper(string(trials.effortType(rows)));
names  = {'HIGH_EFFORT', 'LOW_EFFORT'};
labels = {'HIGH', 'LOW'};
hasEv  = ~isempty(eventCol) && ismember(eventCol, trials.Properties.VariableNames);
if hasEv, ev = double(trials.(eventCol)(rows)) == 1; else, ev = false(numel(rows), 1); end
valid  = logical(valid(:));
cond   = repmat(struct('label', '', 'nTrials', 0, 'nValid', 0, 'hasEvents', hasEv, 'nEvents', 0, 'nEventsValid', 0), 1, 2);
excluded = false; reasons = {};
for e = 1:2
    c = eff == names{e};
    cond(e).label        = labels{e};
    cond(e).nTrials      = sum(c);
    cond(e).nValid       = sum(c & valid);
    cond(e).nEvents      = sum(c & ev);
    cond(e).nEventsValid = sum(c & ev & valid);
    if cond(e).nTrials == 0
        excluded = true; reasons{end + 1} = sprintf('%s: no trials', labels{e}); %#ok<AGROW>
    elseif cond(e).nValid < minTrialFrac * cond(e).nTrials
        excluded = true;
        reasons{end + 1} = sprintf('%s: %d/%d trials valid (%.0f%% < %.0f%%)', labels{e}, cond(e).nValid, cond(e).nTrials, ...
            100 * cond(e).nValid / cond(e).nTrials, 100 * minTrialFrac); %#ok<AGROW>
    end
    if hasEv && ~isempty(minEventFrac) && cond(e).nEvents > 0 && cond(e).nEventsValid < minEventFrac * cond(e).nEvents        excluded = true;
        reasons{end + 1} = sprintf('%s: %d/%d event trials valid (%.0f%% < %.0f%%)', labels{e}, cond(e).nEventsValid, cond(e).nEvents, ...
            100 * cond(e).nEventsValid / cond(e).nEvents, 100 * minEventFrac); %#ok<AGROW>
    end
end
reason = strjoin(reasons, '; ');
end

function elig = local_analysis_trials(trials)
% MAIN-phase successful single-sound trials: the rows the pupil analysis uses.
vn = trials.Properties.VariableNames;
elig = true(height(trials), 1);
if ismember('phase', vn),         elig = elig & strcmpi(cellstr(string(trials.phase)), 'MAIN'); end
if ismember('success', vn),       elig = elig & double(trials.success) == 1; end
if ismember('soundPlayed', vn),   elig = elig & double(trials.soundPlayed) == 1; end
if ismember('nSoundsPlayed', vn), elig = elig & double(trials.nSoundsPlayed) <= 1; end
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
