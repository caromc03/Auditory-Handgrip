function cfg = ecgPipelineConfig()
% ecgPipelineConfig  Central configuration for all ECG analysis parameters.
%
%   cfg = ecgPipelineConfig()
%
%   This is the SINGLE file to edit when tuning any analysis parameter.
%   Sampling rate is never stored here — it is always inferred directly
%   from the input data file (time vector or fs field).
%
%   Sections
%   --------
%   1. Display
%   2. Systole / diastole separation
%   3. R-peak detection
%   4. T-peak detection
%   5. T-end detection — Trapezium  (Vazquez 2011)
%   6. T-end detection — Tangent    (Lepeschkin / CSE)
%   7. T-end detection — Wavelet    (Martinez 2004)
%   8. Heart-rate tagging
%   9. Paths  (cfg.paths.rawData, cfg.paths.results)

cfg = struct();

%% 1 — Display
cfg.showPlots = true;

%% 2 — Systole / diastole separation
%   Determines which event marks the systole/diastole boundary per beat.
%     'rToTPeak'        — R-peak to T-peak  (quick approximation)
%     'rToTEnd'         — R-peak to T-end (Trapezium, true end)  [default]
%     'rToTEndTangent'  — R-peak to T-end (Tangent / CSE clinical standard)
%     'rToTEndWavelet'  — R-peak to T-inflection (Wavelet, earlier)
cfg.systoleDefinition = 'rToTEnd';

%% 3 — R-peak detection  (detectRPeaks)
cfg.rPeak = struct();
cfg.rPeak.detectorWindow_ms = 571;   % first-pass local-max window length (ms)
cfg.rPeak.refractoryMin_ms  = 200;   % minimum physiological RR; closer pairs keep the taller peak (ms)  [Pan-Tompkins: 200 ms]
cfg.rPeak.ectopicRR_MAD       = 7.0;   % flag beats whose adjacent RR deviates > N × MAD(RR) from recording median
cfg.rPeak.ectopicMinDev_ms    = 200;   % minimum absolute RR deviation (ms) required to flag a beat as ectopic

cfg.rPeak.ectopicRT_MAD       = 3.5;   % flag beats whose RT interval deviates > N × MAD(RT)
cfg.rPeak.ectopicRT_minDev_ms = 50;    % minimum absolute RT deviation (ms) required to flag a beat

%% 4 — T-peak detection  (detectTPeaks) — RR-adaptive search window
cfg.tPeak = struct();
cfg.tPeak.minPostR_ms    = 80;    % minimum offset after R before T can start (ms)
cfg.tPeak.maxPreNextR_ms = 50;    % gap guard before the next R-peak (ms)
cfg.tPeak.absMaxPostR_ms = 500;   % absolute upper limit for slow heart rates (ms)
cfg.tPeak.fracEarly      = 0.15;  % search start at ~15 % of the RR interval
cfg.tPeak.fracLate       = 0.55;  % search end   at ~55 % of the RR interval
cfg.tPeak.refractory_ms  = 120;   % physiological R→T refractory period (ms)
cfg.tPeak.rescueStart_ms = 150;   % re-search fallback window start (ms after R)
cfg.tPeak.rescueLate_ms  = 400;   % re-search fallback window end cap (ms after R)
cfg.tPeak.minWidth_ms    = 40;    % reject beats whose search window is narrower (ms)

%% 5 — T-end detection: Trapezium  (detectTEnd, Vazquez-Seisdedos 2011)
%   Finds the knee of the descending T-limb via maximum trapezium area.
%   This is the default systole boundary because it marks the true end
%   of electrical repolarisation.
cfg.tEnd = struct();
cfg.tEnd.guardEnd_ms    = 50;    % exclude this window before the next R-peak (ms)
cfg.tEnd.xRPostPeak_ms  = 120;   % preferred T-peak → reference point distance (ms)
cfg.tEnd.minPostPeak_ms = 40;    % reject beats narrower than this (ms)

%% 6 — T-end detection: Tangent  (detectTEndTangent, Lepeschkin / CSE)
%   Intersection of the steepest-descent tangent with the isoelectric baseline.
%   This is the classical clinical T-end marker (CSE/QT database standard).
cfg.tEndTangent = struct();
cfg.tEndTangent.pWaveGuard_ms   = 150;  % search ends this far before next R (ms)
cfg.tEndTangent.baselineEnd_ms  = 200;  % baseline window ends this far before next R (ms)
cfg.tEndTangent.baselineWin_ms  = 30;   % baseline estimate window length (ms)
cfg.tEndTangent.maxPostPeak_ms  = 180;  % cap descending-limb search at T+N ms
cfg.tEndTangent.maxPostPeakFrc  = 0.50; % …or at this fraction of T-peak→next-R
cfg.tEndTangent.minPostPeak_ms  = 20;   % minimum search window width (ms)

%% 7 — T-end detection: Wavelet  (detectTEndWavelet, Martinez 2004)
%   MODWT modulus maximum on the descending T-limb.  Technically finds the
%   T-wave INFLECTION point (earlier than the true T-end).
cfg.tEndWavelet = struct();
cfg.tEndWavelet.targetScale_ms  = 64;    % MODWT decomposition scale (ms); level chosen to match this
cfg.tEndWavelet.gamma           = 0.25;  % magnitude decay threshold (fraction of peak value)
cfg.tEndWavelet.guardEnd_ms     = 250;   % exclude window before next R-peak (ms);
                                         %   P-wave onset is ~150–200 ms before R; using
                                         %   250 ms keeps the search window safely clear
                                         %   of P-wave territory at all physiological HRs
                                         %   (worst case 140 bpm → RR ~430 ms, still
                                         %   leaves ~180 ms of T-tail in the window)
cfg.tEndWavelet.postPeakSkip_ms = 30;    % skip after T-peak to avoid QRS bleed-through (ms)
cfg.tEndWavelet.maxPostPeak_ms  = 250;   % search window max extent past T-peak (ms)
cfg.tEndWavelet.minPostPeak_ms  = 20;    % minimum search window width (ms)

%% 8 — Heart-rate tagging  (runStep3_TagHeartRate)
%   Every beat is labelled 1=slow / 2=medium / 3=fast by two methods:
%     tertile  — within-subject balanced thirds (subject-specific thresholds)
%     absolute — fixed bpm edges shared across subjects
cfg.hrTagging = struct();
cfg.hrTagging.smoothWindow_s = 30;        % moving-window length for HR smoothing (s)
cfg.hrTagging.smoothMethod   = 'median';  % 'median' (robust) or 'mean'
cfg.hrTagging.labels         = {'slow', 'medium', 'fast'};
cfg.hrTagging.tertile        = struct('enabled', true);
cfg.hrTagging.absolute       = struct('enabled', true, 'edges', [60 80]);  % bpm cut-offs

%% 9 — Paths
%   rawDataPath — folder that contains raw ECG .mat files.
%   Resolved relative to the toolbox root (one level above this file)
%   so the path is correct regardless of the user's working directory.
toolboxRoot         = fileparts(mfilename('fullpath'));
cfg.paths.rawData   = fullfile(toolboxRoot, 'data', 'raw');
cfg.paths.results   = fullfile(toolboxRoot, 'data', 'results');

%% 10 — Output / saving
%   saveResults — master switch for writing output files to disk.
%   false = run analysis in memory only (default — no files written).
%   true  = save .mat + CSV to cfg.paths.results.
cfg.saveResults = false;

%% 11 — Add all toolbox subfolders to MATLAB path
%   Done here so every entry point (scripts AND functions) gets the full
%   path automatically, without each caller needing its own addpath block.
subfolders = {'detection', 'systole', 'hrgroup', 'hrv', 'erp', 'utils', ...
              fullfile('hrv', 'robust_hrv-main')};
for i = 1:numel(subfolders)
    p = fullfile(toolboxRoot, subfolders{i});
    if isfolder(p) && ~any(strcmp(strsplit(path, pathsep), p))
        addpath(p);
    end
end
addpath(toolboxRoot);

end
