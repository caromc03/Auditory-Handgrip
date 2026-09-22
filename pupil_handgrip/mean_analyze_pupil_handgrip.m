function mean_analyze_pupil_handgrip(paths)
% MEAN_ANALYZE_PUPIL_HANDGRIP  Average pupil + effort response across subjects.
% Same figures as analyze_pupil_handgrip (threshold-, squeeze-, cue-, sound-, click-aligned),
% one row per subject (subject mean), shaded = SEM across subjects.
%
% Usage:
%   mean_analyze_pupil_handgrip(paths)  % paths from effort_auditory_paths (uses paths.allSubjects)
%
% Per subject it needs what analyze_pupil_handgrip(paths, SESSION_MODE) needs: for 'both' the merged
% grip mat (merge_sessions) plus cleaned pupil CSVs and trigger alignment mats of both sessions.
% Subjects with missing files are skipped and listed. Loading and the common time axis come from
% effort_pupil_timeline, exactly as in the single-subject script.

SESSION_MODE = 'both';   % 'both' (merged sessions), '1' or '2' (one session only), same for every subject

allSubjects    = paths.allSubjects;
groupFigureDir = paths.groupFigureDir;
if ~exist(groupFigureDir, 'dir'), mkdir(groupFigureDir); end

%% Settings (must match analyze_pupil_handgrip)
PRE_EVENT_TIME         = 0.10;
MAX_POST_THRESHOLD_SEC = 3.00;
MAX_POST_SQUEEZE_SEC   = 2.50;
MIN_POST_SEC           = 0.50;
WINDOW_MARGIN_SEC      = 0.10;

BASELINE_CORRECT    = true;        % same as analyze_pupil_handgrip
BASELINE_WINDOW_SEC = [-0.3, 0];   % seconds relative to cueOnset (fixation before the effort cue)

GRIP_ACCID_FRAC = 0.15;   % fraction of lowThr for accidental-grip exclusion (cue-aligned figure)
PRE_SOUND_SEC   = 0.5;    % sound-aligned window
POST_SOUND_SEC  = 2.0;
PRE_RESP_SEC    = 1.0;    % click-aligned windows
POST_RESP_SEC   = 1.0;

threshold_axis_ms  = -PRE_EVENT_TIME*1000 : 1 : MAX_POST_THRESHOLD_SEC*1000;
squeeze_axis_ms    = -PRE_EVENT_TIME*1000 : 1 : MAX_POST_SQUEEZE_SEC*1000;
sound_axis_ms      = -PRE_SOUND_SEC*1000  : 1 : POST_SOUND_SEC*1000;
resp_axis_ms       = -PRE_RESP_SEC*1000   : 1 : POST_RESP_SEC*1000;
threshold_axis_sec = threshold_axis_ms / 1000;
squeeze_axis_sec   = squeeze_axis_ms   / 1000;
sound_axis_sec     = sound_axis_ms     / 1000;
resp_axis_sec      = resp_axis_ms      / 1000;
cue_axis_ms = []; cue_axis_sec = [];   % set from the first subject's prefs (effortCueDisplaySec)

%% Accumulators: one row per subject
all_high_thr = [];  all_low_thr = [];
all_high_sq  = [];  all_low_sq  = [];
all_high_eff = [];  all_low_eff = [];
all_high_cue = [];  all_low_cue = [];
all_high_snd = [];  all_low_snd = [];
all_high_rsp = [];  all_low_rsp = [];
all_high_prd = [];  all_low_prd = [];
sound_delays = [];
loadedIDs    = {};
skipped      = {};

%% Loop over subjects
for s = 1:numel(allSubjects)
    subjectID = allSubjects{s};
    pathsS    = effort_auditory_paths(subjectID);
    try
        L = effort_pupil_timeline(pathsS, SESSION_MODE);
    catch err
        skipped{end+1} = sprintf('%s: %s', subjectID, strtok(err.message, char(10))); %#ok<AGROW>
        fprintf('SKIP %s - %s\n', subjectID, strtok(err.message, char(10)));
        continue;
    end

    data           = L.data;
    trialsAll      = L.trials;
    pupil_time     = L.pupilTime;
    pupil_diam     = L.pupilDiam;
    has_eff        = L.hasEffort;
    eff_time       = L.effortTime;
    eff_volt       = L.effortV;
    lowThr         = L.lowThr;
    highThr        = L.highThr;

    % MAIN, successful, single-sound trials
    phaseMask = true(height(trialsAll), 1);
    if ismember('phase', trialsAll.Properties.VariableNames)
        phaseMask = strcmpi(cellstr(string(trialsAll.phase)), 'MAIN');
    end
    succMask = phaseMask;
    if ismember('success',       trialsAll.Properties.VariableNames), succMask = succMask & logical(trialsAll.success);    end
    if ismember('soundPlayed',   trialsAll.Properties.VariableNames), succMask = succMask & logical(trialsAll.soundPlayed); end
    if ismember('nSoundsPlayed', trialsAll.Properties.VariableNames), succMask = succMask & (double(trialsAll.nSoundsPlayed) <= 1); end

    % Next cue after each trial (all MAIN rows, failed attempts included)
    cueTbl = trialsAll(phaseMask & isfinite(double(trialsAll.cueOnset)), :);
    cueTbl = sortrows(cueTbl, 'cueOnset');
    nextCue = [double(cueTbl.cueOnset(2:end)); NaN];
    nco = nan(height(trialsAll), 1);
    nco(cueTbl.originalRow) = nextCue;
    trialsAll.nextCueOnset = nco;

    trials    = trialsAll(succMask, :);
    if isempty(trials)
        skipped{end+1} = sprintf('%s: no successful MAIN trials', subjectID); %#ok<AGROW>
        fprintf('SKIP %s - no successful MAIN trials\n', subjectID);
        continue;
    end
    effortStr = upper(string(trials.effortType));

    % Threshold -> sound delay (for the 'Sound' line in figure 1)
    efDel = double(trials.soundOnset) - double(trials.thresholdOnset);
    efDel = efDel(isfinite(efDel));
    if ~isempty(efDel), sound_delays(end+1) = mean(efDel); end %#ok<AGROW>

    % Squeeze onset estimate (first effort sample above 20% of threshold between cue and threshold)
    trials.squeezeEst = nan(height(trials), 1);
    for i = 1:height(trials)
        t_thr = double(trials.thresholdOnset(i));
        t_cue = double(trials.cueOnset(i));
        if ~isfinite(t_thr) || ~isfinite(t_cue), continue; end
        t_sq = t_thr;
        if has_eff
            idx = find(eff_time >= t_cue & eff_time <= t_thr);
            if ~isempty(idx)
                bl = highThr * 0.2;
                if effortStr(i) == "LOW_EFFORT", bl = lowThr * 0.2; end
                si = find(eff_volt(idx) > bl, 1, 'first');
                if ~isempty(si), t_sq = eff_time(idx(si)); end
            end
        end
        trials.squeezeEst(i) = t_sq;
    end

    % Safe post-event windows (per subject, as in the single-subject script)
    tLag = double(trials.nextCueOnset) - double(trials.thresholdOnset);
    tLag = tLag(isfinite(tLag) & tLag > 0);
    if isempty(tLag), post_thr = 2.50;
    else, post_thr = min(MAX_POST_THRESHOLD_SEC, max(MIN_POST_SEC, prctile(tLag, 5) - WINDOW_MARGIN_SEC)); end

    sLag = double(trials.nextCueOnset) - double(trials.squeezeEst);
    sLag = sLag(isfinite(sLag) & sLag > 0);
    if isempty(sLag), post_sq = 2.00;
    else, post_sq = min(MAX_POST_SQUEEZE_SEC, max(MIN_POST_SEC, prctile(sLag, 5) - WINDOW_MARGIN_SEC)); end

    % Cue window from the task prefs (same for all subjects; taken from the first one loaded)
    if isempty(cue_axis_ms)
        CUE_DISPLAY_SEC = 1.0;
        if isfield(data, 'prefs') && isfield(data.prefs, 'effortCueDisplaySec'), CUE_DISPLAY_SEC = data.prefs.effortCueDisplaySec; end
        cue_axis_ms  = -PRE_EVENT_TIME*1000 : 1 : CUE_DISPLAY_SEC*1000;
        cue_axis_sec = cue_axis_ms / 1000;
    end
    if ~isnan(lowThr), grip_thr_accid = lowThr * GRIP_ACCID_FRAC; else, grip_thr_accid = 0.001; end

    high_t = trials(effortStr == "HIGH_EFFORT", :);
    low_t  = trials(effortStr == "LOW_EFFORT",  :);

    % Figures 1 + 2: threshold- and squeeze-aligned pupil, squeeze-aligned effort
    all_high_thr = [all_high_thr; local_subject_mean(local_align_simple(high_t, 'thresholdOnset', pupil_time, pupil_diam, threshold_axis_sec, PRE_EVENT_TIME, post_thr, BASELINE_CORRECT, BASELINE_WINDOW_SEC), numel(threshold_axis_ms))]; %#ok<AGROW>
    all_low_thr  = [all_low_thr;  local_subject_mean(local_align_simple(low_t,  'thresholdOnset', pupil_time, pupil_diam, threshold_axis_sec, PRE_EVENT_TIME, post_thr, BASELINE_CORRECT, BASELINE_WINDOW_SEC), numel(threshold_axis_ms))]; %#ok<AGROW>
    all_high_sq  = [all_high_sq;  local_subject_mean(local_align_simple(high_t, 'squeezeEst',     pupil_time, pupil_diam, squeeze_axis_sec,   PRE_EVENT_TIME, post_sq,  BASELINE_CORRECT, BASELINE_WINDOW_SEC), numel(squeeze_axis_ms))]; %#ok<AGROW>
    all_low_sq   = [all_low_sq;   local_subject_mean(local_align_simple(low_t,  'squeezeEst',     pupil_time, pupil_diam, squeeze_axis_sec,   PRE_EVENT_TIME, post_sq,  BASELINE_CORRECT, BASELINE_WINDOW_SEC), numel(squeeze_axis_ms))]; %#ok<AGROW>
    if has_eff
        all_high_eff = [all_high_eff; local_subject_mean(local_align_effort(high_t.squeezeEst, eff_time, eff_volt, squeeze_axis_sec, PRE_EVENT_TIME, post_sq), numel(squeeze_axis_ms))]; %#ok<AGROW>
        all_low_eff  = [all_low_eff;  local_subject_mean(local_align_effort(low_t.squeezeEst,  eff_time, eff_volt, squeeze_axis_sec, PRE_EVENT_TIME, post_sq), numel(squeeze_axis_ms))]; %#ok<AGROW>
    end

    % Figure 3: cue-aligned (accidental grips excluded)
    has_grip = ~isempty(L.gripTime);   % whole-run grip trace (effortLog + continuousEffort), eff units
    all_high_cue = [all_high_cue; local_subject_mean(local_align_cue(high_t, pupil_time, pupil_diam, cue_axis_sec, CUE_DISPLAY_SEC, PRE_EVENT_TIME, grip_thr_accid, has_grip, L.gripTime, L.gripV, BASELINE_CORRECT, BASELINE_WINDOW_SEC), numel(cue_axis_ms))]; %#ok<AGROW>
    all_low_cue  = [all_low_cue;  local_subject_mean(local_align_cue(low_t,  pupil_time, pupil_diam, cue_axis_sec, CUE_DISPLAY_SEC, PRE_EVENT_TIME, grip_thr_accid, has_grip, L.gripTime, L.gripV, BASELINE_CORRECT, BASELINE_WINDOW_SEC), numel(cue_axis_ms))]; %#ok<AGROW>

    % Figure 4: sound-aligned
    all_high_snd = [all_high_snd; local_subject_mean(local_align_simple(high_t, 'soundOnset', pupil_time, pupil_diam, sound_axis_sec, PRE_SOUND_SEC, POST_SOUND_SEC, BASELINE_CORRECT, BASELINE_WINDOW_SEC), numel(sound_axis_ms))]; %#ok<AGROW>
    all_low_snd  = [all_low_snd;  local_subject_mean(local_align_simple(low_t,  'soundOnset', pupil_time, pupil_diam, sound_axis_sec, PRE_SOUND_SEC, POST_SOUND_SEC, BASELINE_CORRECT, BASELINE_WINDOW_SEC), numel(sound_axis_ms))]; %#ok<AGROW>

    % Figure 5: localization click-aligned
    all_high_rsp = [all_high_rsp; local_subject_mean(local_align_simple(high_t, 'localizationClickTime', pupil_time, pupil_diam, resp_axis_sec, PRE_RESP_SEC, POST_RESP_SEC, BASELINE_CORRECT, BASELINE_WINDOW_SEC), numel(resp_axis_ms))]; %#ok<AGROW>
    all_low_rsp  = [all_low_rsp;  local_subject_mean(local_align_simple(low_t,  'localizationClickTime', pupil_time, pupil_diam, resp_axis_sec, PRE_RESP_SEC, POST_RESP_SEC, BASELINE_CORRECT, BASELINE_WINDOW_SEC), numel(resp_axis_ms))]; %#ok<AGROW>

    % Figure 6: prediction click-aligned (only trials where a prediction was made)
    all_high_prd = [all_high_prd; local_subject_mean(local_align_simple(local_prediction_rows(high_t), 'predictionClickTime', pupil_time, pupil_diam, resp_axis_sec, PRE_RESP_SEC, POST_RESP_SEC, BASELINE_CORRECT, BASELINE_WINDOW_SEC), numel(resp_axis_ms))]; %#ok<AGROW>
    all_low_prd  = [all_low_prd;  local_subject_mean(local_align_simple(local_prediction_rows(low_t),  'predictionClickTime', pupil_time, pupil_diam, resp_axis_sec, PRE_RESP_SEC, POST_RESP_SEC, BASELINE_CORRECT, BASELINE_WINDOW_SEC), numel(resp_axis_ms))]; %#ok<AGROW>

    loadedIDs{end+1} = subjectID; %#ok<AGROW>
    fprintf('%s: %d HIGH / %d LOW trials (%s)\n', subjectID, height(high_t), height(low_t), SESSION_MODE);
end

nLoaded = numel(loadedIDs);
if nLoaded == 0, warning('No subjects loaded.'); return; end
fprintf('Group average: n = %d subjects (%s)\n', nLoaded, strjoin(loadedIDs, ', '));
if ~isempty(skipped), fprintf('Skipped: %s\n', strjoin(skipped, ' | ')); end
avg_threshold_to_sound_sec = 0;
if ~isempty(sound_delays), avg_threshold_to_sound_sec = mean(sound_delays); end

%% Colors
color_high = [0.3, 0.5, 0.3];
color_low  = [0.2, 0.3, 0.5];
nLabel = sprintf('n = %d', nLoaded);

%% Figure 1: threshold-aligned
figure('Position', [100 100 1200 500]);
hold on;
hH = local_shaded(threshold_axis_ms, all_high_thr, color_high, 3.0);
hL = local_shaded(threshold_axis_ms, all_low_thr,  color_low,  3.0);
xl1 = xline(0, '--k', 'Threshold', 'LineWidth', 1.5, 'LabelVerticalAlignment', 'bottom', 'FontSize', 14); xl1.HandleVisibility = 'off';
xl2 = xline(avg_threshold_to_sound_sec*1000, '--', 'Sound', 'LineWidth', 1.5, 'Color', [0.4 0.4 0.4], 'LabelVerticalAlignment', 'bottom', 'FontSize', 14); xl2.HandleVisibility = 'off';
xlabel('Time from Threshold (ms)', 'FontSize', 20);
ylabel('Pupil Area', 'FontSize', 20);
title('Group Average: Pupil Relative to Threshold', 'FontSize', 22);
local_legend({hH, hL}, {'HIGH', 'LOW'});
xlim([min(threshold_axis_ms), max(threshold_axis_ms)]);
set(gca, 'FontSize', 16, 'LineWidth', 1.5); grid on;
text(0.98, 0.04, nLabel, 'Units', 'normalized', 'HorizontalAlignment', 'right', 'FontSize', 14, 'Color', [0.4 0.4 0.4]);
hold off;
saveas(gcf, fullfile(groupFigureDir, 'group_threshold_aligned_pupil.png'));

%% Figure 2: squeeze-aligned
figure('Position', [100 100 1200 800]);
subplot(2, 1, 1); hold on;
hH2 = local_shaded(squeeze_axis_ms, all_high_sq, color_high, 3.0);
hL2 = local_shaded(squeeze_axis_ms, all_low_sq,  color_low,  3.0);
xl3 = xline(0, '--k', 'LineWidth', 1.5); xl3.HandleVisibility = 'off';
ylabel('Pupil Area', 'FontSize', 20);
title('Group Average: Pupil During Effort', 'FontSize', 22);
local_legend({hH2, hL2}, {'HIGH', 'LOW'});
xlim([min(squeeze_axis_ms), max(squeeze_axis_ms)]);
set(gca, 'FontSize', 16, 'LineWidth', 1.5); grid on;
text(0.98, 0.04, nLabel, 'Units', 'normalized', 'HorizontalAlignment', 'right', 'FontSize', 14, 'Color', [0.4 0.4 0.4]);
hold off;

subplot(2, 1, 2); hold on;
if ~isempty(all_high_eff)
    hH3 = local_shaded(squeeze_axis_ms, all_high_eff*1000, color_high, 3.0);
    hL3 = local_shaded(squeeze_axis_ms, all_low_eff *1000, color_low,  3.0);
    local_legend({hH3, hL3}, {'HIGH', 'LOW'});
end
xl4 = xline(0, '--k', 'LineWidth', 1.5); xl4.HandleVisibility = 'off';
xlabel('Time from Squeeze Onset (ms)', 'FontSize', 20);
ylabel('Grip Force (mV)', 'FontSize', 20);
title('Group Average: Handgrip Effort', 'FontSize', 22);
xlim([min(squeeze_axis_ms), max(squeeze_axis_ms)]);
set(gca, 'FontSize', 16, 'LineWidth', 1.5); grid on;
text(0.98, 0.04, nLabel, 'Units', 'normalized', 'HorizontalAlignment', 'right', 'FontSize', 14, 'Color', [0.4 0.4 0.4]);
hold off;
saveas(gcf, fullfile(groupFigureDir, 'group_squeeze_aligned_pupil.png'));

%% Figures 3-6: cue-, sound-, localization-click- and prediction-click-aligned
local_group_figure(cue_axis_ms,   all_high_cue, all_low_cue, color_high, color_low, 'Cue',        'Time from Effort Cue (ms)',         'Group Average: Pupil During Anticipatory Window', nLabel, fullfile(groupFigureDir, 'group_cue_aligned_pupil.png'));
local_group_figure(sound_axis_ms, all_high_snd, all_low_snd, color_high, color_low, 'Sound',      'Time from Sound Onset (ms)',        'Group Average: Pupil Response to Sound',          nLabel, fullfile(groupFigureDir, 'group_sound_aligned_pupil.png'));
local_group_figure(resp_axis_ms,  all_high_rsp, all_low_rsp, color_high, color_low, 'Report',     'Time from Localization Click (ms)', 'Group Average: Pupil Around Localization Report', nLabel, fullfile(groupFigureDir, 'group_localization_click_aligned_pupil.png'));
local_group_figure(resp_axis_ms,  all_high_prd, all_low_prd, color_high, color_low, 'Prediction', 'Time from Prediction Click (ms)',   'Group Average: Pupil Around Prediction Report',   nLabel, fullfile(groupFigureDir, 'group_prediction_click_aligned_pupil.png'));

fprintf('Saved group figures to: %s\n', groupFigureDir);
end


%% ========================================================================
function bl_mean = local_baseline(t_cue, p_time, p_diam, do_bl, bl_win)
bl_mean = NaN;
if ~do_bl || ~isfinite(t_cue), return; end
bl_idx = p_time >= t_cue + bl_win(1) & p_time <= t_cue + bl_win(2);
if any(bl_idx), bl_mean = mean(p_diam(bl_idx), 'omitnan'); end
end

function mat = local_align_simple(t_sub, col, p_time, p_diam, ax, pre, post, do_bl, bl_win)
% Pupil epochs aligned to t_sub.(col). Samples later than `post` (the subject's safe window) are
% set to NaN so the group mean at long lags only uses subjects for whom that lag is safe.
mat = [];
if ~ismember(col, t_sub.Properties.VariableNames), return; end
for i = 1:height(t_sub)
    t0 = double(t_sub.(col)(i));
    if ~isfinite(t0), continue; end
    bl_mean = local_baseline(double(t_sub.cueOnset(i)), p_time, p_diam, do_bl, bl_win);
    idx = find(p_time >= t0 - pre - 1 & p_time <= t0 + post + 1);
    if isempty(idx), continue; end
    row = interp1(p_time(idx) - t0, p_diam(idx), ax, 'linear', NaN);
    row(ax > post) = NaN;
    if do_bl && isfinite(bl_mean), row = row - bl_mean; end
    mat = [mat; row]; %#ok<AGROW>
end
end

function mat = local_align_effort(t0_vec, eff_time, eff_volt, ax, pre, post)
mat = [];
for i = 1:numel(t0_vec)
    t0 = double(t0_vec(i));
    if ~isfinite(t0), continue; end
    idx = find(eff_time >= t0 - pre - 1 & eff_time <= t0 + post + 1);
    if isempty(idx), continue; end
    row = interp1(eff_time(idx) - t0, eff_volt(idx), ax, 'linear', NaN);
    row(isnan(row)) = 0;  % 0 = no force outside the recorded grip window (consistent with the single-subject script)
    mat = [mat; row]; %#ok<AGROW>
end
end

function mat = local_align_cue(t_sub, p_time, p_diam, ax, cue_dur, pre, grip_thr, has_eff, eff_time, eff_volt, do_bl, bl_win)
% Cue-aligned epochs; skips a trial if the subject gripped during the cue window.
mat = [];
for i = 1:height(t_sub)
    t_cue = double(t_sub.cueOnset(i));
    if ~isfinite(t_cue), continue; end
    if has_eff
        gi = eff_time >= t_cue & eff_time <= t_cue + cue_dur;
        if any(gi) && max(eff_volt(gi)) > grip_thr, continue; end
    end
    bl_mean = local_baseline(t_cue, p_time, p_diam, do_bl, bl_win);
    idx = find(p_time >= t_cue - pre - 1 & p_time <= t_cue + cue_dur + 1);
    if isempty(idx), continue; end
    row = interp1(p_time(idx) - t_cue, p_diam(idx), ax, 'linear', NaN);
    if do_bl && isfinite(bl_mean), row = row - bl_mean; end
    mat = [mat; row]; %#ok<AGROW>
end
end

function t_sub = local_prediction_rows(t_sub)
if ismember('predictionMade', t_sub.Properties.VariableNames)
    t_sub = t_sub(logical(t_sub.predictionMade), :);
end
end

function row = local_subject_mean(mat, nAx)
if isempty(mat), row = nan(1, nAx); else, row = mean(mat, 1, 'omitnan'); end
end

function h = local_shaded(ax_ms, subj_mat, clr, lw)
h = [];
if isempty(subj_mat) || all(isnan(subj_mat(:))), return; end
m   = mean(subj_mat, 1, 'omitnan');
n   = sum(~all(isnan(subj_mat), 2));
sem = std(subj_mat, 0, 1, 'omitnan') / sqrt(max(1, n));
H = shadedErrorBar(ax_ms, m, sem, {'-', 'Color', clr, 'LineWidth', lw}, 1);
h = H.mainLine;
end

function local_legend(handles, labels)
% handles: cell of line handles ([] = condition without data, left out of the legend)
keep = ~cellfun(@isempty, handles);
if any(keep), legend([handles{keep}], labels(keep), 'Location', 'best', 'FontSize', 14); end
end

function local_group_figure(ax_ms, highMat, lowMat, color_high, color_low, eventLabel, xLab, ttl, nLabel, outFile)
figure('Position', [100 100 900 500]); hold on;
hH = local_shaded(ax_ms, highMat, color_high, 3.0);
hL = local_shaded(ax_ms, lowMat,  color_low,  3.0);
xl = xline(0, '--k', eventLabel, 'LineWidth', 1.5, 'LabelVerticalAlignment', 'bottom', 'FontSize', 14); xl.HandleVisibility = 'off';
xlabel(xLab, 'FontSize', 20); ylabel('Pupil Area', 'FontSize', 20);
title(ttl, 'FontSize', 22);
local_legend({hH, hL}, {'HIGH', 'LOW'});
xlim([min(ax_ms), max(ax_ms)]);
set(gca, 'FontSize', 16, 'LineWidth', 1.5); grid on;
text(0.98, 0.04, nLabel, 'Units', 'normalized', 'HorizontalAlignment', 'right', 'FontSize', 14, 'Color', [0.4 0.4 0.4]);
hold off;
saveas(gcf, outFile);
end
