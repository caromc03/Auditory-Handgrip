frequency_effort_task -- prefs quick reference and function index (2026-12-07)
===============================================================================
Companion to README_frequency_effort_task.txt. Two parts: (1) the prefs fields you are most likely to
read or tune, grouped the way auditoryTaskprefs.m groups them, with their current default and a one-line
meaning; (2) every file in helper_functions/ and simulation_functions/, one line each. Not a complete
list of every prefs field -- open auditoryTaskprefs.m for anything not mentioned here.

-------------------------------------------------------------------------------
1. PREFS -- MOST IMPORTANT FIELDS
-------------------------------------------------------------------------------

pitch (prefs.pitch) -- the note/keyboard space; change these together, not one at a time
  fLoHz, fHiHz          220, 880      presented range = two octaves (A3-A5)
  stepSemi              0.5          key spacing in semitones (0.5 = 49 presented keys; 1 = 25)
  responseMarginSemi    2            extra response-only keys beyond the presented range, each side
  nKeys                 57 (derived) total keys on the response keyboard (-2..26 semitones)
  stimRangeSemi         [0 24] (derived)   presented notes live in this sub-range of the keyboard
  noteSec / keyClickSec 0.40 / 0.40  duration of the partner's note / a clicked response key
  scaleKeySec/scalePauseSec  0.22 / 0.08   LOW-to-HIGH scale: per-key duration and gap
  harmonics, rampMs, level              timbre of the synthesized tone (fundamental + harmonics, on/off ramp, peak amplitude)

generative sequence (prefs.task) -- same statistics for CHANGEPOINT and ODDBALL subblocks
  hazardRate             0.15        target fraction of trials that are an "event" (shift / stray)
  sigmaNoiseSemi         2           CHANGEPOINT: SD of notes around the hidden mean
  sigmaWalkSemi          2           ODDBALL: SD of one random-walk step of the hidden mean
  latentRangeSemi        [4 20]      the hidden mean stays in this sub-range (keeps events away from the ends)
  minJumpSemi            4           CHANGEPOINT: minimum size of a mean-shift
  minStraySemi           6           ODDBALL: minimum distance of a stray note from the mean
  minSoundsBetweenEvents 2           floor on the gap between events
  maxSoundsBetweenEvents ~13 (derived)  cap on the gap between events (forces an event if exceeded)
  feedbackEventGuard     2           feedback cannot land on an event trial or this many trials after it
  doPredict              true       main blocks: ask for a "next note" prediction on (almost) every trial

training / practice blocks (prefs.training) -- sessionNum 0 only
  stratifiedSlices, perSlice   15, 1      practice notes: 1 random note per slice, 15 slices -> nSoundTrials
  nSoundTrials           15 (derived)     trials per practice block (2 blocks = 30 total)
  doPrediction           false       practice trials ask for a prediction (see nPredictTrialsLastBlock instead)
  nPredictTrialsLastBlock 5          last N trials of practice block 2 also ask for a prediction
  effortMixPct           0.70        fraction of trials at the block's dominant effort level
  doFeedback / nFeedbackTrialsPerSubblock   true / = nSoundTrials   every practice trial shows feedback

main session (prefs.main) -- sessionNum 1 and 2
  nSoundTrialsPerSubblock 55         trials per subblock (2 subblocks per session); matches trialsPerSubblock
                                     in docs/index.html (the online version). master_script.m currently
                                     overrides this to 10 for bench-testing -- remember to remove that
                                     override before a real session
  nFeedbackTrialsPerSubblock 5       random feedback trials per main subblock
  effortMixPct           0.70        fraction of trials at the subblock's dominant effort level
  maxConsecutiveSameEffort 10        cap on consecutive same-effort trials
  includedMainBlockTypes  {CHANGEPOINT, ODDBALL}     which subblock types appear in the main sessions
  mainBlockOrder, effortSubblockOrder               per-subject counterbalancing (set in auditory_paths.m)

scoring (prefs.points, prefs.fdbk)
  points.sigmaSemi       2 (= task.sigmaNoiseSemi)   how fast points fall off with error (see mergedTask_computeScore)
  points.scorePrediction true        also score and show the prediction report on the break screen
  fdbk.semiThresh        2.0         "Good job!" when |report - true| is within this many semitones
  fdbk.perfectThresh     0           "Perfect!" when within this many semitones (0 = exact key)
  fdbk.duration          1.5         seconds the feedback screen is held
  fdbk.replayTrue        true        replay the partner's true note when feedback appears

hardware switches -- set these for the lab computer, not on the Mac
  useHandgrip, useEyeLink, useParallelPort     false / false / false   real hardware on/off
  simulateEffortWhenNoHandgrip   true          fake a squeeze (timed delay) when useHandgrip is false
  skipCalibrationWhenNoHandgrip  true          skip the MVC calibration screens when useHandgrip is false

effort gate / BIOPAC (prefs.*, not namespaced)
  holdMs                 600         hold time above threshold required for a successful squeeze
  squeezeWindowMax       3.0         seconds allowed to reach and hold threshold before the trial fails
  lowThresholdPctOfMVC, highThresholdPctOfMVC   0.10, 0.60   LOW/HIGH thresholds as a fraction of calibrated MVC
  minITIsec              4.0         minimum time between one note onset and the next
  taskBarMaxMode / taskBarMaxFixed   THRESHOLD_HEADROOM / 0.30   how the on-screen effort bar is scaled

audio (prefs.audio)
  sampleRate, channels, volumeScale   44100, 2, 1.0   tone bank / PsychPortAudio stream settings

keyboard response UI (prefs.keyboard)
  startMode              'random'    pointer starts at a random key column each response screen ('center' = middle key)
  minKeysBeforeConfirm   1           CONFIRM is disabled until this many keys have been clicked
  finishSoundOnConfirm   true        let the last clicked key finish playing before leaving the screen

explainer / reminder wording and animation (prefs.sim, prefs.sim.reminder)
  sigma                  = task.sigmaNoiseSemi   bell-curve spread shown in the CHANGEPOINT demo
  cpMu1, cpMu2           8, 16       CHANGEPOINT demo: passage centre before / after the shift
  obStart, obOddball     12, 3       ODDBALL demo: drift start and the stray note
  reminder.*             shorter copies of the above, used by simulation_blockReminder only

-------------------------------------------------------------------------------
2. FUNCTION INDEX -- ONE LINE EACH
-------------------------------------------------------------------------------

TOP-LEVEL SCRIPTS
  auditory_paths.m            paths, per-subject counterbalancing order and result-file names for one subject/session
  auditoryTaskprefs.m         every tunable parameter and piece of wording for the task -- the file you edit
  master_script.m             what you run: sets subjectID/sessionNum, calls auditory_paths/auditoryTaskprefs/run_auditoryTask
  run_auditoryTask.m          the task itself: trial loop, triggers, scoring, saving
  simulation_auditoryTask.m   full pre-task explainer of the two passage styles (run once, right after training)
  simulation_blockReminder.m  short in-task reminder of ONE passage style, shown before its main block
  test_pitch_screens.m        stand-alone try-out of the keyboard screens; no EyeLink/BIOPAC/parallel port/saving

HELPER_FUNCTIONS/
  mergedTask_buildSchedule        builds data.schedule: the ordered practice/main subblocks, effort mix, and (practice) the stratified note list
  mergedTask_buildToneBank        synthesizes all 57 keys (note / key-click / scale versions) once at startup
  mergedTask_cleanup              closes EyeLink, audio, BIOPAC and the screen at the end of a run (or after an abort/error)
  mergedTask_collectKeyResponse   the REPRODUCE/PREDICT keyboard screen: click keys to hear them, CONFIRM to answer
  mergedTask_computeScore         converts |error| in semitones to a 0-100 score (chance = 50, perfect = 100)
  mergedTask_drawFixation         draws a fixation cross
  mergedTask_drawKeyboard         draws one frame of the keyboard (keys, labels, CONFIRM, status text); shared by every keyboard screen
  mergedTask_eventCode            maps an event name + effort/subblock type to its parallel-port trigger code
  mergedTask_generateSequence     generates one subblock's notes (RANDOM / CHANGEPOINT / ODDBALL) on the semitone/key grid
  mergedTask_getKeyboardLayout    pixel geometry of the keyboard, scaled to the current screen
  mergedTask_initDevices          opens the parallel port, audio device + tone bank, and EyeLink/BIOPAC if enabled
  mergedTask_listAudioDevices     prints the available PsychPortAudio playback devices (debugging helper, not called by the task)
  mergedTask_openWindow           opens the PTB window and loads the identity gamma table used for colour matching
  mergedTask_playKeySound         plays one key of the tone bank (note / key click / scale step), optionally at a scheduled time
  mergedTask_playScale            plays the whole keyboard LOW-to-HIGH before every practice block and main subblock
  mergedTask_probeBiopacRate      read-only BIOPAC sampling-rate benchmark (debugging helper, not called by the task)
  mergedTask_readEffortVolt       reads one grip-force sample from the BIOPAC library
  mergedTask_runCalibration       handgrip calibration: baseline rest + 3 max squeezes -> low/high effort thresholds
  mergedTask_runEffortGate        the squeeze-to-threshold loop; plays the partner's note the instant threshold is crossed
  mergedTask_saveSession          atomically saves data to the subject's .mat file (write a temp file, then rename)
  mergedTask_sendTrigger          sends one parallel-port TTL pulse, mirrors it to EyeLink, and logs it in triggerLog
  mergedTask_showBanner           full-screen title/subtitle banner (block / subblock start)
  mergedTask_showEffortCue        the LOW/HIGH squeeze cue screen (image + label) shown before the effort gate
  mergedTask_showIntro            multi-page training instructions (the pianist-duet story, effort, keyboard, points)
  mergedTask_showKeyFeedback      scores a reproduction and, if planned, shows true vs. reported key and replays the note
  mergedTask_showSubblockScore    the score / self-paced break screen shown after every subblock
  mergedTask_waitAndSampleEffort  like mergedTask_waitOrAbort but also samples grip voltage throughout the wait (for continuousEffort)
  mergedTask_waitForSpace         waits for SPACE (debounced), respecting the abort key and a minimum read time
  mergedTask_waitOrAbort          simple interruptible wait; throws error 'User:Abort' if TAB is pressed
  mergedTask_showIntro.asv        stray MATLAB editor autosave file, not a real function -- safe to delete

SIMULATION_FUNCTIONS/ (used by simulation_auditoryTask.m and simulation_blockReminder.m)
  sim_changepoint      "steady passage with sudden shifts" animation: pointer, notes, bell curve, shift arrow
  sim_defaults         all explainer/reminder tunables and wording in one place ('full' vs 'reminder' mode)
  sim_gaussianCurve    draws the bell-curve overlay used by the changepoint animation
  sim_keyOf            nearest key index for a semitone value
  sim_oddball          "wandering passage with stray notes" animation: drift steps plus one one-off stray note
  sim_playNote         plays a semitone value through the task's tone bank (explainer only, not a task trial)
  sim_renderScene      composes and flips one explainer frame (keyboard + curve + dots + arrow + pointer + narration)
  sim_revealNotes      plays a group of notes one at a time, each with a lit key and a lingering dot
  sim_semiX            pixel x-position of a semitone value on the keyboard
  sim_stepArrow        draws a (growing) arrow between two semitone positions, with an optional label
  sim_textScreen       subject-paced title/subtitle/body text screen ("Press SPACE to continue")
