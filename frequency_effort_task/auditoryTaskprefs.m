function [prefs] = auditoryTaskprefs(paths)
% auditoryTaskprefs
% Pitch (frequency) + effort task preferences: the pianist-duet version of the merged auditory + effort task.

if nargin < 1 || ~isfield(paths, 'subject') || isempty(paths.subject.id)
    error('auditoryTaskprefs requires paths with paths.subject populated. Call auditory_paths(whichComp, subjectID, sessionNum) first.');
end

prefs = struct();

%% Subject identity (read from paths)
prefs.subjectID    = paths.subject.id;
prefs.sessionNum   = paths.subject.sessionNum;   % 0 = training run, 1 / 2 = main sessions
prefs.isTraining   = (prefs.sessionNum == 0);    % training run = handgrip calibration + intro + practice blocks, no main block
prefs.simulationBlock = 1;                         % short reminder of the session's style before its main block

%% Task-level settings
prefs.task.baseline         = 1;
prefs.task.baselineTime     = 10;
prefs.task.fixationSize     = 12;
prefs.task.fixationDur      = 1.0;  % retained for compatibility
prefs.task.preTrialFixationSec = 0.5;  % fixation before each trial's effort cue (pupil baseline)
prefs.task.baselineBgColor     = [10 10 10];
prefs.task.preCueBaselineBgColor = [15 15 15];
prefs.task.debug            = false;
prefs.task.fullScreen       = true;
prefs.task.debugRect        = [0 0 1200 900];

prefs.task.skipSyncTests    = true;
prefs.task.useIdentityClut  = true;   % KEEP true: the colors below were photometer-matched with the identity gamma
                                      % table loaded (colorLumCheck.m). mergedTask_openWindow loads the same table.
prefs.task.doPredict        = true;
prefs.task.hazardRate       = 0.15;
prefs.task.abortKeyName     = 'TAB';
prefs.task.advanceKeyName   = 'SPACE';
prefs.task.postSoundFixationSec = 2.0;   % fixation after the note, before the keyboard appears

%% Pitch stimulus space (replaces the HRTF angle bank; see mergedTask_buildToneBank)
% Two ranges. PRESENTED notes live on stimRangeSemi (0..24 = 220-880 Hz). The RESPONSE keyboard is wider by
% responseMarginSemi on each side (-2..26 = 196-988 Hz, 57 keys): the outer keys can be clicked for a report
% or a prediction but are never played as the partner's note, so a note near the end of the presented
% range can be reported on either side of it (no clipping of the answers at the keyboard ends).
% keyIdx = integer key index 1..nKeys (1 = lowest key of the response keyboard). semi = semitone coordinate,
% keysSemi(keyIdx) = stimRangeSemi(1) - responseMarginSemi + (keyIdx - 1) * stepSemi. Hz = fLoHz * 2^(semi/12),
% so semi = 0 is fLoHz. stimKeyIdx lists the keys that can be presented.
prefs.pitch.fLoHz        = 220;      % frequency of semitone 0 = bottom of the presented range (A3)
prefs.pitch.fHiHz        = 880;      % top of the presented range (A5): two octaves
prefs.pitch.stepSemi     = 0.5;      % key spacing in semitones: 0.5 = 49 presented keys, 1 = 25 (everything below follows)
prefs.pitch.stimRangeSemi = [0, round(12 * log2(prefs.pitch.fHiHz / prefs.pitch.fLoHz) / prefs.pitch.stepSemi) * prefs.pitch.stepSemi];   % [0 24]
prefs.pitch.responseMarginSemi = 2;  % extra response keys beyond the presented range, each side (2 = two noise SDs; never presented)
prefs.pitch.keysSemi     = (prefs.pitch.stimRangeSemi(1) - prefs.pitch.responseMarginSemi) : prefs.pitch.stepSemi : (prefs.pitch.stimRangeSemi(2) + prefs.pitch.responseMarginSemi);
prefs.pitch.nKeys        = numel(prefs.pitch.keysSemi);                        % 57
prefs.pitch.keysHz       = prefs.pitch.fLoHz * 2 .^ (prefs.pitch.keysSemi / 12);
prefs.pitch.stimKeyIdx   = find(prefs.pitch.keysSemi >= prefs.pitch.stimRangeSemi(1) - 1e-9 & prefs.pitch.keysSemi <= prefs.pitch.stimRangeSemi(2) + 1e-9);   % 5..53
prefs.pitch.noteSec      = 0.40;     % the partner's note, played at the threshold cross
prefs.pitch.keyClickSec  = 0.40;     % a clicked key on the response keyboard (same sound as the note)
prefs.pitch.scaleKeySec  = 0.22;     % each key of the low-to-high scale (lit for the same time)
prefs.pitch.scaleStepSemi = 1;       % the scale plays one key per semitone (every other key at 0.5 spacing)
prefs.pitch.scalePauseSec = 0.08;    % silence between scale keys (29 keys x 0.30 s = about 9 s)
prefs.pitch.harmonics    = [1 0.5 0.25 0.125];   % fundamental + 3 harmonics (same timbre as selftest_pitch)
prefs.pitch.rampMs       = 10;       % raised-cosine on / off ramps
prefs.pitch.level        = 0.25;     % peak amplitude 0-1 (before prefs.audio.volumeScale)

%% Sequence generation (mergedTask_generateSequence; every value in semitones)
prefs.task.sigmaNoiseSemi  = 2;       % CHANGEPOINT: SD of the notes around the latent mean (discrete Gaussian over the keys)
prefs.task.sigmaWalkSemi   = 2;       % ODDBALL: SD of one random-walk step of the latent mean (snapped to a key). Separate
                                      % parameter; 2 = the old 15 deg converted (15/180 of the range x 24 semitones). 1.33 if converted to the 16-semitone latent range.
prefs.task.latentRangeSemi = [4 20];  % the latent mean stays on the presented keys in this range in BOTH conditions (4-semitone buffer at each end)
prefs.task.minJumpSemi     = 4;       % CHANGEPOINT: min |new mean - old mean| (4 = 2 sigma, agreed 2026-12-04: 6 inside 4-20 made the next passage predictable)
prefs.task.minStraySemi    = 6;       % ODDBALL: min |stray - mean|; strays are drawn uniformly from ALL presented keys (0-24) at least this far from the mean
prefs.task.eventCountTolerance    = 0.05;  % +/- tolerance band around hazardRate for sequence quality check
                                           % minEventCount = round((hazardRate - tol) * nTrials)
                                           % maxEventCount = round((hazardRate + tol) * nTrials)

prefs.task.minSoundsBetweenEvents = 2;     % >= 2 non-event sounds after each event before the next can fire
prefs.task.maxSoundsBetweenEvents = round(2 / prefs.task.hazardRate);  % cap on event-free run (~13 at hazard 0.15)
prefs.task.feedbackEventGuard     = 2;     % feedback allowed at event+3 or later (guard = 2)

%% Session and counterbalancing (determined by subject number in auditory_paths)
prefs.sessionNum = paths.subject.sessionNum;

%% Training and main schedule
prefs.training.enable        = prefs.isTraining;   % practice blocks only in the training run (sessionNum = 0)
prefs.training.subblockType  = 'RANDOM';
prefs.training.stratified          = true;   % practice notes: the keyboard is cut into stratifiedSlices equal slices and
prefs.training.stratifiedSlices    = 10;     % perSlice notes are drawn at random inside each slice (snapped to keys), then
prefs.training.perSlice            = 2;      % shuffled: 10 x 2 = 20 notes per practice block, 40 in all, covering the whole range
prefs.training.nSoundTrials        = prefs.training.stratifiedSlices * prefs.training.perSlice;
prefs.training.doPrediction        = false;  % practice blocks reproduce only (predicting random notes teaches nothing) ...
prefs.training.nPredictTrialsLastBlock = 5;  % ... except the last N trials of the LAST practice block, which also ask for a prediction
                                             % so the participant meets that screen before it counts (a one-line notice precedes them)
prefs.training.effortMixPct  = 0.70; % fraction of dominant-effort trials per training subblock (same logic as main)
prefs.training.doFeedback    = true;
prefs.training.nFeedbackTrialsPerSubblock = prefs.training.nSoundTrials;  % all practice trials get feedback


prefs.main.nSoundTrialsPerSubblock    = 55;   % 55 x 2 subblocks per session (matches the online/web version), ~29 min at the pace seen in piloting
prefs.main.nFeedbackTrialsPerSubblock = 5;    % random feedback trials per MAIN subblock
prefs.main.effortMixPct               = 0.70; % fraction of trials with the dominant effort type
prefs.main.maxConsecutiveSameEffort   = 10;   % max consecutive same-effort trials in one subblock
prefs.main.includedMainBlockTypes     = {'CHANGEPOINT', 'ODDBALL'};
prefs.main.mainBlockOrder             = paths.subject.mainBlockOrder;
prefs.main.includedEffortSubblockTypes = {'LOW_EFFORT', 'HIGH_EFFORT'};
prefs.main.effortSubblockOrder         = paths.subject.effortSubblockOrder;

% Canonical definitions kept fixed for trigger codes / combo identities.
prefs.canonicalEffortTypes   = {'LOW_EFFORT', 'HIGH_EFFORT'};
prefs.canonicalSubblockTypes = {'RANDOM', 'CHANGEPOINT', 'ODDBALL'};
prefs.canonicalMainBlockTypes = prefs.canonicalSubblockTypes;

%% Hardware / testing switches
prefs.useHandgrip                    = false;  
prefs.skipCalibrationWhenNoHandgrip = true;
prefs.simulateEffortWhenNoHandgrip  = true;
prefs.simulatedEffortDelaySec       = 2.0;

prefs.useEyeLink             = false;
prefs.doEyelinkCal           = true;
prefs.useParallelPort        = false;
prefs.sendEyelinkMsgs        = true;
prefs.eyelinkDummyMode       = false;
prefs.eyelinkEnableCallbacks = 1;
prefs.eyelinkCalType         = 'HV9';
% EyeLink EDF: tracker host is limited to 8 chars; file is renamed to full name on receive.
% Compact tracker name: e.g. S001S1 (strips 'sub' prefix, appends session number)
compactID = regexprep(upper(prefs.subjectID), '[^A-Z0-9]', '');
compactID = regexprep(compactID, '^SUB', 'S');  % 'SUB001' -> 'S001'
if prefs.isTraining
    prefs.edfBase     = sprintf('%sT', compactID);                                              % e.g. 'S001T'
    prefs.edfFullName = sprintf('%s_eye_training.edf', lower(prefs.subjectID));                 % e.g. 'sub001_eye_training.edf'
else
    prefs.edfBase     = sprintf('%sS%d', compactID, prefs.sessionNum);                          % e.g. 'S001S1' (<=8 chars)
    prefs.edfFullName = sprintf('%s_eye_session%d.edf', lower(prefs.subjectID), prefs.sessionNum);  % e.g. 'sub001_eye_session1.edf'
end
prefs.eyelinkReceiveFile     = true;   % transfer EDF from tracker to results dir on cleanup

prefs.triggerPulseMs    = 20;
prefs.LPTaddr           = hex2dec('3FB8');

%% BIOPAC / effort settings
prefs.biopacLib                 = 'mpdev';
prefs.biopacInputChannel        = 1;
prefs.biopacNumAnalogChannels   = 16;
prefs.biopacRecommendedSetupMs  = 20;  % hardware acquisition setting in SetupBiopac(channel, sampleRateMs). 20 ms = 50 Hz; 10 ms = 100 Hz.
prefs.biopacSampleMs            = 20;  % retained for reference / non-effort utilities; fish-style effort loops below free-run on getMostRecentSample().
prefs.biopacStartInsideTask     = false;
prefs.biopacStopOnCleanup       = true;
prefs.freezeWarnRepeats         = 20;
prefs.biopacFixedCadence        = false;
prefs.abortPollIntervalSec      = 0.025;
prefs.effortDrawHz              = 60;   % Hz: bar refresh rate (30=slow, 60=normal, 120=fast)
prefs.effortLoopYieldSec        = 0.000;
prefs.effortMaxExpectedHz       = 500;
prefs.effortControlHz           = 100;     % online control/bar update rate (raw logging stays free-running)
prefs.effortControlWindowSec    = 0.01;    % moving-average window for control signal
prefs.effortDipGraceMs          = 50;      % brief dips below threshold do not immediately reset hold
prefs.effortControlMethod       = 'LATEST'; % 'MEAN' or 'LATEST'

prefs.squeezeWindowMax          = 3.0;
prefs.holdMs                    = 600;
prefs.releaseScreenSec          = 0.75;  % duration of 'Let go -- Good job!' screen after successful hold
prefs.thresholdNotReachedSec    = 1.1;
prefs.thresholdNotReachedText   = 'Threshold not reached';
prefs.minITIsec                 = 4.0;
prefs.minThresholdVolts         = 0.001;
prefs.effortCueDisplaySec       = 1.0;

prefs.baselineCalibSec          = 5.0;
prefs.mvcCalibSqueezeSec        = 5.0;
prefs.mvcCalibrationRepeats     = 3;
prefs.lowThresholdPctOfMVC      = 0.10;
prefs.highThresholdPctOfMVC     = 0.60;

prefs.minimalDisplay            = false;
prefs.barMaxScale               = 0.30;   % legacy fallback used as default arg in mergedTask_runCalibration; keep in sync with taskBarMaxFixed
prefs.barHeadroomFrac           = 0.50;
prefs.taskBarMaxMode            = 'THRESHOLD_HEADROOM';   % 'CALIBRATION_MAX', 'FIXED', or 'THRESHOLD_HEADROOM'
prefs.taskBarMaxFixed           = 0.30;
prefs.taskBarMaxMultiplier      = 1.00; 
prefs.taskBarMaxMinimum         = 0.10;
prefs.calibrationBarMaxMode     = 'FIXED';      % 'RUNNING_PEAK' or 'FIXED'
prefs.calibrationBarMaxFixed    = 0.30;
prefs.calibrationBarHeadroomFrac = 0.10;
prefs.calibrationBarMinimum     = 0.05;

%% Audio settings
prefs.audio.sampleRate          = 44100;    % preferred rate; init code will fall back to device default / [] on Windows if needed
prefs.audio.channels            = 2;
prefs.audio.repetitions         = 1;
prefs.audio.latencyClass        = 0;        % conservative default for Windows compatibility
prefs.audio.waitForStart        = 0;
prefs.audio.device              = [];
prefs.audio.volumeScale         = 1.0;
prefs.audio.allowNearestAngleFallback = true;
prefs.audio.allowChannelFallback = true;
prefs.audio.debugListDevices    = true;

%% Instructions / layout / timing
prefs.instructions.textSize         = 30;
prefs.instructions.textFont         = 'Arial';
prefs.instructions.box.textSize     = 40;
prefs.instructions.pageMinReadSec   = 0.50;
prefs.instructions.trainingBannerSec = 3;
prefs.instructions.effortBannerSec  = 3;
prefs.instructions.subblockBannerSec = 1.75;
prefs.instructions.subtleStatusColor = [130 130 130];
prefs.instructions.subtleStatusSize  = 18;
prefs.instructions.subtleStatusX     = 35; % how far from left 
prefs.instructions.subtleStatusBottomMargin = 42; % from bottom 

%% Points (mergedTask_computeScore, shown by mergedTask_showSubblockScore after every subblock)
% Per report: raw points = exp(-err^2 / (2 sigmaSemi^2)), err in semitones. Subblock score = mean raw points
% mapped so that random clicking = 50 and perfect = 100 (chance computed on the key grid).
prefs.points.enable           = true;              % show the score / break screen after each subblock (points are always saved)
prefs.points.sigmaSemi        = prefs.task.sigmaNoiseSemi;  % 2 semitones: 0.97 at 0.5 st, 0.88 at 1 (feedback zone edge), 0.61 at 2, 0.32 at 3, 0.14 at 4
prefs.points.scorePrediction  = true;              % also score and show the prediction report
prefs.points.screenMinReadSec = 2.0;               % the score screen cannot be dismissed before this
prefs.points.titleTextSize    = 44;
prefs.points.textSize         = 34;
prefs.instructions.breakText  = 'Take a break before the next part. Press SPACE when you are ready; the keyboard will play once more first.';   % between the two main subblocks
prefs.instructions.predictionPracticeTitle = 'One more thing to practice';
prefs.instructions.predictionPracticeText  = 'For the last few rounds you will also be asked which note you think comes NEXT. In the practice the notes are random, so any guess is fine; this is just to try the screen.';

%% Effort-cue display text
prefs.effortCue.titleTextSize      = 40;
prefs.effortCue.releaseTextSize    = 50;  % size of 'Let go -- Good job!' text
prefs.effortCue.instructionTextSize = 40;
prefs.effortCue.statusTextSize     = 18; % this is the bottom left text with trial number 
prefs.effortCue.statusColor        = [150 150 150];
prefs.effortCue.imageTextSize       = 56;
prefs.effortCue.imageScale          = 0.75;  % fraction of screen to fill preserving aspect ratio
prefs.effortCue.imageVertOffset     = 0.10;  % fraction of screen height to shift image down from center
prefs.effortCue.textTopMargin       = 160;   % pixels from top of screen for cue label text
% Per-effort-type background and label colors [R G B]
prefs.effortCue.lowBgColor          = [12, 12, 12];  % lifts the cue to the squeeze/fixation level (native-gamma est.)
prefs.effortCue.lowLabelColor       = [109, 130, 154];  % photometer-matched 2026-09-17 (room 426C): 29.94 cd/m2 like the arcs (was [82 99 118] = 18 cd/m2)
prefs.effortCue.highBgColor         = [12, 12, 12];  % must match lowBgColor
prefs.effortCue.highLabelColor      = [109, 130, 154];  % must match lowLabelColor
prefs.effortCue.textColor           = prefs.effortCue.lowLabelColor;  % squeeze-screen text (label, instruction, readout): matched grey, not the bright txtColor

%% Photometer-matched element colours (colorLumCheck.m; same values as the arc task, new element names)
prefs.keyOutlineColor               = [111, 132, 134];   % key outlines, CONFIRM frame (was the localization arc)
prefs.responseMarkerColor           = [128, 128, 128];   % the clicked / sounding key, the pointer dot, explainer dots and arrows (~50.2% luminance)
prefs.releaseTextColor              = [97, 136, 132];    % 'Let go -- Good job!' on the release screen (was the prediction arc)

prefs.fdbk.correctArc           = [48, 145, 96];     % photometer-matched green: outline of the true key when within semiThresh
prefs.fdbk.incorrectArc         = [183, 108, 94];    % photometer-matched red: outline of the true key otherwise
prefs.fdbk.semiThresh           = 2.0;    % green + "Good job!" when |reported - true| <= 2 semitones (1 sigma; the old arc used 18 deg = 1.2 sigma)
prefs.fdbk.perfectThresh        = 0;      % "Perfect!" (also green) when |reported - true| <= this (0 = the exact key; 0.5 = one key off counts too)
prefs.fdbk.duration             = 1.5;    % feedback screen (s)
prefs.fdbk.leadSec              = 0.08;   % the replayed note is scheduled this far ahead so it starts exactly when the feedback screen appears
prefs.fdbk.replayTrue           = true;   % replay the partner's note once when the feedback appears
prefs.fdbk.trueOutlinePx        = 6;      % outline thickness of the true key on the feedback keyboard
prefs.fdbk.text.perfect         = 'Perfect!';
prefs.fdbk.text.correct         = 'Good job!';
prefs.fdbk.text.incorrect       = 'Not quite right.';
prefs.fdbk.textSize             = 40;
prefs.fdbk.textFont             = 'Arial';

%% Response keyboard (mergedTask_getKeyboardLayout / drawKeyboard / collectKeyResponse)
% Pixel values and text sizes below are for refScreen (the lab monitor); on other screens they are scaled by
% min(screenX / 1920, screenY / 1080) (Mac 1440 x 900 -> 0.75), see mergedTask_getKeyboardLayout.
prefs.keyboard.refScreen        = [1920 1080];
prefs.keyboard.sideMargin       = 70;     % px from the screen edge to the first / last key (57 keys ~ 29 px each on a 1920-px screen)
prefs.keyboard.keyHeight        = 180;    % px
prefs.keyboard.keyGapPx         = 2;      % background gap between neighbouring keys
prefs.keyboard.yCenterFrac      = 0.55;   % vertical centre of the key row, fraction of screen height
prefs.keyboard.outlinePx        = 2;      % key outline thickness
prefs.keyboard.hoverPx          = 5;      % outline thickness of the key under the pointer
prefs.keyboard.outlineColor     = prefs.keyOutlineColor;          % [111 132 134] matched grey-teal (was the arc)
prefs.keyboard.fillColor        = prefs.responseMarkerColor;      % [128 128 128] the clicked / sounding key (was the dot)
prefs.keyboard.pointerSize      = 14;     % pointer dot diameter (the system cursor stays hidden)
prefs.keyboard.pointerColor     = prefs.responseMarkerColor;
prefs.keyboard.lowLabel         = 'LOW';
prefs.keyboard.highLabel        = 'HIGH';
prefs.keyboard.labelTextSize    = 40;
prefs.keyboard.labelPad         = 44;     % px between the bottom of the keys and the LOW / HIGH labels
prefs.keyboard.textSize         = 40;     % instruction line
prefs.keyboard.textFont         = 'Arial';
prefs.keyboard.instructionY     = 50;
prefs.keyboard.confirm.width    = 280;
prefs.keyboard.confirm.height   = 80;
prefs.keyboard.confirm.offsetY  = 135;    % px from the bottom of the keys to the top of the CONFIRM button
prefs.keyboard.confirm.textSize = 36;
prefs.keyboard.confirm.label    = 'CONFIRM';
prefs.keyboard.confirm.textNudgeY = -0.18; % vertical nudge of the label as a fraction of its text size (negative = up). The text engine
                                           % centres the font's line box, not the letters, so capitals sit a little low; tune per computer.
prefs.keyboard.minKeysBeforeConfirm = 1;  % CONFIRM does nothing until this many keys were played
prefs.keyboard.finishSoundOnConfirm = true;  % let the last clicked key finish (<= keyClickSec) before leaving the screen (no click)
prefs.keyboard.startMode        = 'random';  % pointer start column on every response screen: 'random' | 'center'
prefs.keyboard.startMarginKeys  = 2;      % the random start stays this many keys away from the ends
prefs.keyboard.startBelowKeysPx = 40;     % the pointer starts this far below the keys (no key is highlighted until it moves)
prefs.keyboard.scaleIntroSec    = 1.5;    % silent keyboard with the scale instruction before the scale plays
prefs.keyboard.scaleLeadSec     = 0.08;   % each scale tone and its lit key are scheduled this far ahead, for the same moment
prefs.keyboard.scaleEndSec      = 0.6;    % silent keyboard after the last scale key
prefs.keyboard.pointerGap       = 26;     % explainer: px between the key tops and the passage pointer tip
prefs.keyboard.dotBandGap       = 70;     % explainer: px between the key tops and the lingering-dot row
prefs.keyboard.curveGap         = 22;     % explainer: px between the dot row and the bell-curve baseline
prefs.keyboard.curveHeight      = 120;    % explainer: bell-curve peak height (px)
prefs.keyboard.arrowGap         = 30;     % explainer: px between the curve peak and the shift / drift arrows
prefs.keyboard.text.reproduce   = 'Find the note your partner played, then press CONFIRM';
prefs.keyboard.text.predict     = 'Choose the note your partner will play NEXT, then press CONFIRM';
prefs.keyboard.text.scaleIntro  = 'Listen: your keyboard, from LOW to HIGH.';
prefs.keyboard.text.scalePlaying = 'Listen: your keyboard, from LOW to HIGH.';

%% Visual colors
prefs.bgColor          = [0 0 0];
prefs.txtColor         = [210 210 210];
prefs.barBackColor     = [40 40 40];  
prefs.barFrameColor    = [70 70 70];
prefs.barFillColor     = [50 137 180];  
prefs.thrLineColor     = [177 117 41];   

%% Image paths (only the two effort-cue screens remain; the arc / bee images are gone)
prefs.images.effortCueLow   = paths.task.images.effortCueLow;
prefs.images.effortCueHigh  = paths.task.images.effortCueHigh;


%% Explainer and reminders (simulation_auditoryTask / simulation_blockReminder; defaults in sim_defaults.m)
% Everything is in semitones on the keyboard. Anything not listed here keeps the default in sim_defaults.
prefs.sim.sigma          = prefs.task.sigmaNoiseSemi;   % bell-spread SD shown over the notes (the real task value)
prefs.sim.cpMu1          = 8;                           % Changepoint: passage centre before the shift
prefs.sim.cpMu2          = 16;                          % Changepoint: passage centre after the shift
prefs.sim.cpNoteOff1     = [-2, -0.5, 1, 2, -1];        % notes = cpMu1 + these (semitones)
prefs.sim.cpNoteOff2     = [1.5, -1, 2, -2, 0.5];       % notes = cpMu2 + these
prefs.sim.obStart        = 12;                          % Oddball: where the wandering passage starts
prefs.sim.obSteps        = [2, 1.5, -3, -1, 2.5];       % drift steps (semitones; the real walk has SD 2)
prefs.sim.obOddball      = 3;                           % the stray note (semitones; 9 below the centre reached by the steps)
prefs.sim.obReversionSteps = [-1.5, 1, -0.5];           % drift steps after the stray (back to normal)
prefs.sim.holdSec        = 1.2;                         % pause after each note
prefs.sim.stepPauseSec   = 0.85;                        % pause between drift steps
prefs.sim.phasePauseSec  = 4.0;                         % time each narration line stays up between phases

% ---- In-task REMINDER (used when prefs.simulationBlock = 1): same animation, shorter ----
prefs.sim.reminder.nNotesCP      = 3;     % notes before the shift, and after
prefs.sim.reminder.nStepsOB      = 3;     % drift steps before the stray note
prefs.sim.reminder.nReversionOB  = 2;     % drift steps after the stray note
prefs.sim.reminder.curveFrames   = 1;     % 1 = the bell curve appears at once
prefs.sim.reminder.arrowFrames   = 25;
prefs.sim.reminder.holdSec       = 0.7;
prefs.sim.reminder.stepPauseSec  = 0.5;
prefs.sim.reminder.phasePauseSec = 2.0;
prefs.sim.reminder.playSound     = true;  % play each note through the task's audio

end
