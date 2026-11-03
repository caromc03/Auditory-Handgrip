ECG Toolbox — Quick Start
=========================

REQUIREMENTS
  MATLAB R2023a or newer (base installation).
  Wavelet Toolbox optional — enables the Martinez 2004 T-end method.


HOW TO RUN
----------

1. Add this folder to the MATLAB path (once per session):

      addpath('/path/to/ecgtoolbox/detection')

2. Process your own .mat file — edit FILE_PATH at the top of runFromFile.m,
   then run it (F5 in MATLAB or VS Code):

      run('runFromFile.m')

   This will:
     • auto-detect the ECG signal, time axis, and sampling rate
     • detect R-peaks and T-peaks
     • compute RT and RR intervals
     • flag ectopic beats by timing criteria
     • tag beats as slow / medium / fast (tertile + absolute)
     • detect missed beats
     • save results to results/ as .mat + CSV
     • show an HR summary plot (time series + histogram)

3. Run on any data programmatically:

      data    = struct('ecg', ecgVector, 'samplingrate', 250);
      results = runEcgAnalysis(data, struct('showPlots', true));

4. Run the demo (bundled synthetic ECG):

      runEcgDemo

5. Run regression checks:

      runEcgTests


KEY OUTPUT FIELDS (results struct)
-----------------------------------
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

  Quick recipe — get valid R-peak times for EEG epoching:
    rTimesValid = results.myTime(results.idxRPeakValid);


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
----------
  runFromFile.m         ← start here for your own data
  runEcgAnalysis.m      main analysis orchestrator
  detectRPeaks.m        R-peak detection (HP-5Hz + derivative + squaring + MWI)
  detectTPeaks.m        T-peak detection (RR-adaptive window)
  ecgPipelineConfig.m   all default parameters
  ANALYSIS_PIPELINE.md  full methodology with paper references

