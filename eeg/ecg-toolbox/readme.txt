ECG Toolbox — Quick Start
=========================

REQUIREMENTS
  MATLAB R2023a or newer (base installation).
  Wavelet Toolbox optional — enables the Martinez 2004 T-end method.
  Statistics and Machine Learning Toolbox optional — enables Wilcoxon
    rank-sum and Kruskal-Wallis tests in the ERP analysis (permutation
    test fallback used automatically when absent).


HOW TO RUN

1. No manual addpath needed — ecgPipelineConfig.m adds all subfolders
   automatically when any entry point is run.

2. Process your own .mat file — edit FILE_NAME at the top of runAnalysis.m,
   then run it (F5 in MATLAB or VS Code):

      run('runAnalysis.m')

   This will:
     • auto-detect the ECG signal, time axis, and sampling rate
     • detect R-peaks and T-peaks (three T-end methods)
     • compute RT, RR, and TT intervals
     • flag ectopic beats by timing criteria
     • detect missed beats
     • classify cardiac phase (systole / diastole)
     • tag beats as slow / medium / fast (tertile + absolute thresholds)
     • compute full HRV metrics (time, frequency, nonlinear, Poincaré)
     • save results to data/results/ as .mat + CSV
     • show an HR summary plot

3. Run on any data programmatically:

      data    = struct('ecg', ecgVector, 'samplingrate', 250);
      results = runEcgAnalysis(data, struct('showPlots', true));

4. Compare cardiac parameters across experimental conditions (ERP analysis):

      % Convert a beat-level condition table to the conditions struct:
      conditions = beatTableToConditions(beatTimes, condLabels, blockNums);

      % Run the ERP analysis:
      opts       = struct('epochPre_s', 0.2, 'epochPost_s', 0.6, ...
                          'showPlots', true, 'alpha', 0.05);
      erpResults = runErpAnalysis(results, conditions, opts);

      % Or run the demo:
      run('erp/runErpDemo.m')

5. Run regression checks:

      runEcgTests


FOLDER STRUCTURE
----------------
      detection/   — R/T-peak, T-end, missed beat detection
      systole/     — cardiac phase computation
      hrgroup/     — heart-rate banding/tagging
      hrv/         — HRV metrics (time, freq, nonlinear, Poincaré)
      hrv/archive/ — legacy/unused HRVAS scripts
      erp/         — condition-based ERP and statistical comparison
      utils/       — file I/O helpers (loadEcgFile, saveEcgResults)
      data/raw/    — input .mat files  (git-ignored)
      data/results/— output .mat and .csv files  (git-ignored)


MASTER ENTRY POINTS
-------------------
      runAnalysis.m            — full pipeline from file  (edit FILE_NAME)
      runAnalysisFromVector.m  — full pipeline from raw ECG vector
      erp/runErpDemo.m         — ERP condition comparison demo


KEY OUTPUT FIELDS (results struct from runEcgAnalysis)
------------------------------------------------------
  idxRPeak        R-peak sample indices  (1 × M)
  idxTPeak        T-peak sample indices  (1 × M-1, NaN where missing)
  idxRPeakValid   R-peak indices for valid (non-ectopic) beats only
  idxTPeakValid   T-peak indices where beat is valid AND detection succeeded
  diffRR          RR intervals in seconds  (NaN for ectopic pairs)
  diffRT          RT intervals in seconds  (NaN for ectopic beats)
  isEctopicBeat   logical — exclude these beats from statistics
  isValidBeat     logical — ~isEctopicBeat  (use this as your analysis mask)
  beatTagTertile  HR band per beat  (1=slow / 2=medium / 3=fast / NaN)
  beatTagAbsolute HR band per beat using fixed bpm thresholds
  isSystole       per-sample systole label (logical)
  phase           per-sample cardiac phase 0 → 1
  hrv             nested struct — .time .freq .nonlinear .poincare

  Quick recipe — get valid R-peak times for EEG epoching:
    rTimesValid = results.myTime(results.idxRPeakValid);


KEY OUTPUT FIELDS (erpResults struct from runErpAnalysis)
---------------------------------------------------------
  erp(c).label         condition name
  erp(c).nBeats        number of valid beats assigned to condition c
  erp(c).meanWave      mean baseline-corrected ECG epoch (1 × nSamples)
  erp(c).semWave       standard error of mean epoch
  erp(c).timeAxis_s    time axis relative to R-peak (s)
  erp(c).rr_ms         per-beat RR intervals (ms)
  erp(c).rt_ms         per-beat RT intervals (ms)
  erp(c).hr_bpm        per-beat instantaneous heart rate (bpm)
  erp(c).systoleFrac   per-beat systole fraction
  stats(p).param       parameter name
  stats(p).p           p-value (Kruskal-Wallis or Wilcoxon)
  stats(p).h           significant at alpha (logical)
  stats(p).groupMeans  mean per condition


TUNABLE PARAMETERS  (ecgPipelineConfig.m)
------------------------------------------
  rPeak.detectorWindow_ms   first-pass window (default 571 ms)
  rPeak.refractoryMin_ms    minimum RR accepted (default 200 ms)
  rPeak.ectopicRR_MAD       RR-deviation threshold in MADs (default 7.0)
  rPeak.ectopicMinDev_ms    absolute RR floor for ectopic flag (default 200 ms)
  rPeak.ectopicRT_MAD       RT-deviation threshold in MADs (default 3.5)
  rPeak.ectopicRT_minDev_ms absolute RT floor for ectopic flag (default 50 ms)
  systoleDefinition         'rToTEnd' (default) or 'rToTPeak'


KEY FILES
---------
      runAnalysis.m               — master script (file input)
      runAnalysisFromVector.m     — master script (vector input)
      runEcgAnalysis.m            — pipeline orchestrator
      ecgPipelineConfig.m         — all default parameters + path setup
      hrv/runStep4_ComputeHRV.m   — HRV metrics
      erp/runErpAnalysis.m        — ERP condition comparison (main function)
      erp/plotErpResults.m        — ERP figures (waveforms + parameter boxplots)
      erp/beatTableToConditions.m — convert beat-level table to conditions struct
      erp/runErpDemo.m            — ERP demo script
      ANALYSIS_PIPELINE.md        — full methodology with paper references


