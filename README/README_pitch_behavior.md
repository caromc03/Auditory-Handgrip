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
  analysis/pitch_pilot/group/behavior/   <- made by the scripts: 4 group figures + summary table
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
- **Groups:** people are split only by the limit on keys played per answer, which is read from
  the file itself: `no limit` or `3 tries`. Online and lab runs are not separated.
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

Group (`analysis/pitch_pilot/group/behavior/`): `group_pitch_accuracy.png`,
`group_pitch_perceptual_bias.png`, `group_pitch_prediction_update.png`,
`group_pitch_bias_after_surprise.png` (one dot or thin line = one person, no names, only n),
and `group_pitch_summary.csv` / `.mat` with every number, one row per person.

How to read the two slopes:

- **Pull toward the prediction** (perceptual bias): 0 = the answer is not pulled, 1 = the answer
  sits on the prediction.
- **How far the prediction moved**: 0 = prediction not changed, 1 = moved all the way to the last
  note. Someone who has picked up the two styles follows a shift (CP, near 1) and ignores a
  stray (OB, near 0).

Caution: a person who mostly guesses also gets a positive "pull" slope, because both errors are
measured from the same note (a random-clicking test file gives about 0.3). Look at the accuracy
figure first.

## 5. The functions (`behavioral_pitch/`)

| function | job |
|---|---|
| `pitch_load_participant` | reads one person's files into one common format (uses `pitch_read_csv` for online files and `pitch_read_lab_mat` for lab files) |
| `pitch_pair_trials` | pairs each prediction with the answer of the next round (as `effort_pair_trials` did) |
| `pitch_fit_slope` | straight-line fit with a 95% interval (no toolbox needed) |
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

## 8. Example figures in this package

`examples_made_here/` holds the figures these scripts made from the two first pilot runs when
they were tested (drawn with Octave, so fonts differ a little from MATLAB). There the online run
was given the label P001 and the lab run P002; use whatever numbering you like for your folders.
Your own MATLAB run should give the same pictures and numbers.
