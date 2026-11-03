%% documentAnalysisPipeline.m
%
% Pipeline Documentation Script
% ECG Toolbox — R-Peak and T-Peak Detection
%
% This script documents every analysis step in the ECG pipeline:
%   - what the step does
%   - why it is conducted (physiological / signal-processing rationale)
%   - which function and code section executes it
%
% Run this script to generate a full printed walkthrough alongside a live
% analysis of a synthetic ECG signal.
%
% Entry point for the full pipeline: runEcgAnalysis.m
% -------------------------------------------------------------------------

clearvars; close all; clc;

fprintf('=================================================================\n');
fprintf('  ECG TOOLBOX — ANALYSIS PIPELINE DOCUMENTATION\n');
fprintf('=================================================================\n\n');

% -------------------------------------------------------------------------
% STEP 0: Configuration
% -------------------------------------------------------------------------
fprintf('STEP 0  CONFIGURATION\n');
fprintf('-----------------------------------------------------------------\n');
fprintf('Purpose:\n');
fprintf('  Establish default parameters used throughout the pipeline so\n');
fprintf('  that all functions share the same baseline settings without\n');
fprintf('  hard-coding values in multiple places.\n\n');
fprintf('Parameters defined:\n');
fprintf('  samplingrate  — expected sampling frequency of input signal\n');
fprintf('                  (default: 500 Hz  =>  2 ms per sample).\n');
fprintf('  showPlots     — global switch for visualization outputs.\n\n');
fprintf('Executing code:  ecgPipelineConfig.m\n');
fprintf('  cfg = ecgPipelineConfig();\n\n');

cfg = ecgPipelineConfig();
fprintf('  => samplingrate : %d Hz\n', cfg.samplingrate);
fprintf('  => showPlots    : %d\n\n', cfg.showPlots);

% -------------------------------------------------------------------------
% STEP 1: Input parsing and validation
% -------------------------------------------------------------------------
fprintf('STEP 1  INPUT PARSING AND VALIDATION\n');
fprintf('-----------------------------------------------------------------\n');
fprintf('Purpose:\n');
fprintf('  Accept ECG data in flexible forms (raw numeric vector or a\n');
fprintf('  struct carrying ECG, sampling rate, and time axis) and verify\n');
fprintf('  that the signal meets minimum requirements before any\n');
fprintf('  computation begins.\n\n');
fprintf('Checks performed:\n');
fprintf('  - Input is numeric, nonempty, and a single vector.\n');
fprintf('  - All samples are finite (no NaN / Inf from faulty ADC frames).\n');
fprintf('  - Time axis, if provided, has the same length as the ECG.\n');
fprintf('  - Sampling rate is a positive finite scalar.\n\n');
fprintf('Why validate:\n');
fprintf('  Downstream FFT and peak-detection code assumes a clean,\n');
fprintf('  equally-spaced signal.  Invalid input would produce silent\n');
fprintf('  wrong results without explicit guards.\n\n');
fprintf('Executing code:  runEcgAnalysis.m  ->  localParseInput()\n\n');

fprintf('  Generating synthetic ECG for this walkthrough...\n');
data = generateDemoEcg(1);
fprintf('  => signal length : %d samples  (%.1f s at %d Hz)\n', ...
    numel(data.ecg), numel(data.ecg)/data.samplingrate, data.samplingrate);
fprintf('  => all samples finite: %d\n\n', all(isfinite(data.ecg)));

% -------------------------------------------------------------------------
% STEP 2: Baseline drift removal via FFT
% -------------------------------------------------------------------------
fprintf('STEP 2  BASELINE DRIFT REMOVAL (FFT LOW-CUT FILTER)\n');
fprintf('-----------------------------------------------------------------\n');
fprintf('Purpose:\n');
fprintf('  Remove slow baseline wander from the ECG caused by respiration,\n');
fprintf('  electrode movement, or skin–electrode impedance changes.\n\n');
fprintf('Method:\n');
fprintf('  The signal is transformed to the frequency domain with the FFT.\n');
fprintf('  All spectral bins that correspond to frequencies below 5 Hz are\n');
fprintf('  zeroed out (both the positive and the mirrored negative side).\n');
fprintf('  The corrected signal is recovered with the inverse FFT (real\n');
fprintf('  part only to discard floating-point imaginary residuals).\n\n');
fprintf('Why 5 Hz:\n');
fprintf('  Normal R-R intervals at rest are ~0.6–1.2 s (50–167 bpm).\n');
fprintf('  The fundamental QRS frequency content starts above ~5–8 Hz,\n');
fprintf('  so zeroing below 5 Hz removes drift without attenuating the\n');
fprintf('  QRS complex.\n\n');
fprintf('Executing code:  detectRPeaks.m  ->  FFT section\n');
fprintf('  fresult = fft(ecg);\n');
fprintf('  fresult(1 : round(length(fresult)*5/samplingrate)) = 0;\n');
fprintf('  fresult(end - round(length(fresult)*5/samplingrate) : end) = 0;\n');
fprintf('  corrected = real(ifft(fresult));\n\n');

N  = numel(data.ecg);
fs = data.samplingrate;
fresult = fft(data.ecg);
cutBins = round(N * 5 / fs);
fprintf('  => total FFT bins   : %d\n', N);
fprintf('  => bins zeroed (<5 Hz): 1:%d  and  %d:%d\n\n', ...
    cutBins, N - cutBins, N);

% -------------------------------------------------------------------------
% STEP 3: First-pass windowed local-maximum filter
% -------------------------------------------------------------------------
fprintf('STEP 3  FIRST-PASS WINDOWED LOCAL-MAXIMUM FILTER\n');
fprintf('-----------------------------------------------------------------\n');
fprintf('Purpose:\n');
fprintf('  Coarsely locate all candidate R-peak positions by retaining\n');
fprintf('  only the dominant local maximum within a sliding window whose\n');
fprintf('  width is set to ~571 ms — slightly longer than the refractory\n');
fprintf('  period of the ventricle and the expected minimum R-R interval\n');
fprintf('  at high heart rates.\n\n');
fprintf('Method:\n');
fprintf('  islocalmax() with MinSeparation = half the window width.\n');
fprintf('  All non-maximum samples are set to zero; the rest keep their\n');
fprintf('  original amplitude.\n\n');
fprintf('Why 571 ms:\n');
fprintf('  Corresponds roughly to the minimum heart rate window at\n');
fprintf('  ~105 bpm.  This prevents detecting the same QRS twice while\n');
fprintf('  still allowing broad detection at elevated heart rates.\n\n');
fprintf('Executing code:  detectRPeaks.m  ->  First-pass section\n');
fprintf('  WinSize = floor(samplingrate * 571 / 1000);  %% ~285 samples\n');
fprintf('  filtered1 = localSparseLocalMax(corrected, WinSize);\n\n');

WinSize1 = floor(fs * 571 / 1000);
if rem(WinSize1, 2) == 0, WinSize1 = WinSize1 + 1; end
fprintf('  => first-pass window size: %d samples (%.1f ms)\n\n', ...
    WinSize1, WinSize1 / fs * 1000);

% -------------------------------------------------------------------------
% STEP 4: Amplitude threshold and minimum R-R distance estimation
% -------------------------------------------------------------------------
fprintf('STEP 4  AMPLITUDE THRESHOLD AND R-R DISTANCE ESTIMATION\n');
fprintf('-----------------------------------------------------------------\n');
fprintf('Purpose:\n');
fprintf('  Convert the filtered signal into a binary candidate mask and\n');
fprintf('  estimate the true R-R interval from the first-pass detections\n');
fprintf('  so that the second-pass window can be tuned precisely.\n\n');
fprintf('Method:\n');
fprintf('  The filtered signal is normalised by  max / 7  and thresholded\n');
fprintf('  at 4.  Samples that survive (value >= 4 after normalisation)\n');
fprintf('  represent ~57 %% of the peak amplitude.  The minimum inter-peak\n');
fprintf('  distance (samples) among these candidates is taken as the\n');
fprintf('  provisional R-R interval.\n\n');
fprintf('Why scale factor 7 and threshold 4:\n');
fprintf('  After normalisation the signal spans 0–7.  The threshold 4\n');
fprintf('  (~57 %%) rejects flanks and low-amplitude noise while keeping\n');
fprintf('  true QRS tops.  The factor 7 was empirically tuned for typical\n');
fprintf('  surface ECG amplitude ratios between the QRS peak and T-wave.\n\n');
fprintf('Executing code:  detectRPeaks.m  ->  Threshold section\n');
fprintf('  peaks1 = filtered1 / (max(filtered1) / 7);\n');
fprintf('  peaks1(peaks1 < 4)  = 0;\n');
fprintf('  peaks1(peaks1 >= 4) = 1;\n');
fprintf('  distance = min(diff(find(peaks1)));\n\n');

% -------------------------------------------------------------------------
% STEP 5: Second-pass adaptive local-maximum filter
% -------------------------------------------------------------------------
fprintf('STEP 5  SECOND-PASS ADAPTIVE LOCAL-MAXIMUM FILTER\n');
fprintf('-----------------------------------------------------------------\n');
fprintf('Purpose:\n');
fprintf('  Refine R-peak locations using a window tuned to the actual\n');
fprintf('  heart rate of the recording rather than a fixed worst-case\n');
fprintf('  width.  This improves temporal precision of each R-peak index.\n\n');
fprintf('Method:\n');
fprintf('  A new window size is computed as:\n');
fprintf('    WinSize = max(3,  2 * RRdistance - QRSduration)\n');
fprintf('  where QRSduration is fixed at 40 ms (ceil(0.04 * fs)).\n');
fprintf('  The same localSparseLocalMax filter is applied to the baseline-\n');
fprintf('  corrected signal with the new window, then the amplitude\n');
fprintf('  threshold (>= 4 after /max*7) is applied again.\n\n');
fprintf('Why subtract QRS duration:\n');
fprintf('  The QRS complex itself spans ~40 ms.  Subtracting it from twice\n');
fprintf('  the R-R distance ensures the window is just wide enough to\n');
fprintf('  resolve one beat without merging adjacent QRS complexes.\n\n');
fprintf('Executing code:  detectRPeaks.m  ->  Second-pass section\n');
fprintf('  QRdistance = floor(0.04 * samplingrate);\n');
fprintf('  WinSize    = max(3, 2 * distance - QRdistance);\n');
fprintf('  filtered2  = localSparseLocalMax(corrected, WinSize);\n');
fprintf('  idxRPeak   = find(filtered2 > 0);\n\n');

% -------------------------------------------------------------------------
% STEP 6: R-peak detection — result
% -------------------------------------------------------------------------
fprintf('STEP 6  R-PEAK RESULT\n');
fprintf('-----------------------------------------------------------------\n');
fprintf('Purpose:\n');
fprintf('  Collect the final sample indices of all detected R-peaks.\n');
fprintf('  The R-peak marks the maximum depolarisation of the ventricles\n');
fprintf('  and is the primary timing reference for all subsequent steps.\n\n');
fprintf('Output:\n');
fprintf('  idxRPeak  — 1 x N integer vector of sample indices.\n');
fprintf('Executing code:  detectRPeaks.m  (called from runEcgAnalysis.m)\n');
fprintf('  idxRPeak = detectRPeaks(ecg, samplingrate);\n\n');

idxRPeak = detectRPeaks(data.ecg, data.samplingrate);
fprintf('  => R-peaks detected: %d\n', numel(idxRPeak));
if numel(idxRPeak) >= 2
    rrSec = diff(idxRPeak) / data.samplingrate;
    fprintf('  => mean R-R interval: %.3f s  (%.0f bpm)\n\n', ...
        mean(rrSec), 60 / mean(rrSec));
end

% -------------------------------------------------------------------------
% STEP 7: T-peak search window (RR-adaptive)
% -------------------------------------------------------------------------
fprintf('STEP 7  T-PEAK SEARCH WINDOW (RR-ADAPTIVE)\n');
fprintf('-----------------------------------------------------------------\n');
fprintf('Purpose:\n');
fprintf('  Define a search window between consecutive R-peaks within which\n');
fprintf('  the T-wave peak is expected.  The window scales with the local\n');
fprintf('  RR interval so that fast and slow beats are handled correctly.\n\n');
fprintf('Window per beat i  (RR = R(i+1) - R(i)):\n');
fprintf('  sStart = R(i) + max(80 ms,  0.15 * RR)\n');
fprintf('  sEnd   = R(i) + min(500 ms, 0.55 * RR)\n');
fprintf('  sEnd   = min(sEnd, R(i+1) - 50 ms)        %% guard before next R\n\n');
fprintf('Physiological basis:\n');
fprintf('  T-peak ~ 0.75 * QT, QT ~ 0.4 * sqrt(RR) (Bazett),\n');
fprintf('  so the T-peak lies at ~30-50 %% of RR.\n\n');
fprintf('Why RR-adaptive:\n');
fprintf('  A fixed window (R+50ms ... R(i+1)-400ms) excluded the true T-peak\n');
fprintf('  on short RR (<600ms) and placed it on the S-flank on others.\n\n');
fprintf('Executing code:  detectTPeaks.m  ->  primary window\n\n');

% -------------------------------------------------------------------------
% STEP 8: T-peak detection (max search + refractory + boundary reject + re-search)
% -------------------------------------------------------------------------
fprintf('STEP 8  T-PEAK DETECTION (ROBUST MAX SEARCH)\n');
fprintf('-----------------------------------------------------------------\n');
fprintf('Purpose:\n');
fprintf('  Identify the apex of the T-wave with several safeguards against\n');
fprintf('  artefacts and at-boundary false positives.\n\n');
fprintf('Steps per beat:\n');
fprintf('  1. Primary max() in the RR-adaptive window from step 7.\n');
fprintf('  2. Refractory floor: require T-peak >= R + 120 ms.\n');
fprintf('  3. Boundary reject: if max sits on first/last sample of the\n');
fprintf('     window, the true peak is outside  =>  NaN.\n');
fprintf('  4. Re-search fallback (if primary returned NaN):\n');
fprintf('     retry on [R + 150 ms, min(R + 0.55*RR, R + 400 ms)].\n');
fprintf('  5. Windows narrower than 40 ms  =>  NaN.\n\n');
fprintf('Executing code:  detectTPeaks.m  ->  per-beat loop\n\n');

idxTPeak = detectTPeaks(idxRPeak, data.ecg, data.samplingrate, false);
fprintf('  => T-peaks detected: %d  (expecting <= %d R-peaks)\n\n', ...
    numel(idxTPeak), numel(idxRPeak));

% -------------------------------------------------------------------------
% STEP 9: RT interval computation
% -------------------------------------------------------------------------
fprintf('STEP 9  RT INTERVAL COMPUTATION\n');
fprintf('-----------------------------------------------------------------\n');
fprintf('Purpose:\n');
fprintf('  Compute the time elapsed from each R-peak to its corresponding\n');
fprintf('  T-peak.  This RT interval is a surrogate for the QT interval\n');
fprintf('  and serves as the primary clinical output of the pipeline.\n\n');
fprintf('Clinical relevance:\n');
fprintf('  A prolonged QT (and therefore RT) interval indicates delayed\n');
fprintf('  ventricular repolarisation, which is associated with an\n');
fprintf('  increased risk of ventricular arrhythmia (Torsade de Pointes).\n');
fprintf('  Normal QTc values are < 440 ms in men and < 460 ms in women.\n\n');
fprintf('Method:\n');
fprintf('  pairCount = min(numel(idxRPeak), numel(idxTPeak));\n');
fprintf('  RPeakTime = myTime(idxRPeak(1:pairCount));\n');
fprintf('  TPeakTime = myTime(idxTPeak(1:pairCount));\n');
fprintf('  diffRT    = TPeakTime - RPeakTime;\n\n');
fprintf('Note:\n');
fprintf('  The shorter vector is truncated to the length of the longer to\n');
fprintf('  guarantee a 1-to-1 R-to-T pairing.  Unpaired beats at the end\n');
fprintf('  of a recording (common in practice) are silently dropped.\n\n');
fprintf('Executing code:  computeRtIntervals.m\n');
fprintf('  diffRT = computeRtIntervals(idxRPeak(1:end-1), idxTPeak,\n');
fprintf('                              myTime, doPlot);\n\n');

myTime  = (0:numel(data.ecg)-1) / data.samplingrate;
diffRT  = computeRtIntervals(idxRPeak(1:end-1), idxTPeak, myTime, false);
fprintf('  => RT pairs computed : %d\n', numel(diffRT));
fprintf('  => mean RT interval  : %.4f s  (%.0f ms)\n', ...
    mean(diffRT, 'omitnan'), mean(diffRT, 'omitnan')*1000);
fprintf('  => std  RT interval  : %.4f s\n\n', std(diffRT, 'omitnan'));

% -------------------------------------------------------------------------
% STEP 9b: T-end detection -- Trapezium method (default, true end)
% -------------------------------------------------------------------------
fprintf('STEP 9b  T-END DETECTION -- TRAPEZIUM (DEFAULT, TRUE END)\n');
fprintf('-----------------------------------------------------------------\n');
fprintf('Purpose:\n');
fprintf('  Locate the foot of the descending T-wave (T-end).  This is the\n');
fprintf('  END of electrical systole and is used by the cardiac-phase\n');
fprintf('  step to split systole from diastole.\n\n');
fprintf('Method (Vazquez-Seisdedos et al. 2011):\n');
fprintf('  For every beat, define reference point xR at the end of the\n');
fprintf('  search window.  For every candidate xi between T-peak and xR,\n');
fprintf('  compute the triangular area (T-peak, (xi, ecg(xi)), xR).\n');
fprintf('  T-end = xi maximising that area  =>  the knee where the T-tail\n');
fprintf('  meets the baseline.\n\n');
fprintf('Strengths: robust on noisy T-waves, deterministic, no toolbox.\n\n');
fprintf('Executing code:  detectTEnd.m\n\n');

idxTEnd = detectTEnd(idxTPeak, idxRPeak, data.ecg, data.samplingrate, false);
fprintf('  => Trapezium T-end indices : %d  (NaN: %d)\n\n', ...
    sum(~isnan(idxTEnd)), sum(isnan(idxTEnd)));

% -------------------------------------------------------------------------
% STEP 9c: T-end detection -- Tangent method (clinical CSE standard)
% -------------------------------------------------------------------------
fprintf('STEP 9c  T-END DETECTION -- TANGENT (CSE CLINICAL STANDARD)\n');
fprintf('-----------------------------------------------------------------\n');
fprintf('Purpose:\n');
fprintf('  Provide the classical clinical T-end annotation used in the\n');
fprintf('  CSE / QT databases and most published QT studies.\n\n');
fprintf('Method (Lepeschkin & Surawicz 1952):\n');
fprintf('  1. On the descending limb of the T-wave find the inflection\n');
fprintf('     point (largest negative slope, min(dV/dt)).\n');
fprintf('  2. Build the tangent line at that inflection.\n');
fprintf('  3. Estimate baseline from a ~30 ms median before the next R.\n');
fprintf('  4. T-end = intersection of the tangent with the baseline.\n\n');
fprintf('Strengths: matches clinical conventions.\n');
fprintf('Weakness:  unstable on flat / low-amplitude T-waves.\n\n');
fprintf('Executing code:  detectTEndTangent.m\n\n');

idxTEndTan = detectTEndTangent(idxTPeak, idxRPeak, data.ecg, data.samplingrate, false);
fprintf('  => Tangent T-end indices   : %d  (NaN: %d)\n\n', ...
    sum(~isnan(idxTEndTan)), sum(isnan(idxTEndTan)));

% -------------------------------------------------------------------------
% STEP 9d: T-inflection -- Wavelet method (Martinez 2004)
% -------------------------------------------------------------------------
fprintf('STEP 9d  T-INFLECTION -- WAVELET (MARTINEZ 2004)\n');
fprintf('-----------------------------------------------------------------\n');
fprintf('Purpose:\n');
fprintf('  Locate the INFLECTION point of the T-tail (point of maximum\n');
fprintf('  repolarisation rate).  Note: despite the common label\n');
fprintf('  "T-end", this is the inflection, not the actual end of T --\n');
fprintf('  Martinez 2004 was tuned to match human CSE annotations, which\n');
fprintf('  themselves came from the tangent method.\n\n');
fprintf('Method:\n');
fprintf('  1. Compute MODWT of the ECG with sym4 at level L chosen so the\n');
fprintf('     analysed scale is ~64 ms (~2^4 at fs = 250 Hz).\n');
fprintf('  2. In a post-peak window [T-peak, min(next R - 50ms, +250ms)],\n');
fprintf('     find the modulus maximum of the detail coefficients.\n');
fprintf('  3. T-end candidate = first sample AFTER the maximum where the\n');
fprintf('     wavelet coefficient crosses zero or |w[n]| < 0.25 * |wmax|.\n\n');
fprintf('Executing code:  detectTEndWavelet.m\n\n');

if license('test', 'wavelet_toolbox')
    idxTEndWave = detectTEndWavelet(idxTPeak, idxRPeak, data.ecg, data.samplingrate, false);
    fprintf('  => Wavelet T-inflection    : %d  (NaN: %d)\n\n', ...
        sum(~isnan(idxTEndWave)), sum(isnan(idxTEndWave)));
else
    idxTEndWave = nan(size(idxTEnd));
    fprintf('  => Wavelet Toolbox not available.\n\n');
end

% -------------------------------------------------------------------------
% STEP 9e: Ordering of the three methods (physiological interpretation)
% -------------------------------------------------------------------------
fprintf('STEP 9e  ORDERING OF THE THREE METHODS\n');
fprintf('-----------------------------------------------------------------\n');
fprintf('Expected ordering on the descending T-limb:\n');
fprintf('   T-peak  <  Wavelet (inflection)  <  Tangent  <  Trapezium\n');
fprintf('   |--------- 20 ms ----|------ 100 ms ------|-- 20 ms --|\n\n');
fprintf('Physiological meaning:\n');
fprintf('  - Wavelet   = max repolarisation rate  (max |dV/dt|)\n');
fprintf('  - Tangent   = clinical T-end  (extrapolated tangent)\n');
fprintf('  - Trapezium = biophysical end of repolarisation\n\n');
fprintf('For cardiac-phase analysis (separating systole and diastole) the\n');
fprintf('Trapezium estimate is closest to the true end and is therefore\n');
fprintf('the DEFAULT systole boundary in this pipeline.\n\n');

vv = ~isnan(idxTEnd) & ~isnan(idxTEndTan) & ~isnan(idxTEndWave);
if sum(vv) > 0
    fs = data.samplingrate;
    rW = (idxTEndWave(vv) - idxRPeak(find(vv))) / fs * 1000;
    rTn= (idxTEndTan(vv)  - idxRPeak(find(vv))) / fs * 1000;
    rTr= (idxTEnd(vv)     - idxRPeak(find(vv))) / fs * 1000;
    fprintf('Live measurement on the synthetic signal (n = %d valid beats):\n', sum(vv));
    fprintf('  R -> Wavelet   : %.0f +/- %.0f ms\n', mean(rW),  std(rW));
    fprintf('  R -> Tangent   : %.0f +/- %.0f ms\n', mean(rTn), std(rTn));
    fprintf('  R -> Trapezium : %.0f +/- %.0f ms\n\n', mean(rTr), std(rTr));
end

% -------------------------------------------------------------------------
% STEP 9f: Cross-validation Wavelet vs Trapezium
% -------------------------------------------------------------------------
fprintf('STEP 9f  CROSS-VALIDATION (BLAND-ALTMAN, MAD-BASED)\n');
fprintf('-----------------------------------------------------------------\n');
fprintf('Purpose:\n');
fprintf('  Detect beat-level T-end disagreements between Wavelet and\n');
fprintf('  Trapezium.  A consistent bias is expected (Wavelet locates an\n');
fprintf('  earlier point); only beat-level outliers indicate problems.\n\n');
fprintf('Method:\n');
fprintf('  diff_ms   = (idxWavelet - idxTrapezium) / fs * 1000\n');
fprintf('  medDiff   = median(diff_ms, ''omitnan'')\n');
fprintf('  madSigma  = 1.4826 * median(|diff_ms - medDiff|)\n');
fprintf('  isOutlier = |diff_ms - medDiff| > 3 * madSigma\n\n');
fprintf('Executing code:  compareTEndMethods.m\n\n');

if license('test', 'wavelet_toolbox')
    cmp = compareTEndMethods(idxTEnd, idxTEndWave, data.samplingrate, 3, false);
    fprintf('  => beats compared : %d\n',  cmp.nValid);
    fprintf('  => median bias    : %.1f ms\n', cmp.medianDiff_ms);
    fprintf('  => MAD sigma      : %.1f ms\n', cmp.madSigma_ms);
    fprintf('  => 3-SD outliers  : %d  (%.1f %%)\n\n', cmp.nOutliers, ...
        100*cmp.nOutliers/max(1,cmp.nValid));
end

% -------------------------------------------------------------------------
% STEP 9g: Cardiac-phase normalisation (systole/diastole)
% -------------------------------------------------------------------------
fprintf('STEP 9g  CARDIAC-PHASE NORMALISATION\n');
fprintf('-----------------------------------------------------------------\n');
fprintf('Purpose:\n');
fprintf('  Label every sample as systole or diastole, and assign a phase\n');
fprintf('  in [0, 1] per cardiac cycle.  Phase normalisation lets beats\n');
fprintf('  of different lengths be compared on a common scale (e.g. for\n');
fprintf('  ERP / SCR / pupil-dilation alignment).\n\n');
fprintf('Method:\n');
fprintf('  Cycle k = samples between idxRPeak(k) and idxRPeak(k+1)-1.\n');
fprintf('  phase(n) = linspace(0, 1 - 1/L, L) within cycle of length L.\n');
fprintf('  isSystole(n) = true for n <= boundary(k).  Available choices:\n');
fprintf('    ''rToTPeak''        boundary = T-peak\n');
fprintf('    ''rToTEnd''         boundary = Trapezium T-end   (DEFAULT)\n');
fprintf('    ''rToTEndTangent''  boundary = Tangent T-end\n');
fprintf('    ''rToTEndWavelet''  boundary = Wavelet inflection\n');
fprintf('  The Trapezium default is chosen because it is the closest\n');
fprintf('  approximation to the BIOPHYSICAL end of repolarisation.\n\n');
fprintf('Executing code:  computeCardiacPhase.m\n');
fprintf('  phase = computeCardiacPhase(idxRPeak, boundary, N, fs, false, ecg);\n\n');

% Use Trapezium by default (true end of repolarisation)
boundary = idxTEnd;
boundarySource = 'Trapezium (true end of repolarisation, default)';
phaseRes = computeCardiacPhase(idxRPeak, boundary, numel(data.ecg), ...
                               data.samplingrate, false, data.ecg);
fprintf('  => boundary source        : %s\n', boundarySource);
fprintf('  => mean systole duration  : %.0f ms\n', ...
    1000 * mean(phaseRes.cycleSystole_s, 'omitnan'));
fprintf('  => mean diastole duration : %.0f ms\n', ...
    1000 * mean(phaseRes.cycleDiastole_s, 'omitnan'));
fprintf('  => mean systole fraction  : %.2f\n\n', ...
    mean(phaseRes.cycleSystoleFrac, 'omitnan'));

% -------------------------------------------------------------------------
% STEP 10: Visualization
% -------------------------------------------------------------------------
fprintf('STEP 10  VISUALIZATION\n');
fprintf('-----------------------------------------------------------------\n');
fprintf('Purpose:\n');
fprintf('  Provide a visual quality check of the detection results so that\n');
fprintf('  a clinician or engineer can confirm that R-peaks and T-peaks\n');
fprintf('  are correctly identified before trusting the numeric output.\n\n');
fprintf('Outputs produced (when showPlots = true):\n');
fprintf('  runEcgAnalysis.m:\n');
fprintf('    Figure A — ECG trace with R-peaks (green triangles),\n');
fprintf('               T-peaks (red circles), and T-end (blue squares,\n');
fprintf('               wavelet ground truth when available).\n\n');
fprintf('  computeRtIntervals.m:\n');
fprintf('    Figure B — RT interval time series (top).\n');
fprintf('    Figure C — RR interval time series (bottom).\n\n');
fprintf('  computeCardiacPhase.m:\n');
fprintf('    Figure D — ECG with systole/diastole shading (blue patches\n');
fprintf('               mark systole) and R-peak markers.\n');
fprintf('    Figure E — Normalised cardiac phase (0 = R-peak, 1 = next R).\n\n');
fprintf('Executing code:\n');
fprintf('  runEcgAnalysis.m       %% R / T / T-end overlay plot\n');
fprintf('  computeRtIntervals.m   %% RT and RR time series\n');
fprintf('  computeCardiacPhase.m  %% systole shading + phase trace\n\n');

% -------------------------------------------------------------------------
% STEP 11: Result struct assembly
% -------------------------------------------------------------------------
fprintf('STEP 11  RESULT STRUCT ASSEMBLY\n');
fprintf('-----------------------------------------------------------------\n');
fprintf('Purpose:\n');
fprintf('  Package all computed quantities into a single output struct so\n');
fprintf('  that callers can access any intermediate result without re-\n');
fprintf('  running the pipeline.\n\n');
fprintf('Output fields:\n');
fprintf('  results.idxRPeak    — sample indices of R-peaks\n');
fprintf('  results.idxTPeak    — sample indices of T-peaks\n');
fprintf('  results.diffRT      — RT intervals in seconds (1 per beat)\n');
fprintf('  results.ecg         — input ECG signal (row vector)\n');
fprintf('  results.myTime      — time axis in seconds\n');
fprintf('  results.samplingrate— sampling rate used\n');
fprintf('  results.options     — resolved option struct (from config)\n\n');
fprintf('Executing code:  runEcgAnalysis.m  ->  result struct block\n');
fprintf('  results.idxRPeak = idxRPeak;\n');
fprintf('  results.idxTPeak = idxTPeak;\n');
fprintf('  ...\n\n');

% -------------------------------------------------------------------------
% Summary table
% -------------------------------------------------------------------------
fprintf('=================================================================\n');
fprintf('  PIPELINE STEP SUMMARY\n');
fprintf('=================================================================\n');
fprintf('  %-5s  %-32s  %s\n', 'Step', 'Purpose', 'Executing file');
fprintf('  %s\n', repmat('-', 1, 70));
fprintf('  %-5s  %-32s  %s\n', '0',  'Load default parameters',     'ecgPipelineConfig.m');
fprintf('  %-5s  %-32s  %s\n', '1',  'Parse and validate input',     'runEcgAnalysis.m');
fprintf('  %-5s  %-32s  %s\n', '2',  'FFT baseline drift removal',   'detectRPeaks.m');
fprintf('  %-5s  %-32s  %s\n', '3',  'First-pass local-max filter',  'detectRPeaks.m');
fprintf('  %-5s  %-32s  %s\n', '4',  'Amplitude threshold + RR est.','detectRPeaks.m');
fprintf('  %-5s  %-32s  %s\n', '5',  'Second-pass adaptive filter',  'detectRPeaks.m');
fprintf('  %-5s  %-32s  %s\n', '6',  'Collect R-peak indices',       'detectRPeaks.m');
fprintf('  %-5s  %-32s  %s\n', '7',  'Construct T-wave search windows','detectTPeaks.m');
fprintf('  %-5s  %-32s  %s\n', '8',  'Detect T-peaks by max search', 'detectTPeaks.m');
fprintf('  %-5s  %-32s  %s\n', '9',  'Compute RT intervals (s)',     'computeRtIntervals.m');
fprintf('  %-5s  %-32s  %s\n', '9b', 'T-end Trapezium (default)',    'detectTEnd.m');
fprintf('  %-5s  %-32s  %s\n', '9c', 'T-end Tangent (CSE)',          'detectTEndTangent.m');
fprintf('  %-5s  %-32s  %s\n', '9d', 'T-inflection Wavelet',         'detectTEndWavelet.m');
fprintf('  %-5s  %-32s  %s\n', '9e', 'Ordering of T-end methods',    '(this script)');
fprintf('  %-5s  %-32s  %s\n', '9f', 'Wavelet vs Trapezium check',   'compareTEndMethods.m');
fprintf('  %-5s  %-32s  %s\n', '9g', 'Cardiac-phase normalisation',  'computeCardiacPhase.m');
fprintf('  %-5s  %-32s  %s\n', '10', 'Visualize results',            'runEcgAnalysis.m');
fprintf('  %-5s  %-32s  %s\n', '11', 'Assemble output struct',       'runEcgAnalysis.m');
fprintf('  %s\n\n', repmat('-', 1, 70));

fprintf('  Live results on synthetic sample 1 (30 s, %d Hz):\n', fs);
fprintf('    R-peaks detected : %d\n',   numel(idxRPeak));
fprintf('    T-peaks detected : %d\n',   numel(idxTPeak));
fprintf('    RT pairs         : %d\n',   numel(diffRT));
fprintf('    Mean RT interval : %.1f ms\n\n', mean(diffRT)*1000);
fprintf('=================================================================\n');
fprintf('  Documentation complete.  See readme.txt for usage examples.\n');
fprintf('=================================================================\n');
