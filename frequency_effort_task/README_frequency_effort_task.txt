frequency_effort_task -- wired first pass (2026-12-07)
=======================================================
The pianist-duet pitch version of auditory_effort_task. Same run order, same EyeLink / BIOPAC /
parallel-port code, same trigger codes and labels (LOCALIZATION_* now marks the REPRODUCE screen),
same timing and saving. What changed is the sound (synthesized notes instead of HRTF wavs) and the
response (keyboard instead of arc).

BEFORE THE FIRST RUN
  1. Put this folder at the path in auditory_paths.m / master_script.m (whichComp 1 = Mac, 2 = lab PC):
     .../handgrip_pupil_integrated/frequency_effort_task
  2. Create the folder  Images  inside it and copy low.png and high.png there (the only pictures used).
  3. Nothing else: no HRTF calibration, no sound files, no playCalibratedHRTF.
  4. master_script as before: sessionNum 0 = training (handgrip calibration, intro, 2 practice blocks of 15
     (30 total), then the explainer), 1 and 2 = main sessions (reminder, 2 subblocks of 55). TAB aborts and saves.
  5. test_pitch_screens still works on its own (full screen; 'windowed', true for a window).

NEW / REPLACED FILES
  auditoryTaskprefs.m            pitch, keyboard, feedback, generator and explainer settings; angle / HRTF / bee settings gone
  auditory_paths.m               no HRTF or sound paths; Images = low.png, high.png; data files keep the _grip_ names
  master_script.m                55 trials x 2 per session, 5 feedback trials; no HRTF step
  run_auditoryTask.m             keyboard trial loop (see TRIAL TABLE below); the scale plays before every subblock;
                                 practice block 2 ends with 5 trials that also predict (one notice before them)
  helper_functions/
    mergedTask_buildToneBank     57 keys synthesized at start-up (replaces loadSoundBank)
    mergedTask_playKeySound      plays one key (replaces playAngleSound); optional scheduled start
    mergedTask_getKeyboardLayout keyboard geometry, scaled to the screen (replaces getArcLayout)
    mergedTask_drawKeyboard      draws the keyboard, labels, CONFIRM, status line
    mergedTask_collectKeyResponse REPRODUCE / PREDICT screen (replaces collectArcResponse)
    mergedTask_showKeyFeedback   feedback on the keyboard (replaces showFeedback)
    mergedTask_playScale         LOW-to-HIGH scale (replaces playSoundSweep)
    mergedTask_generateSequence  changepoint / oddball / random on the key grid (semitones)
    mergedTask_buildSchedule     stratified practice notes; per-trial predictionMask
    mergedTask_computeScore      points in semitones, chance on the key grid
    mergedTask_showSubblockScore "Finding the note" / "Predicting the next note"
    mergedTask_showIntro         5 duet pages, no pictures
    mergedTask_runEffortGate     plays the note at the threshold cross; wording
    mergedTask_initDevices       tone bank instead of the wav bank
  simulation_auditoryTask.m, simulation_blockReminder.m, simulation_functions/
                                 explainer and reminders on the keyboard: lit keys, lingering dots, pointer,
                                 bell curve, arrows; duet wording in sim_defaults.m
  monitor calibrationFiles/colorLumCheck.m   colour table updated to the keyboard elements
  REMOVED: playAngleSound, loadSoundBank, getArcLayout, collectArcResponse, showFeedback, playSoundSweep,
           circdiffDeg, drawMarker, checkSoundMapping, sim_angleXY, sim_baseScene, sim_drawSprite,
           sim_loadSpriteRGBA, sim_playBeeSound, sim_revealBees

UNITS
  keyIdx  integer key 1..57 of the response keyboard (1 = lowest, -2 semitones)
  semi    semitone coordinate: 0 = 220 Hz; presented notes 0..24 (keys 5..53); response keys -2..26
  Hz      220 * 2^(semi/12)

TRIAL TABLE (data.trials), new columns
  soundKeyIdx, soundSemi, soundHz, playedKeyIdx, soundLabel     the partner's note
  latentMeanSemi, latentMeanKeyIdx, hazardTrue, isChangePoint, isOddball, modelTrialType
  perceptualReportKeyIdx, perceptualReportSemi, perceptualErrorSemi (= report - note, positive = higher),
  perceptualAbsErrorSemi, correct (within 2 semitones), reportRT, reportFirstKeyTime, reportFirstKeyIdx,
  nKeysPlayedReport, keysPlayedReport (text), reportStartKeyIdx, reportWindowOnset, reportClickTime
  predictionPlanned, predictionAsked, predictionMade, predictedNextKeyIdx, predictedNextSemi,
  predictionTargetKeyIdx, predictionTargetSemi, predictionErrorSemi (= prediction - next note),
  predictionAbsErrorSemi, predictionRT, predictionFirstKeyTime, predictionFirstKeyIdx,
  nKeysPlayedPrediction, keysPlayedPrediction (text), predictionStartKeyIdx, predictionWindowOnset, predictionClickTime
  pointsReport, pointsPrediction
  data.pitch holds the key grid used; data.subblockSequences(k).sequence.rules holds the generator parameters.
  Log-only trigger rows added: SCALE_START/END_<subblock>, PREDICTION_NOTICE_<subblock>.

NOT DONE YET
  The analysis scripts (analyze_auditory_accuracy, localization_byrun, calibration_angles, merge_sessions, ...)
  still read the angle columns; they are converted in a later pass.
  The keyboard screen's mean luminance vs prefs.task.baselineBgColor has not been measured (colorLumCheck).
  None of this has run in MATLAB yet (syntax-checked only): the first full run will likely need one or two fixes.
