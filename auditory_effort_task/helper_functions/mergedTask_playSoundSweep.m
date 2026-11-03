function mergedTask_playSoundSweep(window, devices, prefs, abortKey)
% mergedTask_playSoundSweep
% Plays a left-to-right sweep of calibrated HRTF sounds on the PTB screen.
% Sweeps 13 demo angles at 15-degree steps (90:15:270) across the front arc.
% The WAV bank is now 1-degree resolution (90:1:270), so every swept angle has
% an exact file and no nearest-angle fallback is triggered. Edit `angles` below
% for a finer sweep.
% Uses the pre-loaded sound bank (devices.soundBank); no new file reads.
%
% Called once before each session's main block:
%   Session 1 — after calibration + training, before CHANGEPOINT/ODDBALL banner.
%   Session 2 — at task start, before CHANGEPOINT/ODDBALL banner.
%
% Usage:
%   mergedTask_playSoundSweep(window, devices, prefs, abortKey)

if nargin < 4 || isempty(abortKey)
    abortKey = [];
end

% Bail out gracefully if audio is unavailable (e.g. simulated/test mode)
if ~isfield(devices, 'pah') || isempty(devices.pah) || ...
   ~isfield(devices, 'soundBank') || isempty(devices.soundBank)
    fprintf('[SoundSweep] Audio device or sound bank unavailable; skipping sweep.\n');
    return;
end

angles   = 90:15:270;   % 13 demo steps left -> front -> right (exact 1-deg WAVs exist for each)
pauseSec = 0.65;        % silence between sounds

% Match the localization/prediction (testing) arc geometry so the sound-
% calibration arc is the same size and placement as the task response arc.
layout = mergedTask_getArcLayout(window, prefs, 'LOCALIZE');
cx = layout.centerX;
cy = layout.centerY;
arcR = layout.radius;
dotR     = 13;

bgColor    = prefs.bgColor;
textColor  = prefs.txtColor;
arcColor   = [110 110 110];
dotColor   = window.white;
dimColor   = [130 130 130];

% Pre-compute arc background points (display: -90 left, 0 front, +90 right)
arcDispDeg = -90:1:90;
arcXp = cx + arcR * sind(arcDispDeg);
arcYp = cy - arcR * cosd(arcDispDeg);

%% Instruction screen
Screen('FillRect', window.onScreen, bgColor);
DrawFormattedText(window.onScreen, ...
    'Listen carefully.\nSounds will play from left to right.', ...
    'center', cy - arcR * 0.55, textColor);
Screen('Flip', window.onScreen);
WaitSecs(1.5);

%% Sweep
for ii = 1:numel(angles)
    a_int  = angles(ii);       % internal angle: 90 = left, 270 = right
    a_disp = a_int - 180;      % display angle:  -90 = left, +90 = right

    % Moving dot position on arc
    dotX = cx + arcR * sind(a_disp);
    dotY = cy - arcR * cosd(a_disp);

    %-- Draw frame --
    Screen('FillRect', window.onScreen, bgColor);

    % Arc background (connected line segments)
    for k = 1:numel(arcDispDeg)-1
        Screen('DrawLine', window.onScreen, arcColor, ...
            arcXp(k), arcYp(k), arcXp(k+1), arcYp(k+1), 3);
    end

    % End tick marks
    Screen('DrawLine', window.onScreen, arcColor, ...
        arcXp(1)-8,   arcYp(1),   arcXp(1)+8,   arcYp(1),   2);
    Screen('DrawLine', window.onScreen, arcColor, ...
        arcXp(end)-8, arcYp(end), arcXp(end)+8, arcYp(end), 2);

    % Labels: LEFT / FRONT / RIGHT
    DrawFormattedText(window.onScreen, 'LEFT',  arcXp(1)   - 80, arcYp(1)   - 8, dimColor);
    DrawFormattedText(window.onScreen, 'RIGHT', arcXp(end) + 12, arcYp(end) - 8, dimColor);
    DrawFormattedText(window.onScreen, 'FRONT', cx - 28,         cy - arcR - 32, dimColor);

    % Moving dot at current angle
    Screen('FillOval', window.onScreen, dotColor, ...
        [dotX-dotR, dotY-dotR, dotX+dotR, dotY+dotR]);

    % Current angle label (below arc)
    DrawFormattedText(window.onScreen, sprintf('%+d\xB0', a_disp), ...
        'center', cy + 44, textColor);

    % Footer
    DrawFormattedText(window.onScreen, ...
        'Listen to your sound calibration playback.', ...
        'center', cy + 88, dimColor);

    Screen('Flip', window.onScreen);

    % Play sound via pre-loaded bank (exact 1-deg WAV exists for each swept angle)
    try
        mergedTask_playAngleSound(devices, prefs, a_int);
    catch ME
        warning('[SoundSweep] Could not play angle %d deg: %s', a_int, ME.message);
        WaitSecs(0.8);  % brief pause so the dot is still visible
        continue;
    end

    % Wait for playback to finish, polling abort key
    try
        st = PsychPortAudio('GetStatus', devices.pah);
        while st.Active
            WaitSecs(0.01);
            if ~isempty(abortKey)
                [~, ~, kc] = KbCheck;
                if kc(abortKey)
                    try; PsychPortAudio('Stop', devices.pah, 0, 0); catch; end %#ok<CTCH>
                    error('User:Abort', 'Abort key pressed during sound sweep.');
                end
            end
            st = PsychPortAudio('GetStatus', devices.pah);
        end
    catch ME
        if strcmp(ME.identifier, 'User:Abort')
            rethrow(ME);
        end
        % Ignore status errors in simulated / no-hardware mode
    end

    WaitSecs(pauseSec);
end

%% Clear screen after sweep
Screen('FillRect', window.onScreen, bgColor);
Screen('Flip', window.onScreen);
WaitSecs(0.5);
end
