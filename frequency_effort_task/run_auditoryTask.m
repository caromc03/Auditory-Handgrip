function [data] = run_auditoryTask(paths, prefs)
% run_auditoryTask
% -------------------------------------------------------------------------
% Pitch (frequency) + effort task: the pianist-duet version of the merged auditory + effort task.
% Each trial: fixation, effort cue, squeeze to threshold (the partner's note plays at the threshold
% cross), hold, release, fixation, find the note on the keyboard (REPRODUCE), optional feedback,
% predict the next note (PREDICT). EyeLink, BIOPAC handgrip, parallel-port triggers (codes and the
% LOCALIZATION_* / PREDICTION_* labels), timing and saving are those of the localization task.
%
% Master call structure:
%   paths = auditory_paths(whichComp, subjectID, sessionNum);
%   prefs = auditoryTaskprefs(paths);
%   data = run_auditoryTask(paths, prefs);
%
% Runs, in this order (see master_script):
%   sessionNum 0 = TRAINING run: handgrip calibration, instructions, practice blocks (reproduce only;
%                  the last prefs.training.nPredictTrialsLastBlock trials of block 2 also predict).
%                  master_script then shows the explainer simulation_auditoryTask.
%   sessionNum 1 and 2 = one main block each: calibration loaded from the training file,
%                  short reminder of this block's style, the block. The keyboard plays from LOW to
%                  HIGH before every subblock (practice and main).
%
% For handgrip on the lab machine, recommended startup is:
%   SetupBiopac(1,20);
%   StartAcquisitionNoDaemon();
% -------------------------------------------------------------------------

AssertOpenGL;
KbName('UnifyKeyNames');
abortKey = KbName(prefs.task.abortKeyName);

if ~exist(paths.subject.results.dir, 'dir')
    mkdir(paths.subject.results.dir);
end

if ~isempty(paths.mainDir) && exist(paths.mainDir, 'dir')
    cd(paths.mainDir);
end

logFile = paths.subject.results.logFile;
try
    diary(logFile);
    diary on;
catch
end
fprintf('=== PITCH (FREQUENCY) EFFORT TASK ===\n');
fprintf('Subject: %s\n', prefs.subjectID);
fprintf('Log: %s\n\n', logFile);

commandwindow;
a = clock;
rng(round(a(6) * 10000), 'twister');
ListenChar(2);

window = [];
devices = struct();
ioObj = [];
textures = struct('squeezeLow', [], 'squeezeHigh', [], 'rest', [], 'effortCueLow', [], 'effortCueHigh', []);

% Main data container
triggerTemplate = table('Size', [0 3], 'VariableTypes', {'double','double','string'}, ...
    'VariableNames', {'timestamp','code','label'});

data = struct();
data.paths = paths;
data.prefs = prefs;
data.sessionFile = paths.subject.results.sessionFile;
data.logFile = logFile;
data.startDateTime = datetime('now');
data.taskStart = NaN;
data.taskEnd = NaN;
data.schedule = mergedTask_buildSchedule(prefs);
data.calibration = struct();
data.triggerLog = triggerTemplate;
data.trials = table();
data.effortLog = struct('t_trial', [], 't_task', [], 'v', [], 'effortBlock', [], 'subblock', [], ...
    'soundTrial', [], 'attempt', [], 'effortType', {{}}, 'subblockType', {{}}, 'phase', {{}});
data.continuousEffort = struct('t_task', [], 'v', [], 'phase', {{}});
% Effort units convention. 'eff' = zero-offset-subtracted: max(0, raw - calibration.zeroOffset).
% As of v2, data.effortLog.v AND every data.continuousEffort phase use this same
% scale, matching the calibrated thresholds (calibration.lowThr/highThr).
% v1 data (<= June 2026) stored RAW voltage in the non-gate continuousEffort
% phases (fixation/effort_cue/release/failure_screen/post_sound/iti); only the
% 'gate' phase and effortLog were zero-offset subtracted.
data.effortUnits = 'eff';
data.effortRecordingVersion = 2;
data.notes = struct();
data.notes.trainingFirst = prefs.training.enable;
data.cleanup = struct();
data.aborted = false;
data.abortDateTime = NaT;
data.subblockSequences = struct('spec', {}, 'sequence', {});
% Points per subblock (mergedTask_computeScore), shown to the subject on the score / break screen
% after every subblock and saved here so the analysis reads exactly what the subject saw.
data.scores = struct('globalSubblockIndex', {}, 'phase', {}, 'effortSubblockIndex', {}, 'subblockType', {}, ...
    'dominantEffortType', {}, 'nRep', {}, 'nPred', {}, 'rawRep', {}, 'rawPred', {}, 'chanceRaw', {}, 'sigmaSemi', {}, ...
    'scoreRep', {}, 'scorePred', {}, 'runScoreRep', {}, 'runScorePred', {}, 'screenStart', {}, 'screenEnd', {}, 'screenSec', {});
% Pitch space actually used (keys, semitones, Hz), saved with the data so the analysis needs no prefs lookup.
data.pitch = prefs.pitch;

try
    %% Open window and init devices
    if isfield(prefs, 'task') && isfield(prefs.task, 'skipSyncTests')
        Screen('Preference', 'SkipSyncTests', double(logical(prefs.task.skipSyncTests)));
        fprintf('Screen SkipSyncTests = %d\n', double(logical(prefs.task.skipSyncTests)));
    end
    window = mergedTask_openWindow(prefs);
    [devices, prefs, ioObj] = mergedTask_initDevices(paths, prefs, window);
    data.prefs = prefs;

    % The only pictures: the two full-screen effort-cue images (mergedTask_showEffortCue).
    if isfield(prefs.images, 'effortCueLow') && exist(prefs.images.effortCueLow, 'file') == 2
        textures.effortCueLow = Screen('MakeTexture', window.onScreen, local_load_image(prefs.images.effortCueLow));
    end
    if isfield(prefs.images, 'effortCueHigh') && exist(prefs.images.effortCueHigh, 'file') == 2
        textures.effortCueHigh = Screen('MakeTexture', window.onScreen, local_load_image(prefs.images.effortCueHigh));
    end

    data.taskStart = GetSecs();

    %% Calibration (training run) or silent load from the training file (sessions 1 and 2)
    if local_is_training(prefs)
        data.calibration = mergedTask_runCalibration(window, devices, prefs, abortKey);
    else
        calFile = paths.subject.calibrationFile;
        if exist(calFile, 'file') ~= 2
            error(['Training data file not found; cannot load the handgrip calibration.\nExpected: %s\n' ...
                   'Run the training session first (sessionNum = 0 in master_script).'], calFile);
        end
        ST = load(calFile, 'data');
        if ~isfield(ST, 'data') || ~isfield(ST.data, 'calibration') || isempty(fieldnames(ST.data.calibration))
            error('No calibration struct found in the training file: %s', calFile);
        end
        data.calibration = ST.data.calibration;
        fprintf('Session %d: calibration loaded from the training run (lowThr=%.4fV, highThr=%.4fV).\n', ...
            local_pref(prefs, 'sessionNum', 1), data.calibration.lowThr, data.calibration.highThr);
    end
    mergedTask_saveSession(data, prefs);

    % Single source of truth for the effort zero-offset used by ALL continuous
    % effort sampling (fixation/effort_cue/failure_screen/post_sound/iti). The
    % gate trace and release trace use the same value internally, so every
    % recorded effort sample is in consistent eff units = max(0, raw - zeroOffset).
    effortZeroOffset = local_zero_offset(data.calibration);

    %% Optional baseline fixation before training / main task
    if prefs.task.baseline
        Screen('FillRect', window.onScreen, prefs.bgColor);
        mergedTask_drawFixation(window, window.centerX, window.centerY, prefs.task.fixationSize, prefs.txtColor);
        Screen('Flip', window.onScreen);
        mergedTask_waitOrAbort(prefs.task.baselineTime, abortKey);
    end

    %% Instructions (training run only; sessions 1 and 2 go straight to the pre-MAIN sweep + reminder)
    if local_is_training(prefs)
        mergedTask_showIntro(window, prefs, abortKey, textures);
    end

    %% Run schedule
    currentMainBlockType = '';
    currentMainBlockIndex = NaN;
    globalAttemptIndex = 0;
    globalPlayedSoundIndex = 0;

    for schedIdx = 1:numel(data.schedule)
        spec = data.schedule(schedIdx);

        % Training-specific start marker
        if strcmpi(spec.phase, 'TRAINING')
            trRow = mergedTask_sendTrigger(ioObj, devices, prefs, mergedTask_eventCode(prefs, 'TRAINING_START', spec.effortType, spec.subblockType), 'TRAINING_START');
            data.triggerLog = [data.triggerLog; trRow]; 
            mergedTask_showBanner(window, prefs, sprintf('Practice block %d', spec.effortSubblockIndex), sprintf('%d sound trials', spec.nSoundTrials), prefs.instructions.trainingBannerSec, abortKey);
        end

        % Main auditory-block start / end markers
        if strcmpi(spec.phase, 'MAIN')
            if isempty(currentMainBlockType) || ~strcmpi(currentMainBlockType, spec.mainBlockType)
                if ~isempty(currentMainBlockType)
                    endCode = mergedTask_eventCode(prefs, 'MAIN_BLOCK_END', '', currentMainBlockType);
                    data.triggerLog = [data.triggerLog; mergedTask_sendTrigger(ioObj, devices, prefs, endCode, sprintf('MAIN_BLOCK_END_%s', currentMainBlockType))]; %#ok<AGROW>
                end
                % Short reminder of THIS block's style only (prefs.simulationBlock = 1).
                % It runs BEFORE the MAIN_BLOCK_START trigger, so it lies outside the block in the
                % EEG / pupil record; its start and end are logged (see local_run_block_reminder).
                if local_pref(prefs, 'simulationBlock', 0)
                    data = local_log_marker(data, devices, prefs, sprintf('SIM_REMINDER_START_%s', upper(spec.mainBlockType)));
                    data = local_run_block_reminder(data, window, devices, prefs, spec.mainBlockType, abortKey);
                end
                currentMainBlockIndex = spec.mainBlockIndex;
                currentMainBlockType  = spec.mainBlockType;   % FIX: was never reassigned, so the 2nd effort subblock
                                                              % re-entered this branch (duplicate MAIN_BLOCK_START +
                                                              % sweep + banner) and the final MAIN_BLOCK_END never fired.
                startCode = mergedTask_eventCode(prefs, 'MAIN_BLOCK_START', '', spec.mainBlockType);
                data.triggerLog = [data.triggerLog; mergedTask_sendTrigger(ioObj, devices, prefs, startCode, sprintf('MAIN_BLOCK_START_%s', spec.mainBlockType))]; %#ok<AGROW>
                mergedTask_showBanner(window, prefs, sprintf('%s BLOCK', strrep(spec.mainBlockType, '_', ' ')), 'Get ready for the next block.', prefs.instructions.effortBannerSec, abortKey);
            end
        end

        % The keyboard plays from LOW to HIGH before every subblock (practice and main), after the
        % break and before the SUBBLOCK_START trigger, so it lies outside the subblock in the EEG /
        % pupil record; logged as SCALE_START/END_<subblock> (log-only rows, code = NaN).
        data = local_log_marker(data, devices, prefs, sprintf('SCALE_START_%d', schedIdx));
        mergedTask_playScale(window, devices, prefs, abortKey);
        data = local_log_marker(data, devices, prefs, sprintf('SCALE_END_%d', schedIdx));

        % Subblock start
        subStartCode = mergedTask_eventCode(prefs, 'SUBBLOCK_START', spec.effortType, spec.subblockType);
        data.triggerLog = [data.triggerLog; mergedTask_sendTrigger(ioObj, devices, prefs, subStartCode, sprintf('SUBBLOCK_START_%s_%s', spec.effortType, spec.subblockType))]; %#ok<AGROW>
        if strcmpi(spec.phase, 'MAIN')
            mergedTask_showBanner(window, prefs, sprintf('Subblock %d', spec.effortSubblockIndex), sprintf('%d sound trials', spec.nSoundTrials), prefs.instructions.subblockBannerSec, abortKey);
        end

        % Pre-generate the note sequence for this subblock (key indices; see mergedTask_generateSequence).
        seq = mergedTask_generateSequence(spec.subblockType, spec.nSoundTrials, prefs, spec.fixedKeyIdxList);
        data.subblockSequences(schedIdx).spec = spec;
        data.subblockSequences(schedIdx).sequence = seq;
        feedbackMask = local_make_feedback_mask(spec, prefs, seq);
        data.subblockSequences(schedIdx).feedbackMask = feedbackMask;
        deliveredCount = 0;
        attemptWithinSubblock = 0;
        attemptForCurrentSound = 0;
        predictionNoticeShown = false;

        while deliveredCount < spec.nSoundTrials
            globalAttemptIndex = globalAttemptIndex + 1;
            attemptWithinSubblock = attemptWithinSubblock + 1;
            attemptForCurrentSound = attemptForCurrentSound + 1;
            plannedSoundTrialIndex = deliveredCount + 1;
            plannedKeyIdx = seq.soundKeyIdx(plannedSoundTrialIndex);
            predPlanned = local_prediction_planned(spec, plannedSoundTrialIndex);

            % Practice run: one notice before the first trial that also asks for a prediction.
            if strcmpi(spec.phase, 'TRAINING') && predPlanned && ~predictionNoticeShown
                data = local_log_marker(data, devices, prefs, sprintf('PREDICTION_NOTICE_%d', schedIdx));
                local_notice_screen(window, prefs, prefs.instructions.predictionPracticeTitle, prefs.instructions.predictionPracticeText, abortKey);
                predictionNoticeShown = true;
            end
            % Per-trial effort type from the mixed sequence
            trialEffortType = spec.effortSequence{plannedSoundTrialIndex};
            trialSpec = spec;
            trialSpec.effortType = trialEffortType;
            trialStart = GetSecs();

            % Trial context for trigger coding and labels.
            context = struct();
            context.phase = spec.phase;
            context.effortType = spec.effortType;
            context.trialEffortType = trialEffortType;
            context.subblockType = spec.subblockType;
            context.mainBlockType = spec.mainBlockType;
            context.mainBlockIndex = spec.mainBlockIndex;
            context.effortSubblockIndex = spec.effortSubblockIndex;
            context.effortBlockIndex = spec.effortBlockIndex;
            context.subblockIndexInEffort = spec.subblockIndexInEffort;
            context.globalSubblockIndex = schedIdx;
            context.soundTrialIndex = plannedSoundTrialIndex;
            context.attemptIndex = attemptWithinSubblock;

            % Fixation before the effort cue.
            % This is the pupil baseline for the EFFORT response, so its background is matched
            % to the squeeze screen's mean luminance (not black) to keep that baseline correction
            % free of a light reflex.
            Screen('FillRect', window.onScreen, local_pref(prefs.task, 'preCueBaselineBgColor', prefs.bgColor));
            mergedTask_drawFixation(window, window.centerX, window.centerY, prefs.task.fixationSize, prefs.txtColor);
            Screen('Flip', window.onScreen);
            [ce_t, ce_v] = mergedTask_waitAndSampleEffort(local_pref(prefs.task, 'preTrialFixationSec', prefs.task.fixationDur), abortKey, prefs, effortZeroOffset);
            data = local_append_continuous(data, ce_t, ce_v, 'fixation');

            % Dedicated effort cue screen and trigger
            cueFlipTime = mergedTask_showEffortCue(window, prefs, textures, trialEffortType, context, abortKey);
            cueCode = mergedTask_eventCode(prefs, 'EFFORT_CUE', trialEffortType, spec.subblockType);
            cueLabel = sprintf('EFFORT_CUE_%s_%s', upper(trialEffortType), upper(spec.subblockType));
            cueRow = mergedTask_sendTrigger(ioObj, devices, prefs, cueCode, cueLabel);
            data.triggerLog = [data.triggerLog; cueRow];
            context.cueOnset = cueRow.timestamp;
            context.cueFlipTime = cueFlipTime;
            [ce_t, ce_v] = mergedTask_waitAndSampleEffort(prefs.effortCueDisplaySec, abortKey, prefs, effortZeroOffset);
            data = local_append_continuous(data, ce_t, ce_v, 'effort_cue');

            % Effort gating — sound is played inside gate at threshold cross
            gate = mergedTask_runEffortGate(window, ioObj, devices, prefs, data.calibration, trialSpec, context, abortKey, plannedKeyIdx);
            if ~isempty(gate.triggerRows)
                data.triggerLog = [data.triggerLog; gate.triggerRows]; 
            end
            if ~isempty(gate.trace) && isfield(gate.trace, 't_trial') && ~isempty(gate.trace.t_trial)
                n = numel(gate.trace.t_trial);
                t0task = gate.trace.t_abs0 - data.taskStart;
                data.effortLog.t_trial = [data.effortLog.t_trial; gate.trace.t_trial(:)];
                data.effortLog.t_task = [data.effortLog.t_task; gate.trace.t_trial(:) + t0task];
                data.effortLog.v = [data.effortLog.v; gate.trace.v(:)];
                data.effortLog.effortBlock = [data.effortLog.effortBlock; repmat(spec.mainBlockIndex, n, 1)];
                data.effortLog.subblock = [data.effortLog.subblock; repmat(spec.effortSubblockIndex, n, 1)];
                data.effortLog.soundTrial = [data.effortLog.soundTrial; repmat(plannedSoundTrialIndex, n, 1)];
                data.effortLog.attempt = [data.effortLog.attempt; repmat(attemptWithinSubblock, n, 1)];
                data.effortLog.effortType = [data.effortLog.effortType; repmat({trialEffortType}, n, 1)];
                data.effortLog.subblockType = [data.effortLog.subblockType; repmat({spec.subblockType}, n, 1)];
                data.effortLog.phase = [data.effortLog.phase; repmat({spec.phase}, n, 1)];
            end

            % Copy gate trace and release screen samples into continuousEffort
            if ~isempty(gate.trace) && isfield(gate.trace, 't_trial') && ~isempty(gate.trace.t_trial)
                t_abs_gate = gate.trace.t_trial(:) + gate.trace.t_abs0;
                data = local_append_continuous(data, t_abs_gate, gate.trace.v(:), 'gate');
            end
            if isfield(gate, 'releaseTrace') && ~isempty(gate.releaseTrace.t_abs)
                data = local_append_continuous(data, gate.releaseTrace.t_abs(:), gate.releaseTrace.v(:), 'release');
            end

            feedbackPlanned = false;
            if plannedSoundTrialIndex <= numel(feedbackMask)
                feedbackPlanned = logical(feedbackMask(plannedSoundTrialIndex));
            end
            feedbackEnabledInSubblock = any(feedbackMask);

            % Build trial row with defaults
            trialRow = struct();
            trialRow.phase = string(spec.phase);
            trialRow.mainBlockIndex = spec.mainBlockIndex;
            trialRow.mainBlockType = string(spec.mainBlockType);
            trialRow.effortSubblockIndex = spec.effortSubblockIndex;
            trialRow.effortBlockIndex = spec.mainBlockIndex;  % legacy compatibility field
            trialRow.subblockIndexInEffort = spec.effortSubblockIndex; % legacy compatibility field
            trialRow.globalSubblockIndex = schedIdx;
            trialRow.effortType = string(trialEffortType);         % per-trial actual effort
            trialRow.dominantEffortType = string(spec.effortType); % subblock dominant effort
            trialRow.subblockType = string(spec.subblockType);
            trialRow.subblockLabel = string(spec.label);
            trialRow.doFeedback = logical(feedbackPlanned);
            trialRow.feedbackEnabledInSubblock = logical(feedbackEnabledInSubblock);
            trialRow.feedbackPlanned = logical(feedbackPlanned);
            trialRow.feedbackShown = false;
            trialRow.predictionEnabledInSubblock = logical(spec.doPrediction);
            trialRow.predictionPlanned = logical(predPlanned);  % this trial's slot asks for a prediction (schedule mask; the last trial of a subblock never does)
            trialRow.doPrediction = false; % actual trial-level prediction ask flag; set below after we know whether this is the last sound
            trialRow.globalAttemptIndex = globalAttemptIndex;
            trialRow.globalPlayedSoundIndex = globalPlayedSoundIndex;
            trialRow.plannedSoundTrialIndex = plannedSoundTrialIndex;
            trialRow.attemptIndexWithinSubblock = attemptWithinSubblock;
            trialRow.attemptIndexForCurrentSound = attemptForCurrentSound;
            trialRow.success = false;
            trialRow.soundPlayed = false;
            trialRow.nSoundsPlayed = gate.nSoundsPlayed;
            trialRow.failureReason = string(gate.failureReason);
            trialRow.thresholdRequired = local_threshold_required(trialSpec, data.calibration);
            trialRow.cueOnset = gate.cueOnset;
            trialRow.cueFlipTime = cueFlipTime;
            trialRow.thresholdOnset = gate.thresholdOnset;
            trialRow.gateEnd = gate.gateEnd;
            trialRow.soundOnset = NaN;
            trialRow.reportWindowOnset = NaN;      % first flip of the REPRODUCE keyboard (trigger LOCALIZATION_ONSET)
            trialRow.reportClickTime = NaN;        % CONFIRM click of the reproduction (trigger LOCALIZATION_CLICK)
            trialRow.predictionWindowOnset = NaN;  % first flip of the PREDICT keyboard (trigger PREDICTION_ONSET)
            trialRow.predictionClickTime = NaN;    % CONFIRM click of the prediction (trigger PREDICTION_CLICK)
            trialRow.trialStart = trialStart;
            trialRow.trialEnd = NaN;
            % The note. keyIdx = integer key 1..nKeys of the response keyboard, semi = semitone coordinate
            % (0 = 220 Hz, presented notes 0..24), Hz. Planned = from the sequence; played = what the bank played.
            trialRow.soundKeyIdx = plannedKeyIdx;
            trialRow.soundSemi = seq.soundSemi(plannedSoundTrialIndex);
            trialRow.soundHz = seq.soundHz(plannedSoundTrialIndex);
            trialRow.playedKeyIdx = NaN;
            trialRow.soundLabel = string(missing);
            trialRow.latentMeanSemi = seq.latentMeanSemi(plannedSoundTrialIndex);   % hidden passage centre (oddball trial: unchanged, the stray is only in soundSemi)
            trialRow.latentMeanKeyIdx = seq.latentMeanKeyIdx(plannedSoundTrialIndex);
            trialRow.hazardTrue = seq.hazardTrue(plannedSoundTrialIndex);
            trialRow.isChangePoint = seq.isChangePoint(plannedSoundTrialIndex);
            trialRow.isOddball = seq.isOddball(plannedSoundTrialIndex);
            trialRow.modelTrialType = seq.trialType(plannedSoundTrialIndex);
            % Reproduction. perceptualErrorSemi = report - note (POSITIVE = answered higher).
            trialRow.perceptualReportKeyIdx = NaN;
            trialRow.perceptualReportSemi = NaN;
            trialRow.perceptualErrorSemi = NaN;
            trialRow.perceptualAbsErrorSemi = NaN;
            trialRow.correct = false;              % within prefs.fdbk.semiThresh semitones
            trialRow.reportRT = NaN;               % CONFIRM click minus keyboard onset (s)
            trialRow.reportFirstKeyTime = NaN;     % first key click (GetSecs)
            trialRow.reportFirstKeyIdx = NaN;
            trialRow.nKeysPlayedReport = NaN;
            trialRow.keysPlayedReport = string(missing);   % key indices clicked, in order, as text (mat2str)
            trialRow.reportStartKeyIdx = NaN;      % key column where the pointer started (random per trial)
            % Prediction. predictionErrorSemi = prediction - next note (same reference as the perceptual error).
            trialRow.predictionAsked = false;
            trialRow.predictionMade = false;
            trialRow.predictedNextKeyIdx = NaN;
            trialRow.predictedNextSemi = NaN;
            trialRow.predictionTargetKeyIdx = NaN;
            trialRow.predictionTargetSemi = NaN;
            trialRow.predictionErrorSemi = NaN;
            trialRow.predictionAbsErrorSemi = NaN;
            trialRow.predictionRT = NaN;
            trialRow.predictionFirstKeyTime = NaN;
            trialRow.predictionFirstKeyIdx = NaN;
            trialRow.nKeysPlayedPrediction = NaN;
            trialRow.keysPlayedPrediction = string(missing);
            trialRow.predictionStartKeyIdx = NaN;
            trialRow.pointsReport = NaN;           % raw points in [0, 1] for this report (mergedTask_computeScore)
            trialRow.pointsPrediction = NaN;
            trialRow.meanEffort = gate.meanEffort;
            trialRow.peakEffort = gate.peakEffort;
            trialRow.useHandgrip = logical(prefs.useHandgrip);
            trialRow.simulatedEffort = logical(~prefs.useHandgrip);
            trialRow.timestamp = datetime('now');

            if ~gate.success
                Screen('FillRect', window.onScreen, prefs.bgColor);
                DrawFormattedText(window.onScreen, prefs.thresholdNotReachedText, 'center', 'center', prefs.txtColor);
                Screen('Flip', window.onScreen);
                [ce_t, ce_v] = mergedTask_waitAndSampleEffort(prefs.thresholdNotReachedSec, abortKey, prefs, effortZeroOffset);
                data = local_append_continuous(data, ce_t, ce_v, 'failure_screen');
                trialRow.trialEnd = GetSecs();
                data.trials = [data.trials; struct2table(trialRow)]; 
                continue;
            end

            % The note was played inside the gate at the threshold cross; retrieve values
            soundOnset   = gate.soundOnset;
            soundLabel   = gate.soundLabel;
            playedKeyIdx = gate.resolvedKeyIdx;
            % SOUND_ONSET trigger already logged inside gate via gate.triggerRows

            % Post-note fixation window (before the keyboard appears).
            % This is the pupil baseline for BOTH reports, so its background matches the
            % keyboard screens' mean luminance (not black), keeping baseline correction free
            % of a light reflex at keyboard onset.
            Screen('FillRect', window.onScreen, local_pref(prefs.task, 'baselineBgColor', prefs.bgColor));
            mergedTask_drawFixation(window, window.centerX, window.centerY, prefs.task.fixationSize, prefs.txtColor);
            Screen('Flip', window.onScreen);
            [ce_t, ce_v] = mergedTask_waitAndSampleEffort(local_pref(prefs.task, 'postSoundFixationSec', 0.5), abortKey, prefs, effortZeroOffset);
            data = local_append_continuous(data, ce_t, ce_v, 'post_sound');

            % Reproduction: keyboard onset + CONFIRM click. The trigger codes and labels keep their
            % LOCALIZATION_* names so the EEG / pupil pipelines are unchanged.
            trialLabel = sprintf('Trial %d of %d', plannedSoundTrialIndex, spec.nSoundTrials);
            locOnCode = mergedTask_eventCode(prefs, 'LOCALIZATION_ONSET', trialEffortType, spec.subblockType);
            locOnRow = mergedTask_sendTrigger(ioObj, devices, prefs, locOnCode, sprintf('LOCALIZATION_ONSET_%s_%s', upper(trialEffortType), upper(spec.subblockType)));
            data.triggerLog = [data.triggerLog; locOnRow];
            repResp = mergedTask_collectKeyResponse(window, devices, prefs, 'REPRODUCE', trialSpec, trialLabel, abortKey);
            locCode = mergedTask_eventCode(prefs, 'LOCALIZATION_CLICK', trialEffortType, spec.subblockType);
            locRow = mergedTask_sendTrigger(ioObj, devices, prefs, locCode, sprintf('LOCALIZATION_CLICK_%s_%s', upper(trialEffortType), upper(spec.subblockType)));
            locRow.timestamp = repResp.clickTime;
            data.triggerLog = [data.triggerLog; locRow]; 

            feedbackSpec = spec;
            feedbackSpec.doFeedback = logical(feedbackPlanned);
            [correctFlag, perceptualErr] = mergedTask_showKeyFeedback(window, devices, prefs, feedbackSpec, playedKeyIdx, repResp.keyIdx, abortKey);

            % Prediction response on the planned trials, never for the final note of the subblock.
            predAsked = logical(predPlanned && plannedSoundTrialIndex < spec.nSoundTrials);
            predResp = [];
            predClickTime = NaN;
            predTargetKeyIdx = NaN;
            predTargetSemi = NaN;
            predErr = NaN;
            predAbsErr = NaN;
            predOnsetTime = NaN;
            if predAsked
                predOnCode = mergedTask_eventCode(prefs, 'PREDICTION_ONSET', trialEffortType, spec.subblockType);
                predOnRow = mergedTask_sendTrigger(ioObj, devices, prefs, predOnCode, sprintf('PREDICTION_ONSET_%s_%s', upper(trialEffortType), upper(spec.subblockType)));
                data.triggerLog = [data.triggerLog; predOnRow];
                predOnsetTime = predOnRow.timestamp;
                predResp = mergedTask_collectKeyResponse(window, devices, prefs, 'PREDICT', trialSpec, trialLabel, abortKey);
                predCode = mergedTask_eventCode(prefs, 'PREDICTION_CLICK', trialEffortType, spec.subblockType);
                predRow = mergedTask_sendTrigger(ioObj, devices, prefs, predCode, sprintf('PREDICTION_CLICK_%s_%s', upper(trialEffortType), upper(spec.subblockType)));
                predRow.timestamp = predResp.clickTime;
                data.triggerLog = [data.triggerLog; predRow]; 
                predClickTime = predResp.clickTime;
                predTargetKeyIdx = seq.soundKeyIdx(plannedSoundTrialIndex + 1);
                predTargetSemi = seq.soundSemi(plannedSoundTrialIndex + 1);
                predErr = predResp.semi - predTargetSemi;          % prediction - next note
                predAbsErr = abs(predErr);
            end

            deliveredCount = deliveredCount + 1;
            globalPlayedSoundIndex = globalPlayedSoundIndex + 1;

            trialRow.globalPlayedSoundIndex = globalPlayedSoundIndex;
            trialRow.success = true;
            trialRow.soundPlayed = true;
            trialRow.nSoundsPlayed = gate.nSoundsPlayed;
            trialRow.failureReason = string("");
            trialRow.soundOnset = soundOnset;
            trialRow.playedKeyIdx = playedKeyIdx;
            trialRow.soundLabel = string(soundLabel);
            trialRow.reportWindowOnset = repResp.windowOnset;
            trialRow.reportClickTime = repResp.clickTime;
            trialRow.predictionWindowOnset = predOnsetTime;
            trialRow.predictionClickTime = predClickTime;
            trialRow.perceptualReportKeyIdx = repResp.keyIdx;
            trialRow.perceptualReportSemi = repResp.semi;
            trialRow.perceptualErrorSemi = perceptualErr;
            trialRow.perceptualAbsErrorSemi = abs(perceptualErr);
            trialRow.correct = logical(correctFlag);
            trialRow.reportRT = repResp.rt;
            trialRow.reportFirstKeyTime = repResp.firstKeyTime;
            trialRow.reportFirstKeyIdx = repResp.firstKeyIdx;
            trialRow.nKeysPlayedReport = repResp.nKeysPlayed;
            trialRow.keysPlayedReport = string(mat2str(repResp.keysPlayed));
            trialRow.reportStartKeyIdx = repResp.startKeyIdx;
            trialRow.feedbackShown = logical(feedbackPlanned);
            trialRow.doPrediction = logical(predAsked);
            trialRow.predictionAsked = logical(predAsked);
            trialRow.predictionMade = logical(predAsked && isstruct(predResp) && isfinite(predResp.keyIdx));
            if predAsked
                trialRow.predictedNextKeyIdx = predResp.keyIdx;
                trialRow.predictedNextSemi = predResp.semi;
                trialRow.predictionRT = predResp.rt;
                trialRow.predictionFirstKeyTime = predResp.firstKeyTime;
                trialRow.predictionFirstKeyIdx = predResp.firstKeyIdx;
                trialRow.nKeysPlayedPrediction = predResp.nKeysPlayed;
                trialRow.keysPlayedPrediction = string(mat2str(predResp.keysPlayed));
                trialRow.predictionStartKeyIdx = predResp.startKeyIdx;
            end
            trialRow.predictionTargetKeyIdx = predTargetKeyIdx;
            trialRow.predictionTargetSemi = predTargetSemi;
            trialRow.predictionErrorSemi = predErr;
            trialRow.predictionAbsErrorSemi = predAbsErr;
            pts = mergedTask_computeScore(prefs, abs(perceptualErr), predAbsErr);
            trialRow.pointsReport = pts.pointsRep;
            trialRow.pointsPrediction = pts.pointsPred;
            trialRow.trialEnd = GetSecs();
            data.trials = [data.trials; struct2table(trialRow)];

            % Keep a minimum sound-to-sound interval for physiology alignment.
            if (deliveredCount < spec.nSoundTrials) || (schedIdx < numel(data.schedule))
                while (GetSecs() - soundOnset) < prefs.minITIsec
                    [ce_t, ce_v] = mergedTask_waitAndSampleEffort(0.001, abortKey, prefs, effortZeroOffset);
                    data = local_append_continuous(data, ce_t, ce_v, 'iti');
                end
            end

            % Reset per-sound attempt counter after a delivered sound.
            attemptForCurrentSound = 0;
        end

        % Subblock end marker
        subEndCode = mergedTask_eventCode(prefs, 'SUBBLOCK_END', spec.effortType, spec.subblockType);
        data.triggerLog = [data.triggerLog; mergedTask_sendTrigger(ioObj, devices, prefs, subEndCode, sprintf('SUBBLOCK_END_%s_%s', spec.effortType, spec.subblockType))]; %#ok<AGROW>

        % Training-specific end marker
        if strcmpi(spec.phase, 'TRAINING')
            data.triggerLog = [data.triggerLog; mergedTask_sendTrigger(ioObj, devices, prefs, mergedTask_eventCode(prefs, 'TRAINING_END', spec.effortType, spec.subblockType), 'TRAINING_END')]; %#ok<AGROW>
        end

        % Last subblock of the run: close the main block HERE, so MAIN_BLOCK_END marks the end of the
        % trials and not the end of the score screen that follows it.
        isLastSubblock = (schedIdx == numel(data.schedule));
        if isLastSubblock && ~isempty(currentMainBlockType)
            endCode = mergedTask_eventCode(prefs, 'MAIN_BLOCK_END', '', currentMainBlockType);
            data.triggerLog = [data.triggerLog; mergedTask_sendTrigger(ioObj, devices, prefs, endCode, sprintf('MAIN_BLOCK_END_%s', currentMainBlockType))]; %#ok<AGROW>
            currentMainBlockType = '';
        end

        % Points for this subblock (and the run average after the last one), saved in data.scores.
        [data, sc, scRun] = local_score_subblock(data, prefs, spec, schedIdx);
        mergedTask_saveSession(data, prefs);

        % Score screen + self-paced break ("press SPACE when you are ready"). Between the two main
        % subblocks this is the break; after the last subblock it just closes the run. Its start and
        % end are logged as SCORE_SCREEN_START/END_<subblock> (log-only rows, code = NaN, like the
        % SIM_REMINDER markers) so the analysis knows how long the break was.
        if local_points_enabled(prefs)
            data = local_log_marker(data, devices, prefs, sprintf('SCORE_SCREEN_START_%d', schedIdx));
            tScreen0 = GetSecs();
            mergedTask_showSubblockScore(window, prefs, abortKey, sc, scRun, spec, isLastSubblock, local_is_training(prefs));
            tScreen1 = GetSecs();
            data = local_log_marker(data, devices, prefs, sprintf('SCORE_SCREEN_END_%d', schedIdx));
            data.scores(schedIdx).screenStart = tScreen0 - data.taskStart;
            data.scores(schedIdx).screenEnd   = tScreen1 - data.taskStart;
            data.scores(schedIdx).screenSec   = tScreen1 - tScreen0;
            mergedTask_saveSession(data, prefs);
        end
    end

    % Final main auditory-block end marker if any main blocks ran.
    if ~isempty(currentMainBlockType)
        endCode = mergedTask_eventCode(prefs, 'MAIN_BLOCK_END', '', currentMainBlockType);
        data.triggerLog = [data.triggerLog; mergedTask_sendTrigger(ioObj, devices, prefs, endCode, sprintf('MAIN_BLOCK_END_%s', currentMainBlockType))]; %#ok<AGROW>
    end

    data.taskEnd = GetSecs();
    data.endDateTime = datetime('now');
    mergedTask_saveSession(data, prefs);

    Screen('FillRect', window.onScreen, prefs.bgColor);
    if local_is_training(prefs)
        doneMsg = 'Practice complete!\n\nSaving and cleaning up...';
    else
        doneMsg = 'Task complete!\n\nSaving and cleaning up...';
    end
    DrawFormattedText(window.onScreen, doneMsg, 'center', 'center', prefs.txtColor);
    Screen('Flip', window.onScreen);
    mergedTask_waitOrAbort(1.0, abortKey);

catch ME
    data.taskEnd = GetSecs();
    data.endDateTime = datetime('now');
    data.error.message = ME.message;
    data.error.identifier = ME.identifier;
    data.error.stack = ME.stack;

    if strcmp(ME.identifier, 'User:Abort')
        data.aborted = true;
        data.abortDateTime = datetime('now');
        fprintf('\nTask aborted by user with TAB. Saving partial data and cleaning up.\n');
        try
            mergedTask_saveSession(data, prefs);
        catch saveME
            fprintf('Could not save partial session: %s\n', saveME.message);
        end
        cleanupInfo = mergedTask_cleanup(devices, prefs, window);
        data.cleanup = cleanupInfo;
        try
            diary off;
        catch
        end
        return;
    end

    fprintf('\n!!! TASK ERROR !!!\n%s\n', ME.message);
    for i = 1:min(5, numel(ME.stack))
        fprintf('  [%d] %s (line %d)\n', i, ME.stack(i).name, ME.stack(i).line);
    end
    try
        mergedTask_saveSession(data, prefs);
    catch saveME
        fprintf('Could not save partial session: %s\n', saveME.message);
    end
    cleanupInfo = mergedTask_cleanup(devices, prefs, window);
    data.cleanup = cleanupInfo;
    try
        diary off;
    catch
    end
    rethrow(ME);
end

cleanupInfo = mergedTask_cleanup(devices, prefs, window);
data.cleanup = cleanupInfo;
try
    mergedTask_saveSession(data, prefs);
catch ME
    fprintf('Final save warning: %s\n', ME.message);
end
try
    diary off;
catch
end
end


function feedbackMask = local_make_feedback_mask(spec, prefs, seq)
if nargin < 3
    seq = [];
end
nTrials = max(0, round(double(spec.nSoundTrials)));
feedbackMask = false(nTrials, 1);
if nTrials == 0
    return;
end

if strcmpi(spec.phase, 'TRAINING')
    if isfield(prefs.training, 'nFeedbackTrialsPerSubblock') && ~isempty(prefs.training.nFeedbackTrialsPerSubblock)
        nFeedback = min(nTrials, max(0, round(double(prefs.training.nFeedbackTrialsPerSubblock))));
    elseif isfield(spec, 'doFeedback') && spec.doFeedback
        nFeedback = nTrials;
    else
        nFeedback = 0;
    end
else
    if isfield(prefs.main, 'nFeedbackTrialsPerSubblock') && ~isempty(prefs.main.nFeedbackTrialsPerSubblock)
        nFeedback = min(nTrials, max(0, round(double(prefs.main.nFeedbackTrialsPerSubblock))));
    elseif isfield(spec, 'doFeedback') && spec.doFeedback
        nFeedback = nTrials;
    else
        nFeedback = 0;
    end
end

% Eligibility: feedback may not land on a changepoint/oddball event trial or within the
% guard window after it (so feedback occurs at event + guard + 1 or later). Lead-in trials
% before the first event remain eligible. Training sequences carry no events, so this is a no-op there.
eligible = true(nTrials, 1);
if isstruct(seq) && isfield(seq, 'hazardTrue') && ~isempty(seq.hazardTrue)
    guard = max(0, round(double(local_pref(prefs.task, 'feedbackEventGuard', 2))));
    evIdx = find(logical(seq.hazardTrue(:)));
    for k = 1:numel(evIdx)
        e = evIdx(k);
        eligible(e:min(nTrials, e + guard)) = false;
    end
end

eligIdx = find(eligible);
nFeedback = min(nFeedback, numel(eligIdx));
if nFeedback > 0
    pick = eligIdx(randperm(numel(eligIdx), nFeedback));
    feedbackMask(pick) = true;
end
end

function data = local_run_block_reminder(data, window, devices, prefs, blockType, abortKey)
% In-task reminder of one environment (simulation_blockReminder). A problem inside the reminder
% must never cost a session: anything except a user abort is downgraded to a warning.
% (The SIM_REMINDER_START marker is logged by the caller, so it survives a TAB abort inside the reminder.)
info = struct('shown', false, 'blockType', upper(char(blockType)), 'tStart', NaN, 'tEnd', NaN, 'durationSec', NaN);
try
    info = simulation_blockReminder(window, prefs, devices, blockType, abortKey);
catch ME
    if strcmp(ME.identifier, 'User:Abort')
        rethrow(ME);
    end
    warning('run_auditoryTask:simReminder', 'Block reminder failed (%s). Continuing with the block.', ME.message);
    try
        Screen('FillRect', window.onScreen, prefs.bgColor);
        Screen('Flip', window.onScreen);
    catch
    end
end
data = local_log_marker(data, devices, prefs, sprintf('SIM_REMINDER_END_%s', upper(char(blockType))));
if ~isfield(data.notes, 'simReminder') || isempty(data.notes.simReminder)
    data.notes.simReminder = info;
else
    data.notes.simReminder(end + 1) = info;
end
end

function [data, sc, scRun] = local_score_subblock(data, prefs, spec, schedIdx)
% Points for the subblock that just ended (rows of data.trials with this globalSubblockIndex) and
% for the whole run so far (every scored trial of the same phase), stored in data.scores(schedIdx).
% Failed squeezes have no report (NaN error) and the last trial of a subblock has no prediction;
% mergedTask_computeScore skips NaN inputs, so neither counts against the subject.
locErr = []; predErr = []; locErrRun = []; predErrRun = [];
T = data.trials;
needed = {'globalSubblockIndex', 'success', 'phase', 'perceptualAbsErrorSemi', 'predictionAbsErrorSemi'};
if istable(T) && height(T) > 0 && all(ismember(needed, T.Properties.VariableNames))
    ok   = logical(T.success);
    mSb  = ok & (double(T.globalSubblockIndex) == schedIdx);
    mRun = ok & strcmpi(cellstr(string(T.phase)), spec.phase);
    locErr     = double(T.perceptualAbsErrorSemi(mSb));
    predErr    = double(T.predictionAbsErrorSemi(mSb));
    locErrRun  = double(T.perceptualAbsErrorSemi(mRun));
    predErrRun = double(T.predictionAbsErrorSemi(mRun));
end
sc    = mergedTask_computeScore(prefs, locErr, predErr);
scRun = mergedTask_computeScore(prefs, locErrRun, predErrRun);
s = struct('globalSubblockIndex', schedIdx, 'phase', string(spec.phase), ...
    'effortSubblockIndex', double(spec.effortSubblockIndex), 'subblockType', string(spec.subblockType), ...
    'dominantEffortType', string(spec.effortType), 'nRep', sc.nRep, 'nPred', sc.nPred, ...
    'rawRep', sc.rawRep, 'rawPred', sc.rawPred, 'chanceRaw', sc.chanceRaw, 'sigmaSemi', sc.sigmaSemi, ...
    'scoreRep', sc.scoreRep, 'scorePred', sc.scorePred, 'runScoreRep', scRun.scoreRep, 'runScorePred', scRun.scorePred, ...
    'screenStart', NaN, 'screenEnd', NaN, 'screenSec', NaN);
fn = fieldnames(s);
for i = 1:numel(fn)
    data.scores(schedIdx).(fn{i}) = s.(fn{i});
end
fprintf('Subblock %d (%s, %s) score: finding the note %.0f / 100 (n = %d), predicting %.0f / 100 (n = %d)\n', ...
    schedIdx, spec.phase, spec.subblockType, sc.scoreRep, sc.nRep, sc.scorePred, sc.nPred);
end

function tf = local_points_enabled(prefs)
% Score screen on/off (prefs.points.enable); points are always computed and saved.
tf = true;
if isfield(prefs, 'points') && isfield(prefs.points, 'enable') && ~isempty(prefs.points.enable)
    tf = logical(prefs.points.enable);
end
end

function data = local_log_marker(data, devices, prefs, label)
% Log-only marker: a row in data.triggerLog (code = NaN, so it is recognisable as 'no port code
% was sent') plus an EyeLink message when EyeLink messaging is on. No parallel-port pulse.
row = table(GetSecs(), NaN, string(label), 'VariableNames', {'timestamp', 'code', 'label'});
data.triggerLog = [data.triggerLog; row];
if isstruct(devices) && isfield(devices, 'useEL') && devices.useEL && local_pref(prefs, 'sendEyelinkMsgs', false)
    try
        Eyelink('Message', '%s', label);
    catch
    end
end
end

function tf = local_is_training(prefs)
% The training run is sessionNum 0: handgrip calibration + instructions + practice blocks, no main block.
tf = (isfield(prefs, 'isTraining') && ~isempty(prefs.isTraining) && logical(prefs.isTraining)) || ...
     (local_pref(prefs, 'sessionNum', 1) == 0);
end

function v = local_pref(s, fieldName, defaultValue)
if isstruct(s) && isfield(s, fieldName) && ~isempty(s.(fieldName))
    v = s.(fieldName);
else
    v = defaultValue;
end
end

function data = local_append_continuous(data, t_abs, v, phase_label)
% Append samples from a wait period into data.continuousEffort.
% t_abs is absolute GetSecs(); stored as t_task (seconds from taskStart).
if isempty(t_abs), return; end
n = numel(t_abs);
data.continuousEffort.t_task = [data.continuousEffort.t_task; t_abs(:) - data.taskStart];
data.continuousEffort.v      = [data.continuousEffort.v;      v(:)];
data.continuousEffort.phase  = [data.continuousEffort.phase;  repmat({phase_label}, n, 1)];
end

function thr = local_threshold_required(spec, calibration)
switch upper(spec.effortType)
    case 'LOW_EFFORT'
        thr = calibration.lowThr;
    case 'HIGH_EFFORT'
        thr = calibration.highThr;
    otherwise
        thr = NaN;
end
end

function zeroOffset = local_zero_offset(calibration)
% Baseline voltage subtracted from raw grip reads so all effort samples are in
% eff units. Mirrors local_zero_offset in mergedTask_runEffortGate. Returns 0
% when calibration was skipped (simulate mode) or the offset is non-finite.
zeroOffset = 0;
if isstruct(calibration) && isfield(calibration, 'zeroOffset') && isfinite(calibration.zeroOffset)
    zeroOffset = calibration.zeroOffset;
end
end

function img = local_load_image(fname)
% Safe image loader for PTB MakeTexture on all platforms.
% Ensures uint8 RGB output (no alpha, no indexed, no uint16).
img = imread(fname);
if ~isa(img, 'uint8')
    img = uint8(double(img) / double(max(max(max(img)))) * 255);
end
if size(img, 3) == 4
    img = img(:,:,1:3);  % drop alpha
end
end

function tf = local_prediction_planned(spec, trialIdx)
% Does this trial's slot ask for a prediction? From the schedule's per-trial predictionMask
% (practice: only the last few trials of the last block; main: every trial), else spec.doPrediction.
tf = false;
if isfield(spec, 'predictionMask') && ~isempty(spec.predictionMask)
    if trialIdx >= 1 && trialIdx <= numel(spec.predictionMask)
        tf = logical(spec.predictionMask(trialIdx));
    end
elseif isfield(spec, 'doPrediction')
    tf = logical(spec.doPrediction);
end
end

function local_notice_screen(window, prefs, titleText, bodyText, abortKey)
% One self-paced text screen (title, wrapped body, "Press SPACE to continue"), used for the
% prediction-practice notice in the training run.
adv = prefs.task.advanceKeyName;
wrapat = max(28, floor(0.82 * window.screenX / (0.55 * prefs.instructions.textSize)));
Screen('FillRect', window.onScreen, prefs.bgColor);
Screen('TextStyle', window.onScreen, 0);
Screen('TextFont', window.onScreen, prefs.instructions.textFont);
Screen('TextSize', window.onScreen, prefs.points.titleTextSize);
DrawFormattedText(window.onScreen, titleText, 'center', round(0.22 * window.screenY), prefs.txtColor);
Screen('TextSize', window.onScreen, prefs.instructions.textSize);
DrawFormattedText(window.onScreen, bodyText, 'center', round(0.40 * window.screenY), prefs.txtColor, wrapat, [], [], 1.5);
DrawFormattedText(window.onScreen, sprintf('Press %s to continue.', adv), 'center', round(0.80 * window.screenY), prefs.txtColor);
Screen('Flip', window.onScreen);
mergedTask_waitForSpace(prefs, abortKey, prefs.instructions.pageMinReadSec);
end
