function [prefs] = auditoryTaskprefs(paths)
% auditoryTaskprefs
% Merged auditory + effort task preferences.
% Subject identity and all file-system paths live in paths.subject.*
% (returned by auditory_paths). Call auditory_paths first:
%
%   paths = auditory_paths(whichComp, subjectID, sessionNum);
%   prefs = auditoryTaskprefs(paths);

if nargin < 1 || ~isfield(paths, 'subject') || isempty(paths.subject.id)
    error('auditoryTaskprefs requires paths with paths.subject populated. Call auditory_paths(whichComp, subjectID, sessionNum) first.');
end

prefs = struct();

%% Subject identity (read from paths)
prefs.subjectID    = paths.subject.id;
prefs.sessionNum   = paths.subject.sessionNum;
prefs.selectedHRTF = paths.subject.selectedHRTF;
prefs.subjectHRTF  = prefs.selectedHRTF;

%% In-task reminder of the statistical environment
% 1 = right before a CHANGEPOINT main block re-explain ONLY the Changepoint environment, and right
%     before an ODDBALL main block ONLY the Oddball environment (short text + short animation;
%     see prefs.sim.reminder at the bottom of this file).  0 = off.
% The full explainer, simulation_auditoryTask(prefs, paths), is unchanged and still run on its own.
prefs.simulationBlock = 1;

%% Task-level settings
prefs.task.baseline         = 1;
prefs.task.baselineTime     = 10;
prefs.task.fixationSize     = 12;
prefs.task.fixationDur      = 1.0;  % retained for compatibility
prefs.task.preTrialFixationSec = 0.5;  % fixation before each trial's effort cue (pupil baseline)
% Background for the POST-SOUND fixation only (the pupil baseline for localization AND
% prediction). Set to the mean luminance of the arc-response screens (~0.6% of white) so
% baseline-correcting those windows isn't contaminated by a light reflex at arc onset.
% Exact target depends on resolution: RGB ~1.5 @1920x1080 or 1680x1050, ~1.0 @2560x1440.
% [2 2 2] is the closest 8-bit value; if your PTB color range is 0-1/floating-point with
% dithering, use the fractional value (e.g. 1.5/255). The pre-cue (effort) fixation stays black.
prefs.task.baselineBgColor     = [10 10 10];
% Background for the PRE-CUE fixation only (the pupil baseline for the EFFORT response).
% Matched to the SQUEEZE screen's mean luminance (constant bar + effort/instruction text) so
% baseline-correcting the effort response isn't contaminated by a light reflex. ~1% of white at
% 1920x1080 (~RGB 2.5), ~0.5% at 2560x1440 (~RGB 1.4). The bar part is exact but the TEXT part is
% estimated, so verify on the real squeeze screen with a photometer. Matches the squeeze (effort
% exertion); the cue sub-phase is dimmer (~0.4%), so if you analyze the anticipatory cue window
% separately it would want its own (dimmer) baseline.
prefs.task.preCueBaselineBgColor = [15 15 15];
prefs.task.debug            = false;
prefs.task.fullScreen       = true;
prefs.task.debugRect        = [0 0 1200 900];

%% Animated/gamified theme (bee & picnic variant)
% When true, swaps the instructions and three sprites: the picnic basket replaces the
% head, a swatter replaces the cursor dot (rotated outward along the arc), and a bee
% hovers at the true sound angle during feedback. The classic theme is untouched when
% false. Themed PNGs have black backgrounds and no alpha, so they are color-keyed to
% transparent at load (see local_load_sprite_rgba in run_auditoryTask).
prefs.animated = true;
prefs.anim.swatterSize      = 120;  % on-screen swatter size (px)
prefs.anim.swatterRotOffset = 0;    % deg added to the outward rotation (tune to the swatter PNG's native orientation)
prefs.anim.swatterOffset    = 20;   % px beyond the arc radius to lift the swatter outward (cosmetic only; does NOT change the recorded angle). ~5 mm on a typical 24" 1080p monitor.
prefs.anim.beeSize          = 100;  % on-screen bee size (px)
prefs.anim.beeOffset        = 70;   % px beyond the arc radius to hover the bee at the true angle
prefs.anim.basketScale      = 0.80; % picnic-basket size in the arc window, as a fraction of the
                                    % shared head size (1.0 = same as classic head; lower = smaller)
prefs.anim.alphaKeyThresh   = 40;   % brightness 0-255 below which themed-sprite pixels become transparent
prefs.task.skipSyncTests    = true;
prefs.task.useIdentityClut  = true;   % KEEP true: the colors below were photometer-matched with the identity gamma
                                      % table loaded (colorLumCheck.m). mergedTask_openWindow loads the same table.
prefs.task.doPredict        = true;
prefs.task.hazardRate       = 0.15;
prefs.task.sigma            = 15;  % CP= SD of noise around current latent mean OB= SD of latent mean of non-oddball trials
prefs.task.frontSoundDeg    = 90:1:270;
prefs.task.abortKeyName     = 'TAB';
prefs.task.advanceKeyName   = 'SPACE';
prefs.task.postSoundFixationSec = 2.0;   % fixation after sound, before localization arc appears
prefs.task.minEventAngleDist      = 15;    % min |angle diff| at changepoint/oddball events (degrees)
prefs.task.eventCountTolerance    = 0.05;  % +/- tolerance band around hazardRate for sequence quality check
                                           % minEventCount = round((hazardRate - tol) * nTrials)
                                           % maxEventCount = round((hazardRate + tol) * nTrials)

% Inter-event run-length bounds: number of NON-event sounds between two consecutive
% changepoint/oddball events. Enforced constructively in mergedTask_generateSequence.
%   floor -> at least this many non-event sounds after each event (events >= floor+1 trials apart)
%   cap   -> force an event after this many event-free sounds (~2x the mean run length 1/hazardRate)
% NOTE: the floor alone would dilute the realized event rate below hazardRate; the generator
% compensates by solving for an internal free-phase coin probability so the realized event rate
% still centers on hazardRate. hazardRate stays the target/labelled rate used everywhere else.
prefs.task.minSoundsBetweenEvents = 2;     % >= 2 non-event sounds after each event before the next can fire
prefs.task.maxSoundsBetweenEvents = round(2 / prefs.task.hazardRate);  % cap on event-free run (~13 at hazard 0.15)

% Feedback timing relative to events: suppress feedback on the event trial and for this many
% trials after it, so feedback can only occur at event + guard + 1 or later (lead-in trials
% before the first event stay eligible). Separate knob from the sequence floor above.
prefs.task.feedbackEventGuard     = 2;     % feedback allowed at event+3 or later (guard = 2)

%% Session and counterbalancing (determined by subject number in auditory_paths)
prefs.sessionNum = paths.subject.sessionNum;

%% Training and main schedule
prefs.training.enable        = (prefs.sessionNum == 1);   % training only in session 1
prefs.training.subblockType  = 'RANDOM';
prefs.training.nSoundTrials  = 6;   % trials per training subblock (2 subblocks total: LOW-dominant + HIGH-dominant)
prefs.training.effortMixPct  = 0.70; % fraction of dominant-effort trials per training subblock (same logic as main)
prefs.training.doFeedback    = true;
prefs.training.doPrediction  = true;
prefs.training.nFeedbackTrialsPerSubblock = 6;  % random feedback trials per training subblock

% Main-task structure:
%   MAIN BLOCKS = auditory model type (CHANGEPOINT / ODDBALL)
%   SUBBLOCKS   = effort condition (LOW-dominant / HIGH-dominant, mixed per trial)
% Order is counterbalanced by subject number (set in auditory_paths).
% Each session (1 or 2) runs ONE main block (2 effort subblocks).
prefs.main.nSoundTrialsPerSubblock    = 85;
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
prefs.doEyelinkCal           = false;
prefs.useParallelPort        = false;
prefs.sendEyelinkMsgs        = false;
prefs.eyelinkDummyMode       = false;
prefs.eyelinkEnableCallbacks = 1;
prefs.eyelinkCalType         = 'HV9';
% EyeLink EDF: tracker host is limited to 8 chars; file is renamed to full name on receive.
% Compact tracker name: e.g. S001S1 (strips 'sub' prefix, appends session number)
compactID = regexprep(upper(prefs.subjectID), '[^A-Z0-9]', '');
compactID = regexprep(compactID, '^SUB', 'S');  % 'SUB001' -> 'S001'
prefs.edfBase         = sprintf('%sS%d', compactID, prefs.sessionNum);  % e.g. 'S001S1' (<=8 chars)
prefs.edfFullName     = sprintf('%s_eye_session%d.edf', lower(prefs.subjectID), prefs.sessionNum);  % e.g. 'sub001_eye_session1.edf'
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
prefs.holdMs                    = 500;
prefs.releaseScreenSec          = 0.75;  % duration of 'Let go -- Good job!' screen after successful hold
prefs.thresholdNotReachedSec    = 1.1;
prefs.thresholdNotReachedText   = 'Threshold not reached';
prefs.minITIsec                 = 4.0;
prefs.minThresholdVolts         = 0.001;
prefs.effortCueDisplaySec       = 1.0;

prefs.baselineCalibSec          = 5.0;
prefs.mvcCalibSqueezeSec        = 5.0;
prefs.mvcCalibrationRepeats     = 3;
prefs.lowThresholdPctOfMVC      = 0.05;
prefs.highThresholdPctOfMVC     = 0.40;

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

%% Response-arc layout
prefs.responseArc.sideMargin       = 90;
prefs.responseArc.topMargin        = 70;
prefs.responseArc.bottomMargin     = 80;
prefs.responseArc.scale            = 1.60;
prefs.responseArc.minRadius        = 260;
prefs.responseArc.instructionY     = 50;
prefs.responseArc.labelTextSize    = 40;
prefs.responseArc.labelPadTop      = 24;
prefs.responseArc.labelPadSide     = 24;
prefs.responseArc.headScale        = 0.42;
prefs.responseArc.minHeadSize      = 190;
prefs.responseArc.maxHeadSize      = 300;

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

prefs.localization.radius           = 480;
prefs.localization.arc_color        = [111, 132, 134]; %[60, 85, 160];
prefs.localization.dotSize          = 40;
% Response marker (the white dot used for the prediction phase in the animated theme,
% and for localization+prediction in the classic theme). Isoluminance-matched to the
% ~50% arc family so the marker doesn't introduce a luminance change vs the arcs.
% (In the animated theme the LOCALIZATION marker is the swatter sprite, not this dot.)
prefs.responseMarkerColor           = [128, 128, 128];   % ~50.2% luminance
prefs.localization.textSize         = 40;
prefs.localization.textFont         = 'Arial';

prefs.fdbk.radius               = 480;
prefs.fdbk.arc_color            = [111, 132, 134]; %[60, 85, 160];
prefs.fdbk.correctArc           = [48, 145, 96];    % isoluminance-matched to base arc in NATIVE/sRGB gamma (~21.6%)
prefs.fdbk.incorrectArc         = [183, 108, 94];   % isoluminance-matched to base arc in NATIVE/sRGB gamma (~21.6%)
prefs.fdbk.dotSize              = 40;
prefs.fdbk.cThresh              = pi ./ 10;
prefs.fdbk.duration             = 1.0;
prefs.fdbk.errorMargin          = rad2deg(prefs.fdbk.cThresh);
prefs.fdbk.arcThickness         = 10;
prefs.fdbk.corrThickness        = 12;
prefs.fdbk.textSize             = 40;
prefs.fdbk.textFont             = 'Arial';

prefs.prediction.radius         = 480;
prefs.prediction.arc_color      = [97, 136, 132];   % isoluminance-matched to ~50% (was [75,105,102]=38.6%)
prefs.prediction.arcThickness   = 10;
prefs.prediction.textSize       = 40;
prefs.prediction.textFont       = 'Arial';

%% Visual colors
prefs.bgColor          = [0 0 0];
prefs.txtColor         = [210 210 210];
prefs.barBackColor     = [128 128 128];  % isoluminant with barFillColor so the bar is a
                                          % constant-luminance rectangle in FIXED mode: fill level and
                                          % LOW/HIGH threshold position read as hue/position, not brightness.
                                          % (Use [25 25 25] for the classic dark bar if not luminance-controlling.)
                                          % 2026-09-17: [128 128 128] MEASURED 30.1 cd/m2 = the target. The old [136 136 136]
                                          % was never measured and is ~13% brighter than the new fill (estimate).
prefs.barFrameColor    = [100 100 100];
prefs.barFillColor     = [50 137 180];   % photometer-matched 2026-09-17 (was [55 145 190] = +12%)
prefs.thrLineColor     = [177 117 41];   % photometer-matched 2026-09-17 (was [190 125 45] = +14.5%)

%% Image paths
prefs.images.head           = paths.task.images.head;
prefs.images.rest           = paths.task.images.restImg;
prefs.images.squeezeLow     = paths.task.images.squeezeImglow;
prefs.images.squeezeHigh    = paths.task.images.squeezeImghigh;
% Dedicated effort-cue images. If missing, task falls back to squeeze/rest images.
prefs.images.effortCueLow   = paths.task.images.effortCueLow;
prefs.images.effortCueHigh  = paths.task.images.effortCueHigh;
% Animated/gamified theme sprites (used only when prefs.animated is true)
prefs.images.picnic         = paths.task.images.picnic;
prefs.images.bee            = paths.task.images.bee;
prefs.images.swatter        = paths.task.images.swatter;
prefs.images.hive           = paths.task.images.hive;


%% For simulation 
% ---- Pre-task explainer (simulation_auditoryTask) overrides -------------

prefs.sim.sigma     = prefs.task.sigma;            % bell-spread SD (deg)
prefs.sim.cpMu1     = -40;                         % in CP hive location before
prefs.sim.cpMu2     = 35;                              % CP hive location after
prefs.sim.cpBeeOff1 = [-8, -6, 5, 8, -10, 5];           % CP bees = cpMu1 + these
prefs.sim.cpBeeOff2 = [5 -9 -10 -7 6 10];            % CP bees = cpMu2 + these
prefs.sim.obStart        = 70;                      % OB hive start
prefs.sim.obSteps        = [-5 -6 -8 7 -10 -8];     % per-step drift (deg)
prefs.sim.obOddball      = -30;                    % the lone stray bee
prefs.sim.obReversionSteps = [-7, 5, -4 5];               % for returning bee in odball how far away from hive 
prefs.sim.fadeFrames = 30;  
prefs.sim.holdSec = 1.2;                          % pause between bees 
prefs.sim.stepPauseSec = 0.85;                     % pause between OB steps 
prefs.sim.phasePauseSec = 4.0;          % time between instructions
prefs.sim.beeMode       = 'crossfade';  % 'crossfade' bees fade away or 'accumulate'

% ---- In-task REMINDER (used when prefs.simulationBlock = 1) --------------
% Same animation as above, just shorter. Anything not listed here is inherited from prefs.sim.
prefs.sim.reminder.nBeesCP       = 3;     % Changepoint: bees before the jump, and after (uses the first N of cpBeeOff1/2)
prefs.sim.reminder.nStepsOB      = 3;     % Oddball: drift steps before the stray bee (first N of obSteps)
prefs.sim.reminder.nReversionOB  = 2;     % Oddball: drift steps after the stray bee
prefs.sim.reminder.fadeFrames    = 20;    % bee fade-in length (frames)
prefs.sim.reminder.curveFrames   = 1;     % 1 = bell curve appears at once (80 = the slow sweep of the full version)
prefs.sim.reminder.arrowFrames   = 25;    % arrow growth (frames)
prefs.sim.reminder.holdSec       = 0.6;   % pause between bees
prefs.sim.reminder.stepPauseSec  = 0.5;   % pause between OB steps
prefs.sim.reminder.phasePauseSec = 2.0;   % time each narration line stays up between phases
prefs.sim.reminder.playSound     = true;  % play each bee's sound (through the task's audio)
% Reminder wording: prefs.sim.reminder.txt.cpRemBody / .obRemBody / .remTitle (defaults in sim_defaults.m)

end
