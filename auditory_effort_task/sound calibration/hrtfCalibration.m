function result = hrtfCalibration(subjectID, whichComp, varargin)
% HRTFCALIBRATION  Pick the best HRTF for one participant and save it for the task.
%
%   result = hrtfCalibration('sub001')          % Mac (whichComp = 1)
%   result = hrtfCalibration('sub001', 2)       % lab Windows computer
%   result = hrtfCalibration('sub001', 2, 'simulate', true)   % dry run, no participant, no audio
%
% Run this on a separate day, before the training run. It takes about 3 minutes (48 sounds).
%
% WHAT HAPPENS (also printed step by step while it runs)
%   1. Loads the panel of candidate HRTFs (PANEL below) from the task's sound root
%      (paths.sounds.sonicomFrontRoot, i.e. the same folder the task plays from) and the
%      experiment stimulus (pulses_5x50ms), TEST_ANGLES x N_REPS per HRTF, fully shuffled.
%   2. The participant hears each sound and clicks on a front arc (LEFT ... FRONT ... RIGHT)
%      where it came from. No feedback, no mention of front/back, no front/back option.
%   3. Each HRTF is scored (all in degrees, error = clicked angle - true angle):
%        absErr  = mean |error|                        (overall accuracy, includes the bias)
%        bias    = mean error                          (constant shift: negative = clicks left of true)
%        scatter = SD of error                         (trial-to-trial noise once the bias is removed)
%        slope   = regression of clicked on true angle (1 = full left-right spread, <1 = compressed)
%      Ranked by scatter, then slope closest to 1: a constant bias is a per-person offset the
%      analysis can absorb, scatter is pure noise in the reports. The experimenter can override.
%   4. A left-to-right sweep of the winner is played so you both hear it is in order.
%   5. Only now the participant is asked once whether the sounds seemed to come from in front
%      or from behind (documented in result.frontBack, not used for anything).
%   6. Saves  <calibrationDataDir>/<subjectID>_sonicom_calibration_result.mat (+ .json).
%      auditory_paths(whichComp, subjectID, sessionNum) reads result.selectedHRTF from it and
%      resolves the sounds to <sonicomFrontRoot>/<selectedHRTF>/pulses_5x50ms/.
%
% Angle convention: -90 = participant's left, 0 = front, +90 = right (as in the wav names).
% Requires: auditory_paths.m on the path (task_code folder), the panel HRTF folders under the
% sound root (see exportHrtfPanel.m), MATLAB audioplayer (default Windows output device must
% be the task headphones).

%% ===================== SETTINGS =====================
PANEL       = {'P0028', 'P0012', 'P0005', 'P0001'};   % candidate HRTFs (folders under the sound root); 4 keeps it short
TEST_ANGLES = [-75 -45 -15 15 45 75];   % 6 test directions (deg): 0 is the least diagnostic, +-90 hits the arc ends
N_REPS      = 2;              % repetitions per angle per HRTF (4 x 6 x 2 = 48 sounds, ~3 min)
STIM_NAME   = 'pulses_5x50ms';% the experiment stimulus
ALLOW_REPLAY = true;          % 'Replay' button (replays are counted, not penalised)
PAUSE_AFTER_CLICK_SEC = 0.6;  % gap after each response
SWEEP_ANGLES = -90:30:90;     % confirmation sweep of the winner
POOR_SCATTER_DEG = 25;        % flag the calibration as poor if the best HRTF's scatter is above this
POOR_SLOPE       = 0.5;       % ... or its response slope is below this
ASK_EXPERIMENTER_TO_CONFIRM = true;   % Enter to accept the winner, or type another panel ID
%% ====================================================

if nargin < 1 || isempty(subjectID)
    answ = inputdlg({'Participant ID, e.g. sub001:'}, 'HRTF calibration', [1 50], {'sub001'});
    if isempty(answ), return; end
    subjectID = strtrim(answ{1});
end
if nargin < 2 || isempty(whichComp), whichComp = 1; end
opts = struct('simulate', false);
for i = 1:2:numel(varargin), opts.(varargin{i}) = varargin{i+1}; end
subjectID = char(subjectID);

%% Step 1: paths, panel, sounds
paths    = auditory_paths(whichComp);            % machine paths only (no subject yet)
soundRoot = paths.sounds.sonicomFrontRoot;
calibDir  = paths.sounds.calibrationDataDir;
if isempty(soundRoot) || isempty(calibDir)
    error('hrtfCalibration: fill in paths.sounds.sonicomFrontRoot and paths.sounds.calibrationDataDir for whichComp = %d in auditory_paths.m.', whichComp);
end
if ~exist(calibDir, 'dir'), mkdir(calibDir); end
resultFile = fullfile(calibDir, sprintf('%s_sonicom_calibration_result.mat', subjectID));
jsonFile   = fullfile(calibDir, sprintf('%s_sonicom_calibration_result.json', subjectID));
if exist(resultFile, 'file') == 2 && ~opts.simulate
    old = load(resultFile, 'result');
    fprintf('%s already has an HRTF assigned: %s (%s).\n', subjectID, old.result.selectedHRTF, local_field(old.result, 'assignmentMethod', '?'));
    c = input('Run the calibration again and overwrite it? (y/n): ', 's');
    if ~strcmpi(c, 'y'), fprintf('Cancelled.\n'); result = old.result; return; end
end

fprintf('\n=== HRTF calibration: %s ===\n', subjectID);
fprintf('Step 1/6  Sound root: %s\n', soundRoot);
nP = numel(PANEL);
for p = 1:nP
    d = fullfile(soundRoot, PANEL{p}, STIM_NAME);
    if ~exist(d, 'dir') || isempty(dir(fullfile(d, '*.wav')))
        avail = dir(fullfile(soundRoot, 'P*')); avail = avail([avail.isdir]);
        error(['HRTF %s has no %s folder under the sound root.\nAvailable there: %s\n' ...
               'Copy the panel with exportHrtfPanel.m or edit PANEL at the top of this file.'], ...
               PANEL{p}, STIM_NAME, strjoin({avail.name}, ', '));
    end
end
nA = numel(TEST_ANGLES);
[iP, iA, iR] = ndgrid(1:nP, 1:nA, 1:N_REPS);
order  = randperm(numel(iP))';                                 % fully shuffled across HRTFs, angles and reps
trialP = iP(order); trialA = iA(order); trialR = iR(order);    % column vectors
nTrials = numel(order);
fprintf('          Panel: %s | %d angles x %d reps = %d sounds\n', strjoin(PANEL, ' '), nA, N_REPS, nTrials);

% preload the wavs (small files, avoids disk delays between sound and response)
snd = cell(nP, nA); fsAll = nan(nP, nA);
if ~opts.simulate
    for p = 1:nP
        for a = 1:nA
            f = fullfile(soundRoot, PANEL{p}, STIM_NAME, sprintf('az_%+04d_%s.wav', TEST_ANGLES(a), PANEL{p}));
            if exist(f, 'file') ~= 2, error('Missing wav: %s', f); end
            [snd{p, a}, fsAll(p, a)] = audioread(f);
        end
    end
end

%% Step 2: trials
fprintf('Step 2/6  Participant: headphones on. Press START in the window.\n');
hrtfCol  = reshape(PANEL(trialP), [], 1);
angleCol = reshape(TEST_ANGLES(trialA), [], 1);
T = table((1:nTrials)', hrtfCol, angleCol, trialR(:), nan(nTrials, 1), nan(nTrials, 1), nan(nTrials, 1), zeros(nTrials, 1), ...
    'VariableNames', {'trial', 'hrtfID', 'trueAngle', 'rep', 'responseAngle', 'error', 'rt', 'nReplays'});
aborted = false;

if opts.simulate
    % dry run: a made-up participant, different quality per HRTF (only to exercise the pipeline)
    quality = 8 + 12 * rand(1, nP);
    for t = 1:nTrials
        resp = TEST_ANGLES(trialA(t)) * (0.7 + 0.3 * rand) + quality(trialP(t)) * randn;
        T.responseAngle(t) = max(-90, min(90, resp));
        T.rt(t) = 0.8 + 0.4 * rand;
    end
else
    ui = local_make_ui(subjectID, ALLOW_REPLAY);
    local_wait_for_start(ui);
    for t = 1:nTrials
        if ~ishandle(ui.fig) || ui.state.abort(), aborted = true; break; end
        y = snd{trialP(t), trialA(t)}; fs = fsAll(trialP(t), trialA(t));
        [resp, rt, nRep, aborted] = local_one_trial(ui, y, fs, t, nTrials, PAUSE_AFTER_CLICK_SEC);
        if aborted, break; end
        T.responseAngle(t) = resp; T.rt(t) = rt; T.nReplays(t) = nRep;
    end
end
if ~opts.simulate && aborted && ishandle(ui.fig), local_force_close(ui.fig); end
T.error = T.responseAngle - T.trueAngle;
done = isfinite(T.responseAngle);
fprintf('          %d of %d responses collected%s\n', sum(done), nTrials, local_iff(aborted, ' (ABORTED)', ''));

%% Step 3: score
S = local_score(T(done, :), PANEL);
fprintf('Step 3/6  Scores in degrees (ranked by scatter = noise after removing the bias; slope near 1 is better):\n');
fprintf('          %-8s %4s %8s %8s %8s %6s\n', 'HRTF', 'n', 'absErr', 'bias', 'scatter', 'slope');
for p = 1:height(S)
    fprintf('          %-8s %4d %8.1f %+8.1f %8.1f %6.2f\n', S.hrtfID{p}, S.n(p), S.meanAbsError(p), S.bias(p), S.scatter(p), S.slope(p));
end
if aborted || sum(done) == 0
    result = local_result(subjectID, '', true, T, S, PANEL, TEST_ANGLES, N_REPS, STIM_NAME, soundRoot, struct(), true);
    save(resultFile, 'result'); local_write_json(jsonFile, result);
    fprintf('Aborted: partial data saved to %s (no HRTF selected; run again).\n', resultFile);
    return;
end
best = S.hrtfID{1};
poor = S.scatter(1) > POOR_SCATTER_DEG || S.slope(1) < POOR_SLOPE;

%% Step 4: choose (experimenter can override), confirmation sweep
selected = best;
if ASK_EXPERIMENTER_TO_CONFIRM && ~opts.simulate
    c = strtrim(input(sprintf('Step 4/6  Best is %s (scatter %.1f deg, bias %+.1f). Enter to accept, or type another panel ID: ', best, S.scatter(1), S.bias(1)), 's'));
    if ~isempty(c)
        if ~any(strcmpi(PANEL, c)), error('%s is not in the panel (%s).', c, strjoin(PANEL, ' ')); end
        selected = PANEL{strcmpi(PANEL, c)};
    end
else
    fprintf('Step 4/6  Best is %s (scatter %.1f deg, bias %+.1f).\n', best, S.scatter(1), S.bias(1));
end
if poor
    fprintf('          WARNING: poor calibration (scatter > %d deg or slope < %.1f). Saved with poorCalibrationFlag = true.\n', POOR_SCATTER_DEG, POOR_SLOPE);
end
if ~opts.simulate
    fprintf('          Playing the left-to-right sweep with %s...\n', selected);
    local_sweep(ui, soundRoot, selected, STIM_NAME, SWEEP_ANGLES);
end

%% Step 5: front / back question (only now, and only for the record)
frontBack = struct('answer', 'not asked', 'note', '');
if ~opts.simulate
    fprintf('Step 5/6  Front/back question on screen.\n');
    if ishandle(ui.fig), delete(ui.fig); end
    ans1 = questdlg('One last question: overall, did the sounds seem to come from in front of you or from behind you?', ...
        'One last question', 'In front', 'Behind', 'Mixed / not sure', 'Mixed / not sure');
    if isempty(ans1), ans1 = 'no answer'; end
    frontBack.answer = ans1;
    nt = inputdlg({'Experimenter note (optional):'}, 'Note', [1 60], {''});
    if ~isempty(nt), frontBack.note = strtrim(nt{1}); end
else
    frontBack.answer = 'simulated';
end

%% Step 6: save
result = local_result(subjectID, selected, poor, T, S, PANEL, TEST_ANGLES, N_REPS, STIM_NAME, soundRoot, frontBack, false);
result.simulated = opts.simulate;
save(resultFile, 'result');
local_write_json(jsonFile, result);
fprintf('Step 6/6  Saved %s\n', resultFile);
fprintf('          Selected HRTF: %s  |  task sounds: %s\n', selected, fullfile(soundRoot, selected, STIM_NAME));
fprintf('          Front/back report: %s\n\n', frontBack.answer);
end


%% ======================================================================
function S = local_score(T, panel)
n = zeros(numel(panel), 1); mae = nan(numel(panel), 1); bias = nan(numel(panel), 1);
scatter = nan(numel(panel), 1); slope = nan(numel(panel), 1);
for p = 1:numel(panel)
    m = strcmp(T.hrtfID, panel{p});
    n(p) = sum(m);
    if n(p) == 0, continue; end
    e = T.error(m); x = T.trueAngle(m); y = T.responseAngle(m);
    mae(p) = mean(abs(e)); bias(p) = mean(e);
    if n(p) >= 2, scatter(p) = std(e); end
    if n(p) >= 3 && std(x) > 0
        c = polyfit(x, y, 1); slope(p) = c(1);
    end
end
S = table(panel(:), n, mae, bias, scatter, slope, 'VariableNames', {'hrtfID', 'n', 'meanAbsError', 'bias', 'scatter', 'slope'});
key = scatter; key(isnan(key)) = inf;
[~, ord] = sortrows([key, abs(1 - slope)]);   % least scatter first, then slope closest to 1
S = S(ord, :);
end

function result = local_result(subjectID, selected, poor, T, S, panel, angles, nReps, stimName, soundRoot, frontBack, aborted)
result = struct();
result.subjectID            = subjectID;
result.selectedHRTF         = selected;
result.poorCalibrationFlag  = logical(poor);
result.aborted              = logical(aborted);
result.assignmentMethod     = 'calibration';
result.assignedBy           = 'hrtfCalibration';
result.assignedDate         = datestr(now, 'yyyy-mm-dd HH:MM:SS');
result.panel                = panel;
result.testAngles           = angles;
result.nReps                = nReps;
result.stimulusName         = stimName;
result.soundRoot            = soundRoot;
result.angleConvention      = '-90 left, 0 front, +90 right (task internal angle = this + 180)';
result.trials               = T;
result.scoreTable           = S;
result.frontBack            = frontBack;
result.correctionTable      = table((-90:90)', (-90:90)', 'VariableNames', {'desiredAngle', 'renderedAngleToPlay'});
end

function local_write_json(jsonFile, result)
j = struct('subjectID', result.subjectID, 'selectedHRTF', result.selectedHRTF, 'poorCalibrationFlag', result.poorCalibrationFlag, ...
    'aborted', result.aborted, 'assignmentMethod', result.assignmentMethod, 'assignedDate', result.assignedDate, ...
    'panel', {result.panel}, 'frontBack', result.frontBack);
if ~isempty(result.scoreTable)
    j.scores = struct('hrtfID', {result.scoreTable.hrtfID'}, 'meanAbsError', result.scoreTable.meanAbsError', ...
        'bias', result.scoreTable.bias', 'scatter', result.scoreTable.scatter', 'slope', result.scoreTable.slope', 'n', result.scoreTable.n');
end
fid = fopen(jsonFile, 'w');
if fid >= 0, fwrite(fid, jsonencode(j)); fclose(fid); end
end

function v = local_field(s, f, d)
if isstruct(s) && isfield(s, f) && ~isempty(s.(f)), v = s.(f); else, v = d; end
end

function s = local_iff(c, a, b)
if c, s = a; else, s = b; end
end


%% ======================= GUI (front arc, click to respond) =======================
function ui = local_make_ui(subjectID, allowReplay)
ui = struct();
ui.fig = figure('Name', sprintf('Sound localization: %s', subjectID), 'NumberTitle', 'off', 'MenuBar', 'none', ...
    'ToolBar', 'none', 'Units', 'normalized', 'Position', [0.15 0.10 0.70 0.80], 'Color', [1 1 1], ...
    'CloseRequestFcn', @(src, ev) local_close(src));
ud = struct('phase', 'idle', 'click', [], 'replay', false, 'start', false, 'abort', false);
set(ui.fig, 'UserData', ud);
set(ui.fig, 'WindowButtonDownFcn', @(src, ev) local_on_click(src));

ui.title = uicontrol(ui.fig, 'Style', 'text', 'Units', 'normalized', 'Position', [0.05 0.90 0.90 0.07], ...
    'String', 'You will hear short sounds. After each one, click on the arc where the sound came from.', ...
    'FontSize', 15, 'BackgroundColor', [1 1 1]);
ui.status = uicontrol(ui.fig, 'Style', 'text', 'Units', 'normalized', 'Position', [0.05 0.84 0.90 0.05], ...
    'String', '', 'FontSize', 14, 'FontWeight', 'bold', 'BackgroundColor', [1 1 1]);

ui.ax = axes('Parent', ui.fig, 'Units', 'normalized', 'Position', [0.10 0.22 0.80 0.60]);
hold(ui.ax, 'on'); axis(ui.ax, 'equal'); axis(ui.ax, 'off');
xlim(ui.ax, [-1.3 1.3]); ylim(ui.ax, [-0.25 1.3]);
plot(ui.ax, sind(-90:1:90), cosd(-90:1:90), '-', 'LineWidth', 5, 'Color', [0.1 0.1 0.1]);
plot(ui.ax, 0, 0, 'o', 'MarkerSize', 14, 'MarkerFaceColor', [0.4 0.4 0.4], 'MarkerEdgeColor', 'none');   % the listener
for a = -90:30:90
    plot(ui.ax, [0.95 1.05] * sind(a), [0.95 1.05] * cosd(a), '-', 'Color', [0.5 0.5 0.5], 'LineWidth', 1.5);
end
text(ui.ax, -1.18, 0, 'LEFT',  'HorizontalAlignment', 'center', 'FontSize', 14, 'FontWeight', 'bold');
text(ui.ax,  1.18, 0, 'RIGHT', 'HorizontalAlignment', 'center', 'FontSize', 14, 'FontWeight', 'bold');
text(ui.ax,  0, 1.18, 'FRONT', 'HorizontalAlignment', 'center', 'FontSize', 14, 'FontWeight', 'bold');
ui.marker = plot(ui.ax, NaN, NaN, 'o', 'MarkerSize', 20, 'MarkerFaceColor', [0.85 0.15 0.15], 'MarkerEdgeColor', 'k', 'LineWidth', 1.5);
ui.line   = plot(ui.ax, [NaN NaN], [NaN NaN], '-', 'Color', [0.85 0.15 0.15], 'LineWidth', 2);

ui.startBtn = uicontrol(ui.fig, 'Style', 'pushbutton', 'Units', 'normalized', 'Position', [0.40 0.06 0.20 0.09], ...
    'String', 'START', 'FontSize', 16, 'FontWeight', 'bold', 'Callback', @(src, ev) local_set_flag(ui.fig, 'start'));
ui.replayBtn = uicontrol(ui.fig, 'Style', 'pushbutton', 'Units', 'normalized', 'Position', [0.72 0.06 0.20 0.09], ...
    'String', 'Replay sound', 'FontSize', 13, 'Visible', local_iff(allowReplay, 'on', 'off'), 'Enable', 'off', ...
    'Callback', @(src, ev) local_set_flag(ui.fig, 'replay'));
ui.state.abort = @() local_get_flag(ui.fig, 'abort');
drawnow;
end

function local_set_flag(fig, name)
if ~ishandle(fig), return; end
ud = get(fig, 'UserData'); ud.(name) = true; set(fig, 'UserData', ud);
end

function v = local_get_flag(fig, name)
v = true;
if ~ishandle(fig), return; end
ud = get(fig, 'UserData'); v = logical(ud.(name));
end

function local_force_close(fig)
if ~ishandle(fig), return; end
ud = get(fig, 'UserData'); ud.phase = 'done'; set(fig, 'UserData', ud);
delete(fig);
end

function local_close(fig)
if ~ishandle(fig), return; end
ud = get(fig, 'UserData');
if isstruct(ud) && isfield(ud, 'phase') && ~strcmp(ud.phase, 'done')
    ud.abort = true; set(fig, 'UserData', ud);   % the trial loop saves partial data and closes it
    set(fig, 'Name', 'Stopping...');
    return;
end
delete(fig);
end

function local_on_click(fig)
ud = get(fig, 'UserData');
if ~strcmp(ud.phase, 'respond'), return; end
ax = findobj(fig, 'Type', 'axes');
pt = get(ax(1), 'CurrentPoint'); x = pt(1, 1); y = pt(1, 2);
if x < -1.3 || x > 1.3 || y < -0.25 || y > 1.3, return; end   % outside the drawing
if y < 0, y = 0; end                                             % below the listener: count as the nearest side
if x == 0 && y == 0, return; end
ang = atan2d(x, y);                                              % 0 = front, +90 = right, -90 = left
ud.click = max(-90, min(90, ang));
set(fig, 'UserData', ud);
end

function local_wait_for_start(ui)
set(ui.status, 'String', 'Press START when you are ready.');
while ishandle(ui.fig) && ~local_get_flag(ui.fig, 'start') && ~local_get_flag(ui.fig, 'abort')
    pause(0.05); drawnow;
end
if ishandle(ui.fig), set(ui.startBtn, 'Visible', 'off'); end
end

function [resp, rt, nRep, aborted] = local_one_trial(ui, y, fs, t, nTrials, pauseSec)
resp = NaN; rt = NaN; nRep = 0; aborted = false;
set(ui.marker, 'XData', NaN, 'YData', NaN); set(ui.line, 'XData', [NaN NaN], 'YData', [NaN NaN]);
set(ui.status, 'String', sprintf('Sound %d of %d: listen...', t, nTrials));
set(ui.replayBtn, 'Enable', 'off');
ud = get(ui.fig, 'UserData'); ud.phase = 'listen'; ud.click = []; ud.replay = false; set(ui.fig, 'UserData', ud);
drawnow;
local_play_blocking(ui, y, fs);
if ~ishandle(ui.fig) || local_get_flag(ui.fig, 'abort'), aborted = true; return; end
set(ui.status, 'String', 'Click on the arc where the sound came from.');
set(ui.replayBtn, 'Enable', 'on');
ud = get(ui.fig, 'UserData'); ud.phase = 'respond'; set(ui.fig, 'UserData', ud);
t0 = tic;
while ishandle(ui.fig)
    ud = get(ui.fig, 'UserData');
    if ud.abort, aborted = true; return; end
    if ud.replay
        nRep = nRep + 1; ud.replay = false; ud.phase = 'listen'; set(ui.fig, 'UserData', ud);
        set(ui.replayBtn, 'Enable', 'off'); set(ui.status, 'String', 'Listen...'); drawnow;
        local_play_blocking(ui, y, fs);
        if ~ishandle(ui.fig), aborted = true; return; end
        ud = get(ui.fig, 'UserData'); ud.phase = 'respond'; set(ui.fig, 'UserData', ud);
        set(ui.replayBtn, 'Enable', 'on'); set(ui.status, 'String', 'Click on the arc where the sound came from.');
        t0 = tic;
    end
    if ~isempty(ud.click)
        resp = ud.click; rt = toc(t0);
        set(ui.marker, 'XData', sind(resp), 'YData', cosd(resp));
        set(ui.line, 'XData', [0 sind(resp)], 'YData', [0 cosd(resp)]);
        set(ui.replayBtn, 'Enable', 'off');
        ud.phase = 'idle'; set(ui.fig, 'UserData', ud);
        drawnow; pause(pauseSec);
        return;
    end
    pause(0.02); drawnow;
end
aborted = true;
end

function local_play_blocking(ui, y, fs)
player = audioplayer(y, fs);
play(player);
while ishandle(ui.fig) && strcmp(player.Running, 'on')
    if local_get_flag(ui.fig, 'abort'), try, stop(player); catch, end, return; end
    pause(0.01); drawnow;
end
end

function local_sweep(ui, soundRoot, hrtfID, stimName, angles)
if ~ishandle(ui.fig), return; end
set(ui.title, 'String', 'Now just listen: the sounds go from your left to your right.');
set(ui.replayBtn, 'Visible', 'off');
ud = get(ui.fig, 'UserData'); ud.phase = 'sweep'; set(ui.fig, 'UserData', ud);
for a = angles
    if ~ishandle(ui.fig) || local_get_flag(ui.fig, 'abort'), return; end
    f = fullfile(soundRoot, hrtfID, stimName, sprintf('az_%+04d_%s.wav', a, hrtfID));
    if exist(f, 'file') ~= 2, continue; end
    [y, fs] = audioread(f);
    set(ui.marker, 'XData', sind(a), 'YData', cosd(a)); set(ui.line, 'XData', [0 sind(a)], 'YData', [0 cosd(a)]);
    set(ui.status, 'String', sprintf('%+d', a)); drawnow;
    local_play_blocking(ui, y, fs);
    pause(0.3);
end
ud = get(ui.fig, 'UserData'); ud.phase = 'done'; set(ui.fig, 'UserData', ud);
set(ui.status, 'String', 'Done. Thank you!'); drawnow; pause(0.8);
end
