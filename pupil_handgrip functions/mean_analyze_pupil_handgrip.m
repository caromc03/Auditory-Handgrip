function mean_analyze_pupil_handgrip(paths)
% Average pupil + effort response across subjects.
% Same two figures as analyze_pupil_handgrip:
%   Figure 1: threshold-aligned pupil (HIGH / LOW)
%   Figure 2: squeeze-aligned pupil + grip force (HIGH / LOW)
%
% Usage:
%   mean_analyze_pupil_handgrip(paths)  % paths from effort_auditory_paths

allSubjects    = paths.allSubjects;
groupFigureDir = paths.groupFigureDir;
if ~exist(groupFigureDir, 'dir'), mkdir(groupFigureDir); end

%% Settings (must match analyze_pupil_handgrip)
PRIMARY_OFFSET_CODES   = 61:69;  % threshold triggers (BASE 60 + comboIdx 1-9)
FALLBACK_OFFSET_CODES  = 51:59;  % effort cue triggers (BASE 50 + comboIdx 1-9)
PRE_EVENT_TIME         = 0.10;
MAX_POST_THRESHOLD_SEC = 3.00;
MAX_POST_SQUEEZE_SEC   = 2.50;
MIN_POST_SEC           = 0.50;
WINDOW_MARGIN_SEC      = 0.10;
avg_threshold_to_sound_sec = 0.20;

% Baseline correction: last 500 ms of fixation cross before EFFORT_CUE flip (codes 51-59).
% Window [-0.5, 0] relative to cueOnset gives maximum recovery from previous trial. Must match analyze_pupil_handgrip.
BASELINE_CORRECT    = false;
BASELINE_WINDOW_SEC = [-0.5, 0];

threshold_axis_ms  = -PRE_EVENT_TIME*1000 : 1 : MAX_POST_THRESHOLD_SEC*1000;
squeeze_axis_ms    = -PRE_EVENT_TIME*1000 : 1 : MAX_POST_SQUEEZE_SEC*1000;
threshold_axis_sec = threshold_axis_ms / 1000;
squeeze_axis_sec   = squeeze_axis_ms   / 1000;

CUE_DISPLAY_SEC   = 2.0;   % Fig 3: cue-aligned window
GRIP_ACCID_FRAC   = 0.15;  % fraction of lowThr for accidental-grip exclusion
PRE_SOUND_SEC     = 0.5;   % Fig 4: pre-sound
POST_SOUND_SEC    = 2.0;   % Fig 4: post-sound
PRE_RESP_SEC      = 1.0;   % Figs 5-6: pre/post click
POST_RESP_SEC     = 1.0;

cue_axis_ms   = -PRE_EVENT_TIME*1000 : 1 : CUE_DISPLAY_SEC*1000;
sound_axis_ms = -PRE_SOUND_SEC*1000  : 1 : POST_SOUND_SEC*1000;
resp_axis_ms  = -PRE_RESP_SEC*1000   : 1 : POST_RESP_SEC*1000;
cue_axis_sec  = cue_axis_ms  / 1000;
sound_axis_sec = sound_axis_ms / 1000;
resp_axis_sec = resp_axis_ms / 1000;

%% Accumulators: one row per subject
all_high_thr = [];  all_low_thr = [];  all_no_thr = [];
all_high_sq  = [];  all_low_sq  = [];
all_high_eff = [];  all_low_eff = [];
all_high_cue = [];  all_low_cue = [];  all_no_cue = [];
all_high_snd = [];  all_low_snd = [];  all_no_snd = [];
all_high_rsp = [];  all_low_rsp = [];  all_no_rsp = [];
all_high_prd = [];  all_low_prd = [];  all_no_prd = [];
allOffsets   = [];   % collect to check cross-subject consistency
nLoaded = 0;

%% Loop over subjects
for s = 1:numel(allSubjects)
    subjectID = allSubjects{s};
    paths = effort_auditory_paths(subjectID);

    if ~exist(paths.handgripMatPath,'file') || ~exist(paths.pupilCsvClean,'file')
        fprintf('SKIP %s - files not found\n', subjectID);
        continue;
    end
    try
        S         = load(paths.handgripMatPath);
        pupilData = readtable(paths.pupilCsvClean);
    catch
        fprintf('SKIP %s - load error\n', subjectID);
        continue;
    end
    if ~isfield(S,'data') || ~isfield(S.data,'trials')
        fprintf('SKIP %s - unexpected MAT structure\n', subjectID);
        continue;
    end
    data = S.data;

    % Clock offset: load from saved file if available, otherwise recompute
    if isfield(paths,'triggerAlignmentMat') && isfile(paths.triggerAlignmentMat)
        S_t = load(paths.triggerAlignmentMat, 'T');
        T = S_t.T;
    else
        [~, T] = evalc('check_trigger_alignment(paths.handgripMatPath, paths.pupilCsvClean)');
    end
    useRows = T(ismember(T.code, PRIMARY_OFFSET_CODES) & T.nPairs > 0, :);
    if isempty(useRows)
        useRows = T(ismember(T.code, FALLBACK_OFFSET_CODES) & T.nPairs > 0, :);
    end
    if isempty(useRows)
        fprintf('SKIP %s - no offset triggers\n', subjectID);
        continue;
    end
    offset = -sum(useRows.meanDiff_ms .* useRows.nPairs) / sum(useRows.nPairs) / 1000;
    allOffsets(end+1) = offset; %#ok<AGROW>

    % Pupil signal
    pupil_time = double(pupilData.time) / 1000 + offset;
    if ismember('mean_pupil', pupilData.Properties.VariableNames)
        pupil_diam = pupilData.mean_pupil;
    else
        pupil_diam = (pupilData.left_pupil + pupilData.right_pupil) / 2;
    end

    % Trials
    trialsAll = data.trials;
    phaseMask = true(height(trialsAll),1);
    if ismember('phase', trialsAll.Properties.VariableNames)
        phaseMask = strcmpi(string(trialsAll.phase), 'MAIN');
    end
    succMask = phaseMask;
    if ismember('success',    trialsAll.Properties.VariableNames), succMask = succMask & logical(trialsAll.success);    end
    if ismember('soundPlayed',trialsAll.Properties.VariableNames), succMask = succMask & logical(trialsAll.soundPlayed); end
    trials    = trialsAll(succMask, :);
    effortStr = upper(string(trials.effortType));

    % Calibration thresholds
    lowThr = NaN; highThr = NaN;
    if isfield(data,'calibration')
        if isfield(data.calibration,'lowThr'),  lowThr  = data.calibration.lowThr;  end
        if isfield(data.calibration,'highThr'), highThr = data.calibration.highThr; end
    end

    % Effort log
    % data.effortLog.t_task is seconds from task start (relative).
    % Must add data.taskStart (GetSecs() absolute) to align with trial timestamps.
    has_eff = isfield(data,'effortLog') && isfield(data.effortLog,'t_task') && isfield(data.effortLog,'v');
    if has_eff
        eff_time_rel = double(data.effortLog.t_task(:));
        eff_volt     = double(data.effortLog.v(:));
        if isfield(data,'taskStart') && isscalar(data.taskStart) && isfinite(data.taskStart)
            eff_time = eff_time_rel + double(data.taskStart);
        else
            warning('mean_analyze_pupil_handgrip: data.taskStart missing or NaN - effort log cannot be aligned to trial timestamps; skipping effort-trace analyses.');
            has_eff  = false;
            eff_time = [];
            eff_volt = [];
        end
    else
        eff_time = []; eff_volt = [];
    end

    % Threshold->sound delay
    is_eff = effortStr ~= "NO_EFFORT";
    efDel  = double(trials.soundOnset(is_eff)) - double(trials.thresholdOnset(is_eff));
    efDel  = efDel(isfinite(efDel));
    if ~isempty(efDel), avg_threshold_to_sound_sec = mean(efDel,'omitnan'); end

    % Squeeze onset estimate
    trials.squeezeEst = nan(height(trials),1);
    for i = 1:height(trials)
        if effortStr(i) == "NO_EFFORT", continue; end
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

    % thrRef (NO_EFFORT uses pseudo-threshold)
    thrRef = nan(height(trials),1);
    for i = 1:height(trials)
        if effortStr(i) == "NO_EFFORT"
            thrRef(i) = double(trials.soundOnset(i)) - avg_threshold_to_sound_sec;
        else
            thrRef(i) = double(trials.thresholdOnset(i));
        end
    end

    % Safe windows
    trialsAll.origRow = (1:height(trialsAll))';
    cueTbl = trialsAll(phaseMask & isfinite(double(trialsAll.cueOnset)),:);
    cueTbl = sortrows(cueTbl,'cueOnset');
    nextCue = [double(cueTbl.cueOnset(2:end)); NaN];
    nco = nan(height(trialsAll),1);
    nco(cueTbl.origRow) = nextCue;
    trialsAll.nextCueOnset = nco;
    trials.nextCueOnset = trialsAll.nextCueOnset(succMask);

    tLag = double(trials.nextCueOnset) - thrRef;
    tLag = tLag(isfinite(tLag) & tLag > 0);
    if isempty(tLag), post_thr = 2.50;
    else, post_thr = min(MAX_POST_THRESHOLD_SEC, max(MIN_POST_SEC, prctile(tLag,5) - WINDOW_MARGIN_SEC)); end

    sLag = double(trials.nextCueOnset) - double(trials.squeezeEst);
    sLag = sLag(isfinite(sLag) & sLag > 0);
    if isempty(sLag), post_sq = 2.00;
    else, post_sq = min(MAX_POST_SQUEEZE_SEC, max(MIN_POST_SEC, prctile(sLag,5) - WINDOW_MARGIN_SEC)); end

    high_t = trials(effortStr=="HIGH_EFFORT",:);
    low_t  = trials(effortStr=="LOW_EFFORT", :);
    no_t   = trials(effortStr=="NO_EFFORT",  :);

    high_thr_ref = thrRef(effortStr=="HIGH_EFFORT");
    low_thr_ref  = thrRef(effortStr=="LOW_EFFORT");

    % Accumulate subject means
    all_high_thr = local_add_mean(all_high_thr, high_t, high_thr_ref, 'threshold', pupil_time, pupil_diam, threshold_axis_sec, PRE_EVENT_TIME, post_thr, BASELINE_CORRECT, BASELINE_WINDOW_SEC);
    all_low_thr  = local_add_mean(all_low_thr,  low_t,  low_thr_ref,  'threshold', pupil_time, pupil_diam, threshold_axis_sec, PRE_EVENT_TIME, post_thr, BASELINE_CORRECT, BASELINE_WINDOW_SEC);
    all_no_thr   = local_add_mean_no(all_no_thr, no_t, pupil_time, pupil_diam, threshold_axis_sec, PRE_EVENT_TIME, post_thr, avg_threshold_to_sound_sec, BASELINE_CORRECT, BASELINE_WINDOW_SEC);
    all_high_sq  = local_add_mean(all_high_sq, high_t, high_t.squeezeEst, 'squeeze', pupil_time, pupil_diam, squeeze_axis_sec, PRE_EVENT_TIME, post_sq, BASELINE_CORRECT, BASELINE_WINDOW_SEC);
    all_low_sq   = local_add_mean(all_low_sq,  low_t,  low_t.squeezeEst,  'squeeze', pupil_time, pupil_diam, squeeze_axis_sec, PRE_EVENT_TIME, post_sq, BASELINE_CORRECT, BASELINE_WINDOW_SEC);
    if has_eff
        all_high_eff = local_add_mean_eff(all_high_eff, high_t.squeezeEst, eff_time, eff_volt, squeeze_axis_sec, PRE_EVENT_TIME, post_sq);
        all_low_eff  = local_add_mean_eff(all_low_eff,  low_t.squeezeEst,  eff_time, eff_volt, squeeze_axis_sec, PRE_EVENT_TIME, post_sq);
    end

    % Fig 3: cue-aligned (exclude accidental grips)
    grip_thr_accid = NaN;
    if ~isnan(lowThr), grip_thr_accid = lowThr * GRIP_ACCID_FRAC; else, grip_thr_accid = 0.001; end
    all_high_cue = local_add_mean_cue(all_high_cue, high_t, pupil_time, pupil_diam, cue_axis_sec, CUE_DISPLAY_SEC, PRE_EVENT_TIME, grip_thr_accid, has_eff, eff_time, eff_volt, BASELINE_CORRECT, BASELINE_WINDOW_SEC);
    all_low_cue  = local_add_mean_cue(all_low_cue,  low_t,  pupil_time, pupil_diam, cue_axis_sec, CUE_DISPLAY_SEC, PRE_EVENT_TIME, grip_thr_accid, has_eff, eff_time, eff_volt, BASELINE_CORRECT, BASELINE_WINDOW_SEC);
    all_no_cue   = local_add_mean_cue(all_no_cue,   no_t,   pupil_time, pupil_diam, cue_axis_sec, CUE_DISPLAY_SEC, PRE_EVENT_TIME, grip_thr_accid, has_eff, eff_time, eff_volt, BASELINE_CORRECT, BASELINE_WINDOW_SEC);

    % Fig 4: sound-aligned
    all_high_snd = local_add_mean_simple(all_high_snd, high_t, 'soundOnset',          pupil_time, pupil_diam, sound_axis_sec, PRE_SOUND_SEC, POST_SOUND_SEC, BASELINE_CORRECT, BASELINE_WINDOW_SEC);
    all_low_snd  = local_add_mean_simple(all_low_snd,  low_t,  'soundOnset',          pupil_time, pupil_diam, sound_axis_sec, PRE_SOUND_SEC, POST_SOUND_SEC, BASELINE_CORRECT, BASELINE_WINDOW_SEC);
    all_no_snd   = local_add_mean_simple(all_no_snd,   no_t,   'soundOnset',          pupil_time, pupil_diam, sound_axis_sec, PRE_SOUND_SEC, POST_SOUND_SEC, BASELINE_CORRECT, BASELINE_WINDOW_SEC);

    % Fig 5: localization click-aligned
    all_high_rsp = local_add_mean_simple(all_high_rsp, high_t, 'localizationClickTime', pupil_time, pupil_diam, resp_axis_sec, PRE_RESP_SEC, POST_RESP_SEC, BASELINE_CORRECT, BASELINE_WINDOW_SEC);
    all_low_rsp  = local_add_mean_simple(all_low_rsp,  low_t,  'localizationClickTime', pupil_time, pupil_diam, resp_axis_sec, PRE_RESP_SEC, POST_RESP_SEC, BASELINE_CORRECT, BASELINE_WINDOW_SEC);
    all_no_rsp   = local_add_mean_simple(all_no_rsp,   no_t,   'localizationClickTime', pupil_time, pupil_diam, resp_axis_sec, PRE_RESP_SEC, POST_RESP_SEC, BASELINE_CORRECT, BASELINE_WINDOW_SEC);

    % Fig 6: prediction click-aligned (only made predictions)
    pred_mask_h = ismember('predictionMade', high_t.Properties.VariableNames) & logical(high_t.predictionMade);
    pred_mask_l = ismember('predictionMade', low_t.Properties.VariableNames)  & logical(low_t.predictionMade);
    pred_mask_n = ismember('predictionMade', no_t.Properties.VariableNames)   & logical(no_t.predictionMade);
    all_high_prd = local_add_mean_simple(all_high_prd, high_t(pred_mask_h,:), 'predictionClickTime', pupil_time, pupil_diam, resp_axis_sec, PRE_RESP_SEC, POST_RESP_SEC, BASELINE_CORRECT, BASELINE_WINDOW_SEC);
    all_low_prd  = local_add_mean_simple(all_low_prd,  low_t(pred_mask_l,:),  'predictionClickTime', pupil_time, pupil_diam, resp_axis_sec, PRE_RESP_SEC, POST_RESP_SEC, BASELINE_CORRECT, BASELINE_WINDOW_SEC);
    all_no_prd   = local_add_mean_simple(all_no_prd,   no_t(pred_mask_n,:),   'predictionClickTime', pupil_time, pupil_diam, resp_axis_sec, PRE_RESP_SEC, POST_RESP_SEC, BASELINE_CORRECT, BASELINE_WINDOW_SEC);

    nLoaded = nLoaded + 1;
end

if nLoaded == 0, warning('No subjects loaded.'); return; end
if numel(allOffsets) > 1 && (max(allOffsets) - min(allOffsets)) > 0.010
    fprintf('WARNING: clock offsets vary by %.1f ms across subjects (%.1f to %.1f ms). Verify alignment.\n', ...
        (max(allOffsets)-min(allOffsets))*1000, min(allOffsets)*1000, max(allOffsets)*1000);
end
fprintf('Group average: n = %d subjects\n', nLoaded);

%% Colors
color_high = [0.3, 0.5, 0.3];
color_low  = [0.2, 0.3, 0.5];
color_no   = [0.7, 0.2, 0.2];

%% Figure 1: threshold-aligned
figure('Position', [100 100 1200 500]);
hold on;
hH = local_shaded(threshold_axis_ms, all_high_thr, color_high, 3.0);
hL = local_shaded(threshold_axis_ms, all_low_thr,  color_low,  3.0);
hN = local_shaded(threshold_axis_ms, all_no_thr,   color_no,   3.0);
xl1 = xline(0, '--k', 'Threshold', 'LineWidth', 1.5, 'LabelVerticalAlignment', 'bottom', 'FontSize', 14); xl1.HandleVisibility = 'off';
xl2 = xline(avg_threshold_to_sound_sec*1000, '--', 'Sound', 'LineWidth', 1.5, 'Color', [0.4 0.4 0.4], 'LabelVerticalAlignment', 'bottom', 'FontSize', 14); xl2.HandleVisibility = 'off';
xlabel('Time from Threshold (ms)', 'FontSize', 20);
ylabel('Pupil Area', 'FontSize', 20);
title('Group Average: Pupil Relative to Threshold', 'FontSize', 22);
if ~isempty(hH) && ~isempty(hL) && ~isempty(hN)
    legend([hH, hL, hN], {'HIGH','LOW','NO EFFORT'}, 'Location','best','FontSize',14);
end
xlim([min(threshold_axis_ms), max(threshold_axis_ms)]);
set(gca,'FontSize',16,'LineWidth',1.5); grid on;
text(0.98,0.04, sprintf('n = %d', nLoaded), 'Units','normalized', 'HorizontalAlignment','right', 'FontSize',14, 'Color',[0.4 0.4 0.4]);
hold off;
saveas(gcf, fullfile(groupFigureDir, 'group_threshold_aligned_pupil.png'));

%% Figure 2: squeeze-aligned
figure('Position', [100 100 1200 800]);
subplot(2,1,1); hold on;
hH2 = local_shaded(squeeze_axis_ms, all_high_sq, color_high, 3.0);
hL2 = local_shaded(squeeze_axis_ms, all_low_sq,  color_low,  3.0);
xl3 = xline(0, '--k', 'LineWidth', 1.5); xl3.HandleVisibility = 'off';
ylabel('Pupil Area', 'FontSize', 20);
title('Group Average: Pupil During Effort', 'FontSize', 22);
if ~isempty(hH2) && ~isempty(hL2)
    legend([hH2, hL2], {'HIGH','LOW'}, 'Location','best','FontSize',14);
end
xlim([min(squeeze_axis_ms), max(squeeze_axis_ms)]);
set(gca,'FontSize',16,'LineWidth',1.5); grid on;
text(0.98,0.04, sprintf('n = %d', nLoaded), 'Units','normalized', 'HorizontalAlignment','right', 'FontSize',14, 'Color',[0.4 0.4 0.4]);
hold off;

subplot(2,1,2); hold on;
if ~isempty(all_high_eff)
    hH3 = local_shaded(squeeze_axis_ms, all_high_eff*1000, color_high, 3.0);
    hL3 = local_shaded(squeeze_axis_ms, all_low_eff *1000, color_low,  3.0);
    if ~isempty(hH3) && ~isempty(hL3)
        legend([hH3, hL3], {'HIGH','LOW'}, 'Location','best','FontSize',14);
    end
end
xl4 = xline(0, '--k', 'LineWidth', 1.5); xl4.HandleVisibility = 'off';
xlabel('Time from Squeeze Onset (ms)', 'FontSize', 20);
ylabel('Grip Force (mV)', 'FontSize', 20);
title('Group Average: Handgrip Effort', 'FontSize', 22);
xlim([min(squeeze_axis_ms), max(squeeze_axis_ms)]);
set(gca,'FontSize',16,'LineWidth',1.5); grid on;
text(0.98,0.04, sprintf('n = %d', nLoaded), 'Units','normalized', 'HorizontalAlignment','right', 'FontSize',14, 'Color',[0.4 0.4 0.4]);
hold off;
saveas(gcf, fullfile(groupFigureDir, 'group_squeeze_aligned_pupil.png'));

%% Figure 3: cue-aligned
figure('Position', [100 100 900 500]); hold on;
hC_h = local_shaded(cue_axis_ms, all_high_cue, color_high, 3.0);
hC_l = local_shaded(cue_axis_ms, all_low_cue,  color_low,  3.0);
hC_n = local_shaded(cue_axis_ms, all_no_cue,   color_no,   3.0);
xl = xline(0,'--k','Cue','LineWidth',1.5,'LabelVerticalAlignment','bottom','FontSize',14); xl.HandleVisibility='off';
xlabel('Time from Effort Cue (ms)','FontSize',20); ylabel('Pupil Area','FontSize',20);
title('Group Average: Pupil During Anticipatory Window','FontSize',22);
if ~isempty(hC_h) && ~isempty(hC_l) && ~isempty(hC_n)
    legend([hC_h,hC_l,hC_n],{'HIGH','LOW','NO EFFORT'},'Location','best','FontSize',14); end
xlim([min(cue_axis_ms),max(cue_axis_ms)]);
set(gca,'FontSize',16,'LineWidth',1.5); grid on;
text(0.98,0.04,sprintf('n = %d',nLoaded),'Units','normalized','HorizontalAlignment','right','FontSize',14,'Color',[0.4 0.4 0.4]);
hold off;
saveas(gcf, fullfile(groupFigureDir, 'group_cue_aligned_pupil.png'));

%% Figure 4: sound-aligned
figure('Position', [100 100 900 500]); hold on;
hS_h = local_shaded(sound_axis_ms, all_high_snd, color_high, 3.0);
hS_l = local_shaded(sound_axis_ms, all_low_snd,  color_low,  3.0);
hS_n = local_shaded(sound_axis_ms, all_no_snd,   color_no,   3.0);
xl = xline(0,'--k','Sound','LineWidth',1.5,'LabelVerticalAlignment','bottom','FontSize',14); xl.HandleVisibility='off';
xlabel('Time from Sound Onset (ms)','FontSize',20); ylabel('Pupil Area','FontSize',20);
title('Group Average: Pupil Response to Sound','FontSize',22);
if ~isempty(hS_h) && ~isempty(hS_l) && ~isempty(hS_n)
    legend([hS_h,hS_l,hS_n],{'HIGH','LOW','NO EFFORT'},'Location','best','FontSize',14); end
xlim([min(sound_axis_ms),max(sound_axis_ms)]);
set(gca,'FontSize',16,'LineWidth',1.5); grid on;
text(0.98,0.04,sprintf('n = %d',nLoaded),'Units','normalized','HorizontalAlignment','right','FontSize',14,'Color',[0.4 0.4 0.4]);
hold off;
saveas(gcf, fullfile(groupFigureDir, 'group_sound_aligned_pupil.png'));

%% Figure 5: localization click-aligned
figure('Position', [100 100 900 500]); hold on;
hR_h = local_shaded(resp_axis_ms, all_high_rsp, color_high, 3.0);
hR_l = local_shaded(resp_axis_ms, all_low_rsp,  color_low,  3.0);
hR_n = local_shaded(resp_axis_ms, all_no_rsp,   color_no,   3.0);
xl = xline(0,'--k','Report','LineWidth',1.5,'LabelVerticalAlignment','bottom','FontSize',14); xl.HandleVisibility='off';
xlabel('Time from Localization Click (ms)','FontSize',20); ylabel('Pupil Area','FontSize',20);
title('Group Average: Pupil Around Localization Report','FontSize',22);
if ~isempty(hR_h) && ~isempty(hR_l) && ~isempty(hR_n)
    legend([hR_h,hR_l,hR_n],{'HIGH','LOW','NO EFFORT'},'Location','best','FontSize',14); end
xlim([min(resp_axis_ms),max(resp_axis_ms)]);
set(gca,'FontSize',16,'LineWidth',1.5); grid on;
text(0.98,0.04,sprintf('n = %d',nLoaded),'Units','normalized','HorizontalAlignment','right','FontSize',14,'Color',[0.4 0.4 0.4]);
hold off;
saveas(gcf, fullfile(groupFigureDir, 'group_localization_click_aligned_pupil.png'));

%% Figure 6: prediction click-aligned
figure('Position', [100 100 900 500]); hold on;
hP_h = local_shaded(resp_axis_ms, all_high_prd, color_high, 3.0);
hP_l = local_shaded(resp_axis_ms, all_low_prd,  color_low,  3.0);
hP_n = local_shaded(resp_axis_ms, all_no_prd,   color_no,   3.0);
xl = xline(0,'--k','Prediction','LineWidth',1.5,'LabelVerticalAlignment','bottom','FontSize',14); xl.HandleVisibility='off';
xlabel('Time from Prediction Click (ms)','FontSize',20); ylabel('Pupil Area','FontSize',20);
title('Group Average: Pupil Around Prediction Report','FontSize',22);
if ~isempty(hP_h) && ~isempty(hP_l) && ~isempty(hP_n)
    legend([hP_h,hP_l,hP_n],{'HIGH','LOW','NO EFFORT'},'Location','best','FontSize',14); end
xlim([min(resp_axis_ms),max(resp_axis_ms)]);
set(gca,'FontSize',16,'LineWidth',1.5); grid on;
text(0.98,0.04,sprintf('n = %d',nLoaded),'Units','normalized','HorizontalAlignment','right','FontSize',14,'Color',[0.4 0.4 0.4]);
hold off;
saveas(gcf, fullfile(groupFigureDir, 'group_prediction_click_aligned_pupil.png'));

end

%% -----------------------------------------------------------------------
function out = local_add_mean(out, trials_sub, t0_vec, mode, p_time, p_diam, ax, pre, post, do_bl, bl_win)
mat = [];
for i = 1:height(trials_sub)
    if strcmp(mode,'squeeze')
        t0 = double(t0_vec(i));
    else
        t0 = t0_vec(i);
    end
    if ~isfinite(t0), continue; end
    idx = find(p_time >= t0 - pre - 1 & p_time <= t0 + post + 1);
    if isempty(idx), continue; end
    row = interp1(p_time(idx) - t0, p_diam(idx), ax, 'linear', NaN);
    % Baseline correction: subtract mean pupil during fixation window before cueOnset
    if do_bl && ismember('cueOnset', trials_sub.Properties.VariableNames)
        t_cue = double(trials_sub.cueOnset(i));
        if isfinite(t_cue)
            bl_idx = find(p_time >= t_cue + bl_win(1) & p_time <= t_cue + bl_win(2));
            bl_mean = mean(p_diam(bl_idx), 'omitnan');
            if isfinite(bl_mean), row = row - bl_mean; end
        end
    end
    mat = [mat; row]; 
end
if isempty(mat), out = [out; nan(1,numel(ax))];
else,            out = [out; mean(mat,1,'omitnan')]; end
end

function out = local_add_mean_no(out, no_t, p_time, p_diam, ax, pre, post, delay, do_bl, bl_win)
mat = [];
for i = 1:height(no_t)
    t0 = double(no_t.soundOnset(i)) - delay;
    if ~isfinite(t0), continue; end
    idx = find(p_time >= t0 - pre - 1 & p_time <= t0 + post + 1);
    if isempty(idx), continue; end
    row = interp1(p_time(idx) - t0, p_diam(idx), ax, 'linear', NaN);
    % Baseline correction: subtract mean pupil during fixation window before cueOnset
    if do_bl && ismember('cueOnset', no_t.Properties.VariableNames)
        t_cue = double(no_t.cueOnset(i));
        if isfinite(t_cue)
            bl_idx = find(p_time >= t_cue + bl_win(1) & p_time <= t_cue + bl_win(2));
            bl_mean = mean(p_diam(bl_idx), 'omitnan');
            if isfinite(bl_mean), row = row - bl_mean; end
        end
    end
    mat = [mat; row]; 
end
if isempty(mat), out = [out; nan(1,numel(ax))];
else,            out = [out; mean(mat,1,'omitnan')]; end
end

function out = local_add_mean_eff(out, t0_vec, eff_time, eff_volt, ax, pre, post)
mat = [];
for i = 1:numel(t0_vec)
    t0 = double(t0_vec(i));
    if ~isfinite(t0), continue; end
    idx = find(eff_time >= t0 - pre - 1 & eff_time <= t0 + post + 1);
    if isempty(idx), continue; end
    row = interp1(eff_time(idx) - t0, eff_volt(idx), ax, 'linear', NaN);
    row(isnan(row)) = 0;  % drop to zero outside squeeze window (consistent with single-subject script)
    mat = [mat; row]; 
end
if isempty(mat), out = [out; nan(1,numel(ax))];
else,            out = [out; mean(mat,1,'omitnan')]; end
end

function out = local_add_mean_simple(out, trials_sub, col, p_time, p_diam, ax, pre, post, do_bl, bl_win)
% Average pupil epoch aligned to trials_sub.(col), one row per subject appended.
mat = [];
for i = 1:height(trials_sub)
    t0 = double(trials_sub.(col)(i));
    if ~isfinite(t0), continue; end
    idx = find(p_time >= t0 - pre - 1 & p_time <= t0 + post + 1);
    if isempty(idx), continue; end
    row = interp1(p_time(idx) - t0, p_diam(idx), ax, 'linear', NaN);
    if do_bl && ismember('cueOnset', trials_sub.Properties.VariableNames)
        t_cue = double(trials_sub.cueOnset(i));
        if isfinite(t_cue)
            bl_idx = p_time >= t_cue + bl_win(1) & p_time <= t_cue + bl_win(2);
            bl_m = mean(p_diam(bl_idx), 'omitnan');
            if isfinite(bl_m), row = row - bl_m; end
        end
    end
    mat = [mat; row]; 
end
if isempty(mat), out = [out; nan(1,numel(ax))];
else,            out = [out; mean(mat,1,'omitnan')]; end
end

function out = local_add_mean_cue(out, trials_sub, p_time, p_diam, ax, cue_dur, pre, grip_thr, has_eff, eff_time, eff_volt, do_bl, bl_win)
% Cue-aligned epoch; skips trial if accidental grip detected.
mat = [];
for i = 1:height(trials_sub)
    t_cue = double(trials_sub.cueOnset(i));
    if ~isfinite(t_cue), continue; end
    if has_eff
        gi = eff_time >= t_cue & eff_time <= t_cue + cue_dur;
        if any(gi) && max(eff_volt(gi)) > grip_thr, continue; end
    end
    idx = find(p_time >= t_cue - pre - 1 & p_time <= t_cue + cue_dur + 1);
    if isempty(idx), continue; end
    row = interp1(p_time(idx) - t_cue, p_diam(idx), ax, 'linear', NaN);
    if do_bl
        bl_idx = p_time >= t_cue + bl_win(1) & p_time <= t_cue + bl_win(2);
        bl_m = mean(p_diam(bl_idx), 'omitnan');
        if isfinite(bl_m), row = row - bl_m; end
    end
    mat = [mat; row]; 
end
if isempty(mat), out = [out; nan(1,numel(ax))];
else,            out = [out; mean(mat,1,'omitnan')]; end
end

function h = local_shaded(ax_ms, subj_mat, clr, lw)
h = [];
if isempty(subj_mat) || all(isnan(subj_mat(:))), return; end
m   = mean(subj_mat, 1, 'omitnan');
n   = sum(~all(isnan(subj_mat),2));
sem = std(subj_mat, 0, 1, 'omitnan') / sqrt(max(1,n));
H = shadedErrorBar(ax_ms, m, sem, {'-','Color',clr,'LineWidth',lw}, 1);
h = H.mainLine;
end
