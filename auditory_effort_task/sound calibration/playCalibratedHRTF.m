function playCalibratedHRTF(subjectID, whichComp, angles)
% PLAYCALIBRATEDHRTF  Quick check on a session day: play the participant's assigned HRTF
% from left to right with the arc display. No questions, no data saved.
%
%   playCalibratedHRTF('sub001')            % Mac
%   playCalibratedHRTF('sub001', 2)         % lab Windows computer
%   playCalibratedHRTF('sub001', 2, -90:30:90)
%
% Reads <calibrationDataDir>/<subjectID>_sonicom_calibration_result.mat (hrtfCalibration or
% assignHRTF) and plays <sonicomFrontRoot>/<selectedHRTF>/pulses_5x50ms/az_*.wav, i.e. exactly
% the files the task will load. Use it to confirm headphones are on the right ears.

if nargin < 1 || isempty(subjectID)
    answ = inputdlg({'Participant ID, e.g. sub001:'}, 'Play calibrated HRTF', [1 50], {'sub001'});
    if isempty(answ), return; end
    subjectID = strtrim(answ{1});
end
if nargin < 2 || isempty(whichComp), whichComp = 1; end
if nargin < 3 || isempty(angles), angles = -90:15:90; end
angles = round(angles(:)'); angles = angles(angles >= -90 & angles <= 90);
STIM_NAME = 'pulses_5x50ms';

paths      = auditory_paths(whichComp);
calibDir   = paths.sounds.calibrationDataDir;
stimRoot   = paths.sounds.sonicomFrontRoot;
resultFile = fullfile(calibDir, sprintf('%s_sonicom_calibration_result.mat', subjectID));
if exist(resultFile, 'file') ~= 2
    error('No calibration result for %s: %s\nRun hrtfCalibration(''%s'', %d) first.', subjectID, resultFile, subjectID, whichComp);
end
S = load(resultFile, 'result'); r = S.result;
if (isfield(r, 'aborted') && r.aborted) || ~isfield(r, 'selectedHRTF') || isempty(r.selectedHRTF)
    error('%s has no selected HRTF (calibration aborted?). Run hrtfCalibration again.', subjectID);
end
hrtfID  = char(r.selectedHRTF);
wavDir  = fullfile(stimRoot, hrtfID, STIM_NAME);
if ~exist(wavDir, 'dir') || isempty(dir(fullfile(wavDir, '*.wav')))
    error('Sounds for %s not found: %s\n(copy the panel with exportHrtfPanel or fix paths.sounds.sonicomFrontRoot)', hrtfID, wavDir);
end
fprintf('%s: HRTF %s (%s). Playing %s\n', subjectID, hrtfID, char(string(r.assignmentMethod)), mat2str(angles));

%% Arc display
fig = figure('Name', sprintf('%s: HRTF %s', subjectID, hrtfID), 'NumberTitle', 'off', 'MenuBar', 'none', 'ToolBar', 'none', ...
    'Units', 'normalized', 'Position', [0.2 0.15 0.6 0.7], 'Color', [1 1 1], 'CloseRequestFcn', @(src, ev) local_close(src));
setappdata(fig, 'stop', false);
uicontrol(fig, 'Style', 'text', 'Units', 'normalized', 'Position', [0.05 0.90 0.90 0.06], 'FontSize', 15, 'FontWeight', 'bold', ...
    'BackgroundColor', [1 1 1], 'String', sprintf('%s  |  HRTF %s  |  left to right', subjectID, hrtfID));
status = uicontrol(fig, 'Style', 'text', 'Units', 'normalized', 'Position', [0.05 0.84 0.90 0.05], 'FontSize', 20, ...
    'FontWeight', 'bold', 'BackgroundColor', [1 1 1], 'String', '');
ax = axes('Parent', fig, 'Units', 'normalized', 'Position', [0.10 0.20 0.80 0.62]);
hold(ax, 'on'); axis(ax, 'equal'); axis(ax, 'off'); xlim(ax, [-1.3 1.3]); ylim(ax, [-0.25 1.3]);
plot(ax, sind(-90:1:90), cosd(-90:1:90), '-', 'LineWidth', 5, 'Color', [0.1 0.1 0.1]);
plot(ax, 0, 0, 'o', 'MarkerSize', 14, 'MarkerFaceColor', [0.4 0.4 0.4], 'MarkerEdgeColor', 'none');
for a = -90:30:90
    plot(ax, [0.95 1.05] * sind(a), [0.95 1.05] * cosd(a), '-', 'Color', [0.5 0.5 0.5], 'LineWidth', 1.5);
end
text(ax, -1.18, 0, 'LEFT', 'HorizontalAlignment', 'center', 'FontSize', 14, 'FontWeight', 'bold');
text(ax,  1.18, 0, 'RIGHT', 'HorizontalAlignment', 'center', 'FontSize', 14, 'FontWeight', 'bold');
text(ax,  0, 1.18, 'FRONT', 'HorizontalAlignment', 'center', 'FontSize', 14, 'FontWeight', 'bold');
marker = plot(ax, NaN, NaN, 'o', 'MarkerSize', 20, 'MarkerFaceColor', [0.85 0.15 0.15], 'MarkerEdgeColor', 'k', 'LineWidth', 1.5);
lineH  = plot(ax, [NaN NaN], [NaN NaN], '-', 'Color', [0.85 0.15 0.15], 'LineWidth', 2);
uicontrol(fig, 'Style', 'pushbutton', 'Units', 'normalized', 'Position', [0.40 0.05 0.20 0.08], 'String', 'Stop / Close', ...
    'FontSize', 13, 'Callback', @(src, ev) local_close(fig));
drawnow;

%% Sweep
for a = angles
    if ~ishandle(fig) || getappdata(fig, 'stop'), break; end
    f = fullfile(wavDir, sprintf('az_%+04d_%s.wav', a, hrtfID));
    if exist(f, 'file') ~= 2, warning('missing %s', f); continue; end
    [y, fs] = audioread(f);
    set(marker, 'XData', sind(a), 'YData', cosd(a)); set(lineH, 'XData', [0 sind(a)], 'YData', [0 cosd(a)]);
    set(status, 'String', sprintf('%+d', a)); drawnow;
    player = audioplayer(y, fs); play(player);
    while ishandle(fig) && strcmp(player.Running, 'on')
        if getappdata(fig, 'stop'), try, stop(player); catch, end, break; end
        pause(0.01); drawnow;
    end
    pause(0.3);
end
if ishandle(fig), set(status, 'String', 'Done'); drawnow; end
end

function local_close(fig)
if ~ishandle(fig), return; end
setappdata(fig, 'stop', true);
delete(fig);
end
