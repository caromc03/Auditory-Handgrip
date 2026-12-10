function info = sim_playMelody(window, devices, prefs, layout, m, abortKey, opts)
% sim_playMelody  Play a fixed demonstration melody (from sim_melody) on the task's keyboard: every key
% lights up while its note sounds.
%
% The whole melody is rendered into ONE sound buffer and started once, so its rhythm is exact; the lit
% keys are then flipped at the times the notes fall inside that buffer. Nothing is taken from the
% task's tone bank: the notes here can have any length, and the device is free again when this returns.
%
%   info = sim_playMelody(window, devices, prefs, layout, m, abortKey)
%   info = sim_playMelody(..., opts)      opts: struct with any of the fields below
%
%   beatSec      length of one beat in s (default 0.30: a note of 1 beat lasts 0.30 s, the held notes 0.60 s)
%   sustainFrac  share of its slot a note sounds for, the rest is silence before the next (default 0.92)
%   envelope     'pluck' (default): the note starts at full level and dies away, like a struck piano string
%                'flat': the task's own tone, steady from start to end (prefs.pitch.rampMs ramps)
%   decaySec     'pluck' only: time for the level to fall to about a third (default 0.35)
%   showLabels   true (default): name each event as it happens (m.eventLabel) for labelHoldSec
%   showCenter   false (default) | true: pointer above the keys at the hidden center
%   labelHoldSec how long an event label stays (default 1.2)
%   leadInSec    silence at the start of the buffer (default 0.30)
%   preSec       silent keyboard with the title before the melody (default 1.0); postSec after it (default 0.8)
%   headline     the line shown at the top instead of the melody's title (default '': the title)
%   narrSize     0 (default): the line is drawn like the response screens' instruction. > 0: it is drawn
%                like the narration of the explainer animations (this text size for a 1920 x 1080 screen,
%                scaled like the keyboard, wrapped at wrapChars), with the event label under it, so the
%                melody follows an animation without a change of look (see sim_soundsLike)
%   wrapChars    line length for narrSize > 0 (default 60)
%   eventColor   [] (default): event notes light up like every other key. [R G B]: the key of an event note
%                (m.isEvent, e.g. a stray) lights up in this colour, and so does its label
%
% Timbre: the same harmonics, level and volume scale as the task's notes (prefs.pitch, prefs.audio).
% TAB aborts (error 'User:Abort', as everywhere in the task).
% info: tStart (GetSecs of the buffer start), onsetSec and durSec of every note, the options used.

if nargin < 7 || isempty(opts)
    opts = struct();
end
o = struct('beatSec', 0.30, 'sustainFrac', 0.92, 'envelope', 'pluck', 'decaySec', 0.35, 'showLabels', true, ...
    'showCenter', false, 'labelHoldSec', 1.2, 'leadInSec', 0.30, 'preSec', 1.0, 'postSec', 0.8, ...
    'headline', '', 'narrSize', 0, 'wrapChars', 60, 'eventColor', []);
fn = fieldnames(opts);
for i = 1:numel(fn)
    if isfield(o, fn{i}) && ~isempty(opts.(fn{i}))
        o.(fn{i}) = opts.(fn{i});
    end
end
if isempty(o.headline)
    o.headline = m.title;
end
o.headline = char(o.headline);

win = window.onScreen;
ifi = Screen('GetFlipInterval', win);
n = numel(m.semi);
onsetSec = o.leadInSec + [0, cumsum(m.beats(1:end - 1))] * o.beatSec;
durSec = m.beats * o.beatSec * o.sustainFrac;
endSec = onsetSec(end) + m.beats(end) * o.beatSec;

info = struct('tStart', NaN, 'onsetSec', onsetSec, 'durSec', durSec, 'opts', o, 'played', false);

%% ---- the sound: one buffer for the whole melody ----
hasAudio = isstruct(devices) && isfield(devices, 'pah') && ~isempty(devices.pah);
if hasAudio
    fs = 44100;
    if isfield(prefs, 'audio') && isfield(prefs.audio, 'sampleRate') && ~isempty(prefs.audio.sampleRate)
        fs = double(prefs.audio.sampleRate);
    end
    try                                                          % the rate the device really runs at decides the pitch
        stDev = PsychPortAudio('GetStatus', devices.pah);
        if isfield(stDev, 'SampleRate') && ~isempty(stDev.SampleRate) && stDev.SampleRate > 0
            fs = double(stDev.SampleRate);
        end
    catch
    end
    nCh = 2;
    if isfield(prefs, 'audio') && isfield(prefs.audio, 'channels') && ~isempty(prefs.audio.channels)
        nCh = max(1, round(double(prefs.audio.channels)));
    end
    if isfield(devices, 'toneBank') && isstruct(devices.toneBank) && isfield(devices.toneBank, 'channels') && ~isempty(devices.toneBank.channels)
        nCh = max(1, round(double(devices.toneBank.channels)));  % the channel count the task's own notes were built with
    end
    vol = 1;
    if isfield(prefs, 'audio') && isfield(prefs.audio, 'volumeScale') && ~isempty(prefs.audio.volumeScale)
        vol = double(prefs.audio.volumeScale);
    end
    y = zeros(1, ceil(endSec * fs) + round(0.05 * fs));
    for i = 1:n
        tone = local_tone(m.hz(i), durSec(i), prefs.pitch, fs, o);
        i0 = round(onsetSec(i) * fs) + 1;
        i1 = min(numel(y), i0 + numel(tone) - 1);
        y(i0:i1) = y(i0:i1) + tone(1:(i1 - i0 + 1));
    end
    y = max(min(y * vol, 1), -1);
    wave = repmat(y, nCh, 1);
end

%% ---- silent keyboard with the title ----
local_frame(window, prefs, layout, m, 1, false, o, false);
Screen('Flip', win);
mergedTask_waitOrAbort(o.preSec, abortKey);

%% ---- start the buffer, then light the keys in time with it ----
if hasAudio
    try
        st = PsychPortAudio('GetStatus', devices.pah);
        if st.Active
            PsychPortAudio('Stop', devices.pah, 0, 1);
        end
    catch
    end
    PsychPortAudio('FillBuffer', devices.pah, wave);
    tStart = PsychPortAudio('Start', devices.pah, 1, 0, 1);      % start now, return the true start time
    if isempty(tStart) || ~isfinite(tStart) || tStart <= 0
        tStart = GetSecs();
    end
else
    tStart = GetSecs();
end
info.tStart = tStart;

labelUntil = -inf;
for i = 1:n
    tOn = tStart + onsetSec(i);
    if o.showLabels && m.isEvent(i)
        labelUntil = tOn + o.labelHoldSec;
    end
    local_frame(window, prefs, layout, m, i, true, o, tOn < labelUntil);
    local_wait_until(tOn - ifi, abortKey, devices, hasAudio);
    Screen('Flip', win, tOn - 0.5 * ifi);                        % key lit as the note starts

    tOff = tOn + durSec(i);
    if i < n
        tNext = tStart + onsetSec(i + 1);
    else
        tNext = inf;
    end
    if tNext - tOff > 1.5 * ifi                                  % room for an unlit frame before the next note
        local_frame(window, prefs, layout, m, i, false, o, tOff < labelUntil);
        local_wait_until(tOff - ifi, abortKey, devices, hasAudio);
        Screen('Flip', win, tOff - 0.5 * ifi);
    end
end
local_wait_until(tStart + endSec, abortKey, devices, hasAudio);

if hasAudio
    try
        PsychPortAudio('Stop', devices.pah, 1, 1);               % wait for the buffer to finish: device idle again
    catch
    end
end
local_frame(window, prefs, layout, m, n, false, o, false);
Screen('Flip', win);
mergedTask_waitOrAbort(o.postSec, abortKey);
info.played = true;
end


%% ======================================================================
function local_frame(window, prefs, layout, m, i, noteOn, o, showLabel)
% One frame into the back buffer (no flip): keyboard with the line at the top, the sounding key lit,
% and, when asked, the event label and the pointer at the hidden center.
win = window.onScreen;
state = struct('labels', true);
if o.narrSize <= 0
    state.instruction = o.headline;                              % the look of the response screens
end
if noteOn
    state.fillIdx = m.keyIdx(i);
end
prefsK = prefs;
labelColor = prefs.txtColor;
if numel(o.eventColor) == 3
    labelColor = o.eventColor(:)';                               % the event's words in the event colour
    if noteOn && m.isEvent(i)
        prefsK.keyboard.fillColor = o.eventColor(:)';            % this key lights up in the event colour
    end
end
mergedTask_drawKeyboard(window, prefsK, layout, state);
Screen('TextStyle', win, 0);
Screen('TextFont', win, layout.textFont);
if o.narrSize > 0                                                % the look of the explainer's narration
    sz = max(12, round(o.narrSize * layout.scale));
    yTop = round(window.screenY * 0.055);
    oldSz = Screen('TextSize', win, sz);
    DrawFormattedText(win, o.headline, 'center', yTop, prefs.txtColor, o.wrapChars, [], [], 1.3);
    if showLabel
        nLines = 1 + sum(WrapString(o.headline, o.wrapChars) == sprintf('\n'));
        DrawFormattedText(win, m.eventLabel, 'center', yTop + round((nLines * 1.3 + 0.6) * sz), labelColor);
    end
    Screen('TextSize', win, oldSz);
elseif showLabel
    Screen('TextSize', win, layout.textSize);
    DrawFormattedText(win, m.eventLabel, 'center', layout.instructionY + round(1.7 * layout.textSize), labelColor);
end
if o.showCenter && isfinite(m.centerSemi(i))
    x = interp1(prefs.pitch.keysSemi(:), layout.keyCenterX(:), m.centerSemi(i), 'linear', 'extrap');
    w = max(10, round(34 * layout.scale));
    h = max(8, round(20 * layout.scale));
    tipY = layout.pointerY;
    Screen('FillPoly', win, prefs.responseMarkerColor, [x, tipY; x - w / 2, tipY - h; x + w / 2, tipY - h]);
end
end

function y = local_tone(fHz, durSec, p, fs, o)
% One note, 1 x samples. Same harmonic complex and peak level as mergedTask_buildToneBank.
%   'flat'   raised-cosine on / off ramps of p.rampMs (the task's tone)
%   'pluck'  8 ms attack, then the level falls as exp(-t / decaySec), 25 ms release at the end
n = max(2, round(durSec * fs));
t = (0:n - 1) / fs;
y = zeros(1, n);
for h = 1:numel(p.harmonics)
    if h * fHz < fs / 2
        y = y + p.harmonics(h) * sin(2 * pi * h * fHz * t);
    end
end
if strcmpi(o.envelope, 'flat')
    nOn = round(p.rampMs / 1000 * fs);
    nOff = nOn;
    env = ones(1, n);
else
    nOn = round(0.008 * fs);
    nOff = round(0.025 * fs);
    env = exp(-t / max(o.decaySec, 0.01));
end
nOn = max(1, min(nOn, floor(n / 2)));
nOff = max(1, min(nOff, floor(n / 2)));
env(1:nOn) = env(1:nOn) .* (1 - cos(pi * (0:nOn - 1) / nOn)) / 2;
env(end - nOff + 1:end) = env(end - nOff + 1:end) .* fliplr((1 - cos(pi * (0:nOff - 1) / nOff)) / 2);
y = y .* env;
y = p.level * y / max(abs(y));
end

function local_wait_until(tTarget, abortKey, devices, hasAudio)
% Wait, polling the abort key.
while GetSecs() < tTarget
    [kd, ~, kc] = KbCheck(-1);
    if kd && kc(abortKey)
        if hasAudio
            try, PsychPortAudio('Stop', devices.pah, 0, 1); catch, end %#ok<CTCH>
        end
        error('User:Abort', 'Aborted by user.');
    end
    WaitSecs(0.003);
end
end
