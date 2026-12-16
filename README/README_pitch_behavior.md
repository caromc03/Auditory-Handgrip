# Pitch task: behavior analysis for the pilots

Behavior only (no pupil, effort or EEG). Reads the online version (CSV) and the lab version
(.mat) and makes the same figures for both. `master_handgrip_analysis.m` and the old angle-task
scripts are not changed and not used.

## 1. Where things go

```
handgrip_pupil_integrated/
  master_pitch_behavior.m            <- run this
  effort_auditory_paths.m            <- your file + one new block (see section 6)
  behavioral_pitch/                  <- all new functions (names start with pitch_)
  data/pitch_pilot/P001/behavior/    <- one folder per person, with that person's file(s)
  data/pitch_pilot/P002/behavior/
  analysis/pitch_pilot/P001/behavior/    <- made by the scripts: 6 figures per person
  analysis/pitch_pilot/group/behavior/   <- made by the scripts: 5 group figures + summary table
```

Put each person's file(s) in their folder **with the original file names**:

- online version: the `.csv` the web page downloaded (one file with everything, or the separate
  practice / session files; if a block is in two files, the first file by name is used and the
  script says so);
- lab version: `<id>_grip_training.mat`, `<id>_grip_session1.mat`, `<id>_grip_session2.mat`.

The folder name (P001, P002, ...) is the label used in titles and file names. Do not mix two
people in one folder.

## 2. How to run

Open `master_pitch_behavior.m`, check the four settings at the top, press Run.

| setting | meaning |
|---|---|
| `participants = {}` | everyone found in `data/pitch_pilot`; or a list such as `{'P001','P003'}` |
| `runIndividual` | the six figures of each person |
| `runGroup` | the group figures and the table |
| `showFigures = false` | figures are only saved as PNG; `true` also opens them on screen |

## 3. What is analyzed

- **Main sessions 1 and 2 only.** Practice errors are printed in the Command Window and kept in
  the summary table, but are in no figure.
- Lab runs: only successful rounds in which the note was played once (as in the old scripts).
  The LOW / HIGH effort labels of a lab run are ignored.
- **Group figures show every person** (one line or one marker each) and one mean of all of
  them, not averages of sub-groups. The limit on keys played per answer, which is read from the
  file itself, is shown by the marker: **filled = `3 tries`, open = `no limit`**. Online and lab
  runs are not separated.
- **Errors are always "answer minus true note", in semitones** (this is what the pitch task
  stores). The old angle scripts used true minus answer.
- Changepoint (CP), oddball (OB) and both together are shown side by side everywhere.

## 4. The figures

Per person (`analysis/pitch_pilot/P001/behavior/`):

| file | what it shows |
|---|---|
| `P001_pitch_sequence.png` | the whole run round by round: note played, hidden center, note reproduced, prediction made the round before, shift / stray rounds (replaces the task-sequence figure) |
| `P001_pitch_perceptual_accuracy.png` | note reproduced against note played, and how the errors are spread (final answer and first key played) |
| `P001_pitch_prediction_accuracy.png` | predicted note against the note that came next, and how far the prediction moved after ordinary and after shift / stray rounds |
| `P001_pitch_perceptual_bias.png` | perceptual error against prediction error with fitted lines (ordinary vs shift / stray rounds), for the final answer and for the first key played |
| `P001_pitch_perceptual_bias_slopes.png` | the same slopes with their 95% intervals |
| `P001_pitch_bias_after_surprise.png` | the slope in the rounds after a shift / stray (0 to 4 rounds later) |

Group (`analysis/pitch_pilot/group/behavior/`), no names, only n:

| file | what it shows |
|---|---|
| `group_pitch_accuracy.png` | left: error size of the first key and of the final answer, one line per person; middle: how the errors are spread, first key laid over final answer, everyone together with each person counting equally; right: prediction error in changepoint and oddball |
| `group_pitch_perceptual_bias.png` | ordinary rounds: one fitted line per person (perceptual error against prediction error) and the mean of those lines, for the first key and for the final answer; no single rounds (those are in each person's `P001_pitch_perceptual_bias.png`) |
| `group_pitch_bias_surprise.png` | the pull on ordinary rounds against shift rounds (changepoint) and stray rounds (oddball), one line per person with 95% intervals; top row first key, bottom row final answer |
| `group_pitch_bias_after_surprise.png` | first key only: the pull 0 to 4 rounds after a shift / stray, one thin line per person and the mean; under each point the number of rounds per person |
| `group_pitch_prediction_update.png` | how far the prediction moved after a shift against after a stray, one line per person, with lines at 0 (not moved) and 1 (moved all the way); small panel: ordinary rounds |
| `group_pitch_summary.csv` / `.mat` | every number, one row per person |

The dotted mark "averaging the notes" in the last figure is what a listener who averages the notes
since the last shift would show on ordinary changepoint rounds (about 0.3, from a simulation of the
task's note generator). Change or remove it with `opts.averagingReference` (see `pitch_options`).

How to read the two slopes:

- **Pull toward the prediction** (perceptual bias): 0 = the answer is not pulled, 1 = the answer
  sits on the prediction.
- **How far the prediction moved**: 0 = prediction not changed, 1 = moved all the way to the last
  note. Someone who has picked up the two styles follows a shift (CP, near 1) and ignores a
  stray (OB, near 0).

Caution: a person who mostly guesses also gets a positive "pull" slope, because both errors are
measured from the same note (a random-clicking test file gives about 0.3). Look at the accuracy
figure first.

**The check for this (added 14 December):** every pull slope is also fitted with the note's
position on the keyboard in the fit (`pitch_fit_slope_adjusted`; fields `biasFirstPos_*` and
`biasFinalPos_*` in the table). Answers that are off for another reason (toward the middle of the
keyboard, or falling short of a far note) go with where the note is, so this takes that part out.
If the two slopes agree, the plain one can be trusted. If the second is much smaller, or `nan`,
the plain one cannot. It is printed for each person, shown as an open diamond in
`P001_pitch_perceptual_bias_slopes.png`, written in the panels of the two group pull figures, and
printed as a second table by the group step.

## 4b. Colors

All colors are set in `pitch_style.m`: changepoint deep blue (circles), oddball deep berry
(squares), ordinary rounds grey, first key played ochre, final answer near black. Change a color
there and every figure follows.

## 5. The functions (`behavioral_pitch/`)

| function | job |
|---|---|
| `pitch_load_participant` | reads one person's files into one common format (uses `pitch_read_csv` for online files and `pitch_read_lab_mat` for lab files) |
| `pitch_pair_trials` | pairs each prediction with the answer of the next round (as `effort_pair_trials` did) |
| `pitch_fit_slope` | straight-line fit with a 95% interval (no toolbox needed) |
| `pitch_fit_slope_adjusted` | the same slope with a second variable in the fit (the note's position on the keyboard) |
| `pitch_participant_summary`, `pitch_print_summary` | all numbers of one person; prints them |
| `pitch_plot_sequence`, `pitch_analyze_accuracy`, `pitch_analyze_prediction`, `pitch_analyze_perceptual_bias`, `pitch_analyze_bias_after_surprise` | the six figures |
| `pitch_group_behavior` | group figures and table |
| `pitch_list_participants`, `pitch_participant_paths`, `pitch_options`, `pitch_style` | list of people, paths per person, settings, colors |
| `pitch_new_figure`, `pitch_save_figure`, `pitch_panel_position`, `pitch_figure_title`, `pitch_legend_row`, `pitch_count_points` | small drawing helpers |

Every analysis function can also be called alone, like the old ones:
`paths = effort_auditory_paths('P001'); pitch_analyze_accuracy(paths);`

## 6. The change in `effort_auditory_paths.m`

The file in this package is your copy from 13 December with one block of 12 lines added before
`%% Subject list for group-average analysis` (`paths.pitch.*`). Nothing else is changed. If you
have edited your file since, paste that block into your own file instead of replacing it.

## 7. What was checked, and what was not

- 358 numbers (all summary values of both people) were compared with a separate calculation in Python on the two real
  pilot runs: identical.
- All functions were run with GNU Octave (a free MATLAB look-alike) on the real online file, the
  real lab run and test files (three-tries file, practice-only file, separate files per session,
  the same file twice, one session only, empty folder), and every figure was looked at.
- All files pass a MATLAB syntax check.
- **Not run in MATLAB itself** (not available where the code was written). `pitch_read_lab_mat`
  could not be run at all, because Octave cannot open MATLAB table files; it was tested through a
  copy of the same data. The first run on your computer is the real test. Numbers to compare with
  the table the master prints at the end:

| run | practice error | error CP / OB / both | pull, ordinary rounds: final / first key | prediction moved after shift / after stray |
|---|---|---|---|---|
| online run (file `sub004_pitch_online_all_20261211_132506.csv`) | 0.68 | 0.66 / 0.57 / 0.62 | 0.076 / 0.257 | 0.93 / 0.11 |
| lab run (files `sub002_grip_*.mat`, 10 December) | 0.36 | 0.28 / 0.37 / 0.33 | 0.016 / 0.316 | 0.91 / 1.00 |

**Changes of 14 December (group figures, colors, check slope).** Tested with Octave on six
simulated participants in the online file format (two without a limit, four with 3 tries), because
the real data files were not available where the code was changed:

- the 135 numbers per person that the earlier version already made are unchanged (largest
  difference 0);
- the new check slope and its interval agree with a separate least-squares calculation in Python
  (288 numbers, largest difference 5e-7, the rounding of the table);
- the group step was also run with one person, with two people without a limit, and with a person
  who has only one style plus a practice-only file; every figure was looked at;
- **not run in MATLAB**, and not on the real files. Your first run is the real test: the first
  table the group step prints must show the same numbers as before the change.

## 8. Example figures in this package

`examples_SIMULATED_not_real_data/` holds the five group figures and one person's six figures as
these scripts drew them from six SIMULATED participants (drawn with Octave, so fonts differ a
little from MATLAB). They only show what the figures look like; they are not results.
