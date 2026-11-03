function check_sampling_rates(paths, s)
%% CHECK_SAMPLING_RATES  Handgrip polling rate (inside and outside the effort windows) and pupil
% sampling rate for one run.
% Usage:  check_sampling_rates(paths, s)    s = 0 (training run), 1 or 2 (main sessions)
%
% Handgrip: both logs are the same BIOPAC channel, polled by MATLAB (getMostRecentSample). The
% numbers here are how often the task polled it, not the BIOPAC's own digitizing rate.
%   inside effort windows  = data.effortLog (cue -> gateEnd; the loop also redraws the bar)
%   outside effort windows = data.continuousEffort (release screen, fixation, cue period)
% Pupil: EyeLink samples from the cleaned CSV (eyecleaning_handgrip); 2000 Hz shows as 0.5 ms.

f               = effort_run_files(paths, s);
handgripMatPath = f.gripMat;
pupilCsvClean   = f.pupilCsvClean;

if ~isfile(handgripMatPath)
    error('%s grip mat not found: %s', f.tag, handgripMatPath);
end
if ~isfile(pupilCsvClean)
    error('%s cleaned pupil CSV not found: %s\nRun eyecleaning_handgrip(paths, %d) first.', f.tag, pupilCsvClean, s);
end
fprintf('\n=== SAMPLING RATES (%s) ===\n', f.tag);

GAP_SEC = 0.1;   % handgrip: an interval this long or longer is a break between windows, not a sample interval

%% Handgrip inside effort windows (effortLog)
S = load(handgripMatPath, 'data');
data = S.data;
if ~isfield(data, 'effortLog') || ~isfield(data.effortLog, 't_task') || numel(data.effortLog.t_task) < 2
    fprintf('  Handgrip inside effort windows : no samples in this file\n');
else
    d      = diff(double(data.effortLog.t_task(:)));
    dOk    = d(d > 0 & d < GAP_SEC);
    fprintf('  Handgrip inside effort windows : %7d samples | median interval %5.1f ms | average %5.1f Hz | longest interval %5.1f ms\n', ...
        numel(data.effortLog.t_task), median(dOk) * 1000, 1 / mean(dOk), max(dOk) * 1000);
end

%% Handgrip outside effort windows (continuousEffort)
if isfield(data, 'continuousEffort') && isfield(data.continuousEffort, 't_task') && numel(data.continuousEffort.t_task) > 2
    d   = diff(double(data.continuousEffort.t_task(:)));
    dOk = d(d > 0 & d < GAP_SEC);
    if ~isempty(dOk)
        fprintf('  Handgrip outside effort windows: %7d samples | median interval %5.1f ms | average %5.1f Hz\n', ...
            numel(data.continuousEffort.t_task), median(dOk) * 1000, 1 / mean(dOk));
    end
end

%% Pupil
pupilData = readtable(pupilCsvClean);
if ~ismember('time', pupilData.Properties.VariableNames)
    error('No "time" column found in pupil CSV!');
end
t_ms = double(pupilData.time);

% Intervals in s. >= 0 rather than > 0: the EyeLink ASC has 1 ms resolution, so a 2000 Hz file has
% two samples per integer ms; eyecleaning_handgrip spreads them to .0/.5, but a file cleaned by an
% older version would still have zero intervals, and dropping them would report 1000 Hz for 2000.
d          = diff(t_ms) / 1000;
PUPIL_GAP  = 0.01;
dOk        = d(d >= 0 & d < PUPIL_GAP);
nGaps      = sum(d >= PUPIL_GAP);
fprintf('  Pupil (EyeLink)                : %7d samples | median interval %5.2f ms | %6.0f Hz | %d gaps >= %d ms\n', ...
    numel(t_ms), median(dOk) * 1000, 1 / mean(dOk), nGaps, PUPIL_GAP * 1000);
end
