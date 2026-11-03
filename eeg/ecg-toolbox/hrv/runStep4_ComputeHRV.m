function hrv = runStep4_ComputeHRV(results, opts)
% runStep4_ComputeHRV  Full HRV analysis from a cleaned ECG pipeline results struct.
%
%   hrv = runStep4_ComputeHRV(results)
%   hrv = runStep4_ComputeHRV(results, opts)
%
%   Takes the output of runEcgAnalysis, which already has ectopic / noisy
%   beats flagged via isValidBeat, and computes four families of HRV metrics
%   from the clean consecutive NN (normal–normal) interval series.
%
%   Time-domain
%   -----------
%   meanRR_s, medianRR_s, minRR_s, maxRR_s
%   SDNN_ms   — std of all NN intervals (global variability)
%   RMSSD_ms  — root mean square of successive differences (vagal tone)
%   NNx       — count of successive differences > threshold (default 50 ms)
%   pNN50     — NNx as % of all successive differences
%   meanHR_bpm, sdHR_bpm
%
%   Poincaré
%   --------
%   SD1_ms    — short-term beat-to-beat variability (≈ RMSSD / √2)
%   SD2_ms    — long-term variability
%   ratio     — SD1 / SD2 (autonomic balance)
%
%   Frequency-domain  (requires Signal Processing Toolbox)
%   ----------------
%   Lomb-Scargle periodogram — works directly on the unevenly sampled NN
%   series after ectopic removal, no resampling or interpolation needed.
%   VLF_ms2, LF_ms2, HF_ms2    — band power in ms²
%   LF_norm, HF_norm            — normalised to LF+HF total (nu)
%   LF_HF                       — LF/HF ratio (sympathovagal balance)
%   peakVLF_Hz, peakLF_Hz, peakHF_Hz — peak frequency per band
%   psd_ms2Hz, psd_f_Hz         — full one-sided PSD for plotting
%
%   Nonlinear
%   ---------
%   SampEn    — Sample Entropy (complexity / regularity)
%
%   Inputs
%   ------
%   results   struct from runEcgAnalysis (must contain idxRPeak, myTime,
%             isValidBeat)
%   opts      optional struct:
%     .nnsThreshold_ms   threshold for NNx / pNNx (default 50)
%     .VLF               [fLo fHi] Hz  (default [0.003 0.04])
%     .LF                [fLo fHi] Hz  (default [0.04  0.15])
%     .HF                [fLo fHi] Hz  (default [0.15  0.40])
%     .nfft              Lomb frequency grid points (default 4096)
%     .sampen_m          SampEn template length (default 2)
%     .sampen_r          SampEn tolerance in SD units (default 0.2)
%     .showPlots         plot Poincaré scatter + PSD (default false)
%     .csi_wind_s        sliding window length in seconds for CSI/CPI (default 15)
%     .csi_method        covariance method: 'exact'|'approximate'|'robust'|'95%'
%                        (default 'exact'; 'robust' recommended for noisy data)
%
%   Output
%   ------
%   hrv struct with fields: nBeats, time, poincare, freq, nonlinear, autonomic, opts

if nargin < 2, opts = struct(); end
opts = localDefaultOpts(opts);

% =========================================================================
% Extract clean NN series
% =========================================================================
rTimes = results.myTime(results.idxRPeak);   % R-peak times (s), length M
iv     = results.isValidBeat(:).';           % 1 x M

% NN interval for pair (k, k+1) — NaN when either endpoint is invalid
rrAll     = diff(rTimes);                    % 1 x M-1
validPair = iv(1:end-1) & iv(2:end);
rrAll(~validPair) = NaN;
tAll      = rTimes(2:end);                   % timestamp of later R-peak

% Drop NaN gaps → clean contiguous NN series
keep   = ~isnan(rrAll);
nn     = rrAll(keep) * 1000;   % ms
t_nn   = tAll(keep);           % s (used for Lomb-Scargle)
nBeats = numel(nn);

hrv        = struct();
hrv.nBeats = nBeats;
hrv.opts   = opts;

if nBeats < 4
    warning('computeHRV:tooFewBeats', ...
        'Only %d valid NN intervals — HRV metrics unreliable (need >= 4).', nBeats);
end

% =========================================================================
% 1. Time-domain HRV
% =========================================================================
succD  = diff(nn);                                   % successive differences (ms)
hrBpm  = 60 ./ (nn / 1000);                          % instantaneous HR (bpm)
thr    = opts.nnsThreshold_ms;
nnx    = sum(abs(succD) > thr);
pnnx   = 100 * nnx / max(1, numel(succD));

td = struct();
td.meanRR_s   = mean(nn) / 1000;
td.medianRR_s = median(nn) / 1000;
td.minRR_s    = min(nn)  / 1000;
td.maxRR_s    = max(nn)  / 1000;
td.SDNN_ms    = std(nn);
td.RMSSD_ms   = sqrt(mean(succD.^2));
td.NNx        = nnx;
td.pNN50      = pnnx;     % labelled pNN50 regardless of threshold
td.meanHR_bpm = mean(hrBpm);
td.sdHR_bpm   = std(hrBpm);

hrv.time = td;

% =========================================================================
% 2. Poincaré
% =========================================================================
%   SD1 = short-term variability (sensitive to beat-to-beat changes)
%   SD2 = long-term variability  (reflects slower autonomic rhythms)
if nBeats >= 3
    sd1 = sqrt(0.5 * var(succD));
    sd2 = sqrt(max(0, 2 * var(nn) - 0.5 * var(succD)));
    pc = struct('SD1_ms', sd1, 'SD2_ms', sd2, 'ratio', sd1 / max(sd2, eps));
else
    pc = struct('SD1_ms', NaN, 'SD2_ms', NaN, 'ratio', NaN);
end
hrv.poincare = pc;

% =========================================================================
% 3. Frequency-domain (Lomb-Scargle)
% =========================================================================
fq = localEmptyFreq();
if nBeats >= 30
    if license('test', 'signal_toolbox')
        fq = localLombScargle(nn, t_nn, opts);
    else
        warning('computeHRV:noSignalToolbox', ...
            'Signal Processing Toolbox not available — skipping frequency-domain HRV.');
    end
end
hrv.freq = fq;

% =========================================================================
% 4. Nonlinear — Sample Entropy
% =========================================================================
nl = struct('SampEn', NaN);
if nBeats >= 30
    try
        nl.SampEn = localSampEn(nn, opts.sampen_m, opts.sampen_r);
    catch ME
        warning('runStep4_ComputeHRV:SampEnFailed', ...
            'Sample Entropy computation failed (%s) — returning NaN.', ME.message);
    end
end
hrv.nonlinear = nl;

% =========================================================================
% 5. Autonomic indices — CSI (Cardiac Sympathetic) & CPI (Cardiac Parasympathetic)
%    Method: Candia-Rivera et al. 2023, doi:10.1101/2023.11.18.567211
%    Uses sliding-window Poincaré SD1/SD2 + CCD distance.
%    k_s = 1, k_p = 10 (paper-recommended defaults).
%    Requires IBI in seconds; we convert from ms here.
% =========================================================================
au = struct('CSI', [], 'CPI', [], 'CSI_HR', [], 'CPI_HR', [], ...
            'CSI_HRV', [], 'CPI_HRV', [], 'time', [], ...
            'wind_s', opts.csi_wind_s, 'method', opts.csi_method);

minBeatsForCSI = 10;   % need at least a few beats inside the first window
ibi_s = nn(:).' / 1000;   % convert ms → s (row vector)

if nBeats >= minBeatsForCSI && (t_nn(end) - t_nn(1)) > opts.csi_wind_s
    try
        res = compute_rCSI_rCVI_type(ibi_s, t_nn(:).', opts.csi_wind_s, opts.csi_method);
        au.CSI     = res.CSI;      % rCSI = HR component + HRV component
        au.CPI     = res.CVI;      % rCVI = CPI (cardiac parasympathetic index)
        au.CSI_HR  = res.CSI_HR;   % HR contribution to CSI
        au.CPI_HR  = res.CVI_HR;   % HR contribution to CPI
        au.CSI_HRV = res.CSI_HRV;  % HRV contribution to CSI
        au.CPI_HRV = res.CVI_HRV;  % HRV contribution to CPI
        au.time    = res.time;
    catch ME
        warning('runStep4_ComputeHRV:CSI_Failed', ...
            'CSI/CPI computation failed (%s). Method "%s" may require extra toolboxes.', ...
            ME.message, opts.csi_method);
    end
else
    warning('runStep4_ComputeHRV:CSI_TooShort', ...
        'Recording too short for CSI/CPI (need > %.0f s, have %.0f s).', ...
        opts.csi_wind_s, t_nn(end) - t_nn(1));
end
hrv.autonomic = au;

% =========================================================================
% 6. Optional plots
% =========================================================================
if opts.showPlots
    localPlot(nn, t_nn, hrv, opts);
    if ~isempty(au.CSI)
        localPlotAutonomic(au);
    end
end

% =========================================================================
% Summary to console
% =========================================================================
fprintf('  HRV: RR=%.3fs  HR=%.1fbpm  SDNN=%.1fms  RMSSD=%.1fms  SD1=%.1f  SD2=%.1f', ...
    td.meanRR_s, td.meanHR_bpm, td.SDNN_ms, td.RMSSD_ms, pc.SD1_ms, pc.SD2_ms);
if ~isnan(fq.LF_ms2)
    fprintf('  LF/HF=%.2f', fq.LF_HF);
end
if ~isempty(au.CSI)
    fprintf('  CSI=%.2f  CPI=%.2f', mean(au.CSI), mean(au.CPI));
end
fprintf('\n');

end

% =========================================================================
% Local helpers
% =========================================================================

function opts = localDefaultOpts(opts)
    if ~isfield(opts, 'nnsThreshold_ms'), opts.nnsThreshold_ms = 50;           end
    if ~isfield(opts, 'VLF'),             opts.VLF             = [0.003 0.04]; end
    if ~isfield(opts, 'LF'),              opts.LF              = [0.04  0.15]; end
    if ~isfield(opts, 'HF'),              opts.HF              = [0.15  0.40]; end
    if ~isfield(opts, 'nfft'),            opts.nfft            = 4096;         end
    if ~isfield(opts, 'sampen_m'),        opts.sampen_m        = 2;            end
    if ~isfield(opts, 'sampen_r'),        opts.sampen_r        = 0.2;          end
    if ~isfield(opts, 'showPlots'),       opts.showPlots       = false;        end
    if ~isfield(opts, 'csi_wind_s'),      opts.csi_wind_s      = 15;           end
    if ~isfield(opts, 'csi_method'),      opts.csi_method      = 'exact';      end
end

function fq = localEmptyFreq()
    fq = struct('VLF_ms2', NaN, 'LF_ms2', NaN, 'HF_ms2', NaN, ...
                'LF_norm', NaN, 'HF_norm', NaN, 'LF_HF',   NaN, ...
                'peakVLF_Hz', NaN, 'peakLF_Hz', NaN, 'peakHF_Hz', NaN, ...
                'psd_ms2Hz', [], 'psd_f_Hz', []);
end

% -------------------------------------------------------------------------
function fq = localLombScargle(nn, t_nn, opts)
% Lomb-Scargle PSD of the NN series.
% nn    — NN intervals in ms (already NaN-stripped, so unevenly spaced in
%         physiological time because ectopic gaps were removed)
% t_nn  — time stamps of each NN interval (s, time of the later R-peak)

    fq = localEmptyFreq();

    % Detrend before spectral estimation (removes mean + slow drift that
    % would otherwise inflate VLF and bleed into LF)
    nn_dt = detrend(nn(:), 'linear');

    % Frequency axis: 0 Hz to HF upper limit, opts.nfft points
    fMax = opts.HF(2) * 1.2;
    f    = linspace(0, fMax, opts.nfft)';
    f    = f(f > 0);   % plomb requires positive frequencies

    % plomb returns normalised power (area = 1 when normalised).
    % Scale to ms²/Hz by multiplying by variance and normalising by df.
    [pxx, f_out] = plomb(nn_dt, t_nn, f, 'normalized');

    % Convert to one-sided PSD in ms²/Hz
    df      = mean(diff(f_out));
    totalPow = var(nn);                    % total power in ms²
    psd     = pxx * totalPow / max(sum(pxx) * df, eps);  % ms²/Hz

    % Band power via trapezoidal integration
    fq.VLF_ms2    = localBandPower(f_out, psd, opts.VLF);
    fq.LF_ms2     = localBandPower(f_out, psd, opts.LF);
    fq.HF_ms2     = localBandPower(f_out, psd, opts.HF);
    fq.peakVLF_Hz = localPeakFreq(f_out, psd, opts.VLF);
    fq.peakLF_Hz  = localPeakFreq(f_out, psd, opts.LF);
    fq.peakHF_Hz  = localPeakFreq(f_out, psd, opts.HF);

    % Normalised units (nu): LF and HF relative to LF+HF (excludes VLF)
    lfhf_total = fq.LF_ms2 + fq.HF_ms2;
    if lfhf_total > 0
        fq.LF_norm = 100 * fq.LF_ms2 / lfhf_total;
        fq.HF_norm = 100 * fq.HF_ms2 / lfhf_total;
    end
    fq.LF_HF = fq.LF_ms2 / max(fq.HF_ms2, eps);

    fq.psd_ms2Hz = psd(:).';
    fq.psd_f_Hz  = f_out(:).';
end

function p = localBandPower(f, psd, band)
    mask = f >= band(1) & f <= band(2);
    if sum(mask) < 2, p = NaN; return; end
    p = trapz(f(mask), psd(mask));
end

function fp = localPeakFreq(f, psd, band)
    mask = f >= band(1) & f <= band(2);
    if ~any(mask), fp = NaN; return; end
    [~, loc] = max(psd(mask));
    fb = f(mask);
    fp = fb(loc);
end

% -------------------------------------------------------------------------
function se = localSampEn(nn, m, r_frac)
% Sample Entropy: complexity measure of the NN series.
%   m      — template length (default 2)
%   r_frac — tolerance as fraction of std(nn) (default 0.2)
%
% Algorithm: Richman & Moorman 2000 (Am J Physiol).
%
% SampEn = -ln(A / B)
%   B = # template pairs of length m   that match within r
%   A = # template pairs of length m+1 that match within r
%
% Uses a vectorised distance computation for speed.

    nn  = nn(:);
    r   = r_frac * std(nn);
    N   = numel(nn);
    A   = 0;
    B   = 0;

    for i = 1:N - m
        % Templates starting at i, compared with all j > i
        xi   = nn(i : i + m - 1);      % 1 x m
        rest = (i + 1 : N - m)';        % indices of comparison templates

        if isempty(rest), break; end

        % Max absolute distance across template positions (Chebyshev metric)
        dists = max(abs(bsxfun(@minus, nn(bsxfun(@plus, rest, 0:m-1)), xi.')), [], 2);
        matchB = dists < r;
        B = B + sum(matchB);

        % Extend to length m+1 for A count
        idxB = rest(matchB);
        if ~isempty(idxB) && (i + m <= N)
            % Guard: only keep idxB values where idxB+m is within bounds
            idxB = idxB(idxB + m <= N);
            if ~isempty(idxB)
                extDist = abs(nn(idxB + m) - nn(i + m));
                A = A + sum(extDist < r);
            end
        end
    end

    if B == 0
        se = Inf;
    else
        se = -log(A / B);
    end
end

% -------------------------------------------------------------------------
function localPlot(nn, t_nn, hrv, opts)

    figure('Name', 'HRV analysis', 'Position', [100 100 1200 700]);

    % --- Panel 1: Poincaré scatter ---
    ax1 = subplot(2, 3, 1);
    hold(ax1, 'on'); grid(ax1, 'on'); box(ax1, 'on');
    scatter(ax1, nn(1:end-1), nn(2:end), 12, [0.2 0.5 0.8], 'filled', ...
        'MarkerFaceAlpha', 0.6);
    % SD1 / SD2 ellipse
    if ~isnan(hrv.poincare.SD1_ms)
        mnRR = mean(nn);
        % Draw a 2-sigma ellipse (semi-axes = 2×SD) to enclose ~86% of the data.
        % SD2 is the semi-axis ALONG the identity line (45°), SD1 is perpendicular.
        localDrawEllipse(ax1, mnRR, mnRR, 2*hrv.poincare.SD2_ms, 2*hrv.poincare.SD1_ms);
    end
    xlabel(ax1, 'RR_n (ms)'); ylabel(ax1, 'RR_{n+1} (ms)');
    title(ax1, sprintf('Poincaré   SD1=%.1f ms  SD2=%.1f ms', ...
        hrv.poincare.SD1_ms, hrv.poincare.SD2_ms));
    axis(ax1, 'equal');

    % --- Panel 2: NN tachogram ---
    ax2 = subplot(2, 3, 2);
    hold(ax2, 'on'); grid(ax2, 'on'); box(ax2, 'on');
    plot(ax2, t_nn, nn, 'Color', [0.3 0.3 0.3], 'LineWidth', 0.8);
    xlabel(ax2, 'Time (s)'); ylabel(ax2, 'NN interval (ms)');
    title(ax2, sprintf('Tachogram   SDNN=%.1f ms  RMSSD=%.1f ms', ...
        hrv.time.SDNN_ms, hrv.time.RMSSD_ms));

    % --- Panel 3: NN histogram ---
    ax3 = subplot(2, 3, 3);
    hold(ax3, 'on'); grid(ax3, 'on'); box(ax3, 'on');
    histogram(ax3, nn, 32, 'FaceColor', [0.4 0.6 0.9], 'EdgeColor', 'none');
    xline(ax3, mean(nn), 'r--', 'LineWidth', 1.5, 'Label', 'mean');
    xlabel(ax3, 'NN interval (ms)'); ylabel(ax3, 'Count');
    title(ax3, 'NN distribution');

    % --- Panel 4: PSD ---
    ax4 = subplot(2, 3, [4 5 6]);
    hold(ax4, 'on'); grid(ax4, 'on'); box(ax4, 'on');
    if ~isempty(hrv.freq.psd_f_Hz)
        f   = hrv.freq.psd_f_Hz;
        psd = hrv.freq.psd_ms2Hz;
        % Shade bands
        localShadeBand(ax4, f, psd, opts.VLF, [0.90 0.85 1.00], 'VLF');
        localShadeBand(ax4, f, psd, opts.LF,  [0.80 0.90 1.00], 'LF');
        localShadeBand(ax4, f, psd, opts.HF,  [0.80 1.00 0.85], 'HF');
        plot(ax4, f, psd, 'Color', [0.15 0.15 0.15], 'LineWidth', 1.2);
        xlabel(ax4, 'Frequency (Hz)'); ylabel(ax4, 'PSD (ms²/Hz)');
        title(ax4, sprintf('Lomb-Scargle PSD   LF=%.1f ms²  HF=%.1f ms²  LF/HF=%.2f', ...
            hrv.freq.LF_ms2, hrv.freq.HF_ms2, hrv.freq.LF_HF));
        legend(ax4, 'VLF', 'LF', 'HF', 'Location', 'best');
        xlim(ax4, [0 opts.HF(2) * 1.05]);
    else
        text(ax4, 0.5, 0.5, 'Frequency-domain HRV not computed', ...
            'Units', 'normalized', 'HorizontalAlignment', 'center');
    end

    sgtitle(sprintf('HRV — %d NN intervals  |  mean RR %.3f s  |  SampEn %.3f', ...
        hrv.nBeats, hrv.time.meanRR_s, hrv.nonlinear.SampEn), 'FontWeight', 'bold');
end

function localDrawEllipse(ax, cx, cy, a, b)
% Draw the Poincaré SD1/SD2 ellipse (45° rotated).
%   a — semi-axis ALONG     the identity line (y=x), i.e. 2×SD2
%   b — semi-axis PERPENDICULAR to identity line,    i.e. 2×SD1
% Semi-axes are scaled ×2 (2-sigma ellipse) so ~86% of data falls inside,
% matching the convention used in standard HRV software (e.g. Kubios).
    theta = linspace(0, 2*pi, 200);
    xE = a * cos(theta);   % SD2: long axis, will rotate to 45° (identity line)
    yE = b * sin(theta);   % SD1: short axis, will rotate to 135° (perpendicular)
    % Rotate 45 degrees
    xR = cx + (xE * cos(pi/4) - yE * sin(pi/4));
    yR = cy + (xE * sin(pi/4) + yE * cos(pi/4));
    plot(ax, xR, yR, 'r-', 'LineWidth', 1.5, 'HandleVisibility', 'off');
end

function localShadeBand(ax, f, psd, band, col, ~)
    mask = f >= band(1) & f <= band(2);
    if ~any(mask), return; end
    fb = f(mask); pb = psd(mask);
    fill(ax, [fb(1) fb(:).' fb(end)], [0 pb(:).' 0], col, ...
        'EdgeColor', 'none', 'FaceAlpha', 0.8);
end

% -------------------------------------------------------------------------
function localPlotAutonomic(au)
% Plot time-varying CSI and CPI, split into HR and HRV components.
%   Candia-Rivera et al. 2023 — Fig 1B style.

    t = au.time;

    figure('Name', 'Cardiac Autonomic Indices (CSI / CPI)', ...
           'Position', [150 150 1100 600]);

    colCSI = [0.85 0.30 0.25];   % red-ish  → sympathetic
    colCPI = [0.20 0.50 0.80];   % blue-ish → parasympathetic

    % --- CSI ---
    ax1 = subplot(2,1,1);
    hold(ax1,'on'); grid(ax1,'on'); box(ax1,'on');
    if ~isempty(au.CSI_HR) && ~isempty(au.CSI_HRV)
        plot(ax1, t, au.CSI_HR,  '--', 'Color', colCSI*0.7, 'LineWidth', 0.8, ...
             'DisplayName', 'CSI_{HR}');
        plot(ax1, t, au.CSI_HRV, ':',  'Color', colCSI*0.7, 'LineWidth', 0.8, ...
             'DisplayName', 'CSI_{HRV}');
    end
    plot(ax1, t, au.CSI, '-', 'Color', colCSI, 'LineWidth', 2, ...
         'DisplayName', 'rCSI (total)');
    ylabel(ax1, 'CSI (a.u.)');
    title(ax1, sprintf('Cardiac Sympathetic Index (CSI)   mean = %.3f  |  window = %.0f s  |  method: %s', ...
          mean(au.CSI), au.wind_s, au.method));
    legend(ax1, 'Location', 'best');

    % --- CPI ---
    ax2 = subplot(2,1,2);
    hold(ax2,'on'); grid(ax2,'on'); box(ax2,'on');
    if ~isempty(au.CPI_HR) && ~isempty(au.CPI_HRV)
        plot(ax2, t, au.CPI_HR,  '--', 'Color', colCPI*0.7, 'LineWidth', 0.8, ...
             'DisplayName', 'CPI_{HR}');
        plot(ax2, t, au.CPI_HRV, ':',  'Color', colCPI*0.7, 'LineWidth', 0.8, ...
             'DisplayName', 'CPI_{HRV}');
    end
    plot(ax2, t, au.CPI, '-', 'Color', colCPI, 'LineWidth', 2, ...
         'DisplayName', 'rCPI (total)');
    xlabel(ax2, 'Time (s)');
    ylabel(ax2, 'CPI (a.u.)');
    title(ax2, sprintf('Cardiac Parasympathetic Index (CPI)   mean = %.3f', mean(au.CPI)));
    legend(ax2, 'Location', 'best');

    linkaxes([ax1 ax2], 'x');
    sgtitle('Cardiac Autonomic Indices — Candia-Rivera et al. 2023', 'FontWeight', 'bold');
end
