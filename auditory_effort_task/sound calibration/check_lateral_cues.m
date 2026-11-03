function out = check_lateral_cues(root, varargin)
% CHECK_LATERAL_CUES  Are the two left-right cues (ITD, ILD) actually in the sounds, and do they keep
% growing between 45 and 75 degrees?  Reads every SOFA file and every rendered WAV under one root
% folder, groups them by HRTF subject (the PXXXX folder), and plots both cues against angle.
%
%   check_lateral_cues('/path/to/sound calibration/HRTF files')
%   check_lateral_cues(root, 'stimulus', 'pulses_5x50ms')          % only this WAV subfolder (default)
%   check_lateral_cues(root, 'sofaDir', '/other/folder/with/sofa')  % SOFA files kept elsewhere
%   check_lateral_cues(root, 'wavPattern', 'az(?<ang>[-+]?\d+)')    % if the angle is not parsed right
%   check_lateral_cues(root, 'outDir', paths.results.behavior)      % where to save the figure
%
% Expected folder layout (anything deeper is fine, the search is recursive):
%   HRTF files/P0001/pulses_5x50ms/*.wav     HRTF files/P0005/pulses_5x50ms/*.wav   ...
%   HRTF files/P0001/*.sofa  (or the SOFA files anywhere under root or under 'sofaDir')
%
% What to expect for an adult head (sphere, radius 8.75 cm): ITD ~130 us at 15, 380 at 45,
% 580 at 75, 650 at 90; ITD(75)/ITD(45) ~ 1.5.  ILD (2-8 kHz) grows to 10-20 dB at the side.
% If the ITD of the rendered sound is near zero at every angle, the time delay is missing: that
% happens when a minimum-phase SOFA file (FreeFieldCompMinPhase) is convolved without re-applying
% Obj.Data.Delay.  If the SOFA ITD is fine but the WAV ITD is flat or smaller, the rendering
% (normalization, room simulation, interpolation) is removing it.
%
% Angle convention of the output: -90..90, 0 = front, +90 = right (calibration convention).
% SOFA azimuth is counter-clockwise (90 = left), so angle = -sofaAz wrapped to -180..180.
% ITD > 0 means the right ear leads (source on the right).

%% options
opt.sofaDir    = '';
opt.stimulus   = 'pulses_5x50ms';   % WAV subfolder to use; '' = every WAV under root
opt.wavPattern = '';                % regex with a named token 'ang'; '' = auto (prints what it parsed)
opt.outDir     = '';
opt.lowpassHz  = 1500;              % the ITD is read from the low frequencies
opt.ildBand    = [2000 8000];
opt.maxItdMs   = 1.5;
for k = 1:2:numel(varargin), opt.(varargin{k}) = varargin{k+1}; end
root = char(root);
assert(isfolder(root), 'Root folder not found: %s', root);
if isempty(opt.sofaDir), opt.sofaDir = root; end
if isempty(opt.outDir), opt.outDir = root; end

%% 1. SOFA files, horizontal plane
LS = dir(fullfile(opt.sofaDir, '**', '*.sofa'));
fprintf('SOFA files under %s: %d\n', opt.sofaDir, numel(LS));
S = struct('id', {}, 'name', {}, 'ang', {}, 'itd', {}, 'itdOnset', {}, 'ildBB', {}, 'ildHF', {}, 'delayNonZero', {});
for i = 1:numel(LS)
    f = fullfile(LS(i).folder, LS(i).name);
    Obj = SOFAload(f);
    fs  = Obj.Data.SamplingRate;
    pos = Obj.SourcePosition;                       % [M 3] azimuth, elevation, distance
    m   = find(abs(pos(:, 2)) < 1.5);               % horizontal plane
    ang = -local_wrap180(pos(m, 1));                % + = right
    dly = zeros(numel(m), 2);
    if isfield(Obj.Data, 'Delay') && ~isempty(Obj.Data.Delay)
        D = Obj.Data.Delay;
        if size(D, 1) == 1, dly = repmat(D(1, 1:2), numel(m), 1); else, dly = D(m, 1:2); end
    end
    [itd, itdOn, ildBB, ildHF] = deal(nan(numel(m), 1));
    for j = 1:numel(m)
        l = squeeze(Obj.Data.IR(m(j), 1, :)); r = squeeze(Obj.Data.IR(m(j), 2, :));
        [itd(j), itdOn(j), ildBB(j), ildHF(j)] = local_cues(l, r, fs, opt);
        itd(j)   = itd(j)   + (dly(j, 1) - dly(j, 2)) / fs * 1e6;
        itdOn(j) = itdOn(j) + (dly(j, 1) - dly(j, 2)) / fs * 1e6;
    end
    [ang, o] = sort(ang);
    S(end+1) = struct('id', local_hrtf_id(f), 'name', LS(i).name, 'ang', ang, 'itd', itd(o), 'itdOnset', itdOn(o), ...
        'ildBB', ildBB(o), 'ildHF', ildHF(o), 'delayNonZero', any(dly(:) ~= 0)); %#ok<AGROW>
    fprintf('\n[%s] %s  (fs %d, %d horizontal directions, Data.Delay %s)\n', S(end).id, f, fs, numel(m), ...
        local_tf(S(end).delayNonZero, 'non-zero and added here', 'absent or zero'));
    if contains(lower(LS(i).name), 'minphase') && ~S(end).delayNonZero
        fprintf('  WARNING: a minimum-phase file with no delay: if the task convolves with its IRs, the sounds have no ITD\n');
    end
    local_report(S(end));
end

%% 2. rendered WAVs, grouped by HRTF subject
LW = dir(fullfile(root, '**', '*.wav'));
if ~isempty(opt.stimulus)
    keep = arrayfun(@(d) strcmpi(local_lastfolder(d.folder), opt.stimulus), LW);
    if any(keep), LW = LW(keep); else, fprintf('\nNo folder named %s: using every WAV under root\n', opt.stimulus); end
end
fprintf('\nRendered WAVs: %d files\n', numel(LW));
ids = unique(arrayfun(@(d) string(local_hrtf_id(fullfile(d.folder, d.name))), LW));
W = struct('id', {}, 'ang', {}, 'itdFirst', {}, 'itdAll', {}, 'ildBB', {}, 'ildHF', {}, 'name', {});
for g = 1:numel(ids)
    Lg = LW(arrayfun(@(d) strcmp(local_hrtf_id(fullfile(d.folder, d.name)), ids(g)), LW));
    n = numel(Lg);
    w = struct('id', char(ids(g)), 'ang', nan(n, 1), 'itdFirst', nan(n, 1), 'itdAll', nan(n, 1), ...
        'ildBB', nan(n, 1), 'ildHF', nan(n, 1), 'name', {cell(n, 1)});
    raw = nan(n, 1);
    for i = 1:n
        w.name{i} = Lg(i).name;
        raw(i) = local_parse_angle(Lg(i).name, opt.wavPattern);
        if isnan(raw(i)), continue; end
        [x, fs] = audioread(fullfile(Lg(i).folder, Lg(i).name));
        if size(x, 2) < 2, raw(i) = NaN; continue; end
        env = abs(x(:, 1)) + abs(x(:, 2)); on = find(env > 0.1 * max(env), 1);
        seg = on:min(size(x, 1), on + round(0.06 * fs));          % first burst: direct sound dominates
        w.itdFirst(i) = local_cues(x(seg, 1), x(seg, 2), fs, opt);
        [w.itdAll(i), ~, w.ildBB(i), w.ildHF(i)] = local_cues(x(:, 1), x(:, 2), fs, opt);
    end
    [w.ang, conv] = local_to_calibration_convention(raw);
    ok = ~isnan(w.ang);
    fprintf('\n[%s] %d WAVs, %d with a parsed angle (%s)\n', w.id, n, sum(ok), conv);
    if ~any(ok)
        fprintf('  could not read an angle from names like "%s": pass ''wavPattern'' with a named token (?<ang>...)\n', w.name{1});
        continue;
    end
    [~, o] = sort(w.ang); fn = fieldnames(w);
    for k = 2:numel(fn), w.(fn{k}) = w.(fn{k})(o); end
    ok = ~isnan(w.ang);
    fprintf('  %-45s %6s %10s %10s %8s %8s\n', 'file', 'angle', 'ITD 1st', 'ITD all', 'ILD bb', 'ILD hf');
    for i = find(ok)'
        fprintf('  %-45s %6.0f %10.0f %10.0f %8.1f %8.1f\n', w.name{i}, w.ang(i), w.itdFirst(i), w.itdAll(i), w.ildBB(i), w.ildHF(i));
    end
    local_ratio(sprintf('%s rendered WAV (first burst)', w.id), w.ang(ok), w.itdFirst(ok));
    W(end+1) = w; %#ok<AGROW>
end

%% figure: one colour per HRTF subject; line = SOFA, filled square = WAV first burst, hollow = WAV whole file
allIds = unique([string({S.id}), string({W.id})]);
cols = lines(max(numel(allIds), 1));
figure('Position', [80 80 1350 520], 'Color', 'w');
subplot(1, 2, 1); hold on;
a = -90:90; ref = 255 * (deg2rad(abs(a)) + sin(deg2rad(abs(a)))) .* sign(a);   % sphere 8.75 cm, us
plot(a, ref, 'k--', 'LineWidth', 1.2, 'DisplayName', 'sphere, 8.75 cm');
for i = 1:numel(S)
    c = cols(allIds == string(S(i).id), :);
    plot(S(i).ang, S(i).itd, '-', 'Color', c, 'LineWidth', 1.8, 'DisplayName', [S(i).id ' SOFA: ' S(i).name]);
end
for i = 1:numel(W)
    c = cols(allIds == string(W(i).id), :);
    plot(W(i).ang, W(i).itdFirst, 's', 'Color', c, 'MarkerFaceColor', c, 'MarkerSize', 8, 'DisplayName', [W(i).id ' WAV, first burst']);
    plot(W(i).ang, W(i).itdAll, 's', 'Color', c, 'MarkerSize', 8, 'LineWidth', 1.2, 'DisplayName', [W(i).id ' WAV, whole file']);
end
xlim([-90 90]); xticks(-90:30:90); grid on; box on;
xlabel('angle (deg; + = right)'); ylabel('ITD (us; + = right ear leads)'); title('Interaural time difference');
legend('Location', 'northwest', 'Interpreter', 'none', 'FontSize', 7);
subplot(1, 2, 2); hold on;
for i = 1:numel(S)
    c = cols(allIds == string(S(i).id), :);
    plot(S(i).ang, S(i).ildHF, '-', 'Color', c, 'LineWidth', 1.8, 'DisplayName', [S(i).id ' SOFA']);
end
for i = 1:numel(W)
    c = cols(allIds == string(W(i).id), :);
    plot(W(i).ang, W(i).ildHF, 's', 'Color', c, 'MarkerFaceColor', c, 'MarkerSize', 8, 'DisplayName', [W(i).id ' WAV']);
end
xlim([-90 90]); xticks(-90:30:90); grid on; box on;
xlabel('angle (deg; + = right)'); ylabel(sprintf('ILD %d-%d Hz (dB; + = right louder)', opt.ildBand)); title('Interaural level difference');
legend('Location', 'northwest', 'Interpreter', 'none', 'FontSize', 7);
sgtitle('Left-right cues against angle: do they keep growing past 45?');
saveas(gcf, fullfile(opt.outDir, 'lateral_cues_check.png'));
fprintf('\nFigure saved: %s\n', fullfile(opt.outDir, 'lateral_cues_check.png'));
out.sofa = S; out.wav = W;
end

%% ----------------------------------------------------------------------
function [itd, itdOnset, ildBB, ildHF] = local_cues(l, r, fs, opt)
l = double(l(:)); r = double(r(:));
[b, a] = butter(4, opt.lowpassHz / (fs / 2));
lf = filtfilt(b, a, l); rf = filtfilt(b, a, r);
maxlag = round(opt.maxItdMs / 1000 * fs);
[c, lags] = xcorr(lf, rf, maxlag);
[~, k] = max(c); itd = lags(k) / fs * 1e6;            % L lags R by itd -> source on the right
thr = 0.1;
onL = find(abs(l) > thr * max(abs(l)), 1); onR = find(abs(r) > thr * max(abs(r)), 1);
itdOnset = (onL - onR) / fs * 1e6;
ildBB = 20 * log10(rms(r) / rms(l));
[b2, a2] = butter(4, opt.ildBand / (fs / 2), 'bandpass');
ildHF = 20 * log10(rms(filtfilt(b2, a2, r)) / rms(filtfilt(b2, a2, l)));
end

function local_report(s)
fprintf('  %6s %10s %10s %8s %8s\n', 'angle', 'ITD xcorr', 'ITD onset', 'ILD bb', 'ILD hf');
for t = [15 45 75 90]
    for sgn = [-1 1]
        [~, j] = min(abs(s.ang - sgn * t));
        if abs(s.ang(j) - sgn * t) > 3, continue; end
        fprintf('  %6.0f %10.0f %10.0f %8.1f %8.1f\n', s.ang(j), s.itd(j), s.itdOnset(j), s.ildBB(j), s.ildHF(j));
    end
end
local_ratio(sprintf('%s SOFA', s.id), s.ang, s.itd);
end

function local_ratio(label, ang, itd)
v45 = mean(abs(itd(abs(abs(ang) - 45) <= 5))); v75 = mean(abs(itd(abs(abs(ang) - 75) <= 5)));
if isnan(v45) || isnan(v75)
    fprintf('  -> %s: no angle near 45 or 75 to compare\n', label); return;
end
if v75 < 100,                       verdict = 'ITD essentially missing at the side';
elseif v75 / max(v45, 1) < 1.15,    verdict = 'ITD flat between 45 and 75';
else,                               verdict = 'ITD grows between 45 and 75 as it should';
end
fprintf('  -> %s: |ITD| 45 = %.0f us, 75 = %.0f us, ratio %.2f (sphere ~1.5): %s\n', label, v45, v75, v75 / max(v45, 1), verdict);
end

function [ang, conv] = local_to_calibration_convention(raw)
% raw numbers from the file names -> -90..90 with + = right
ang = raw; ok = ~isnan(raw); conv = 'unknown';
if ~any(ok), return; end
v = raw(ok);
if any(v < 0)
    conv = 'names in -90..90, + = right (kept)';
elseif all(v >= 90 & v <= 270)
    ang(ok) = v - 180;                      conv = 'names in task-internal 90..270 (180 = front): angle = value - 180';
elseif all(v <= 90 | v >= 270)
    ang(ok) = -local_wrap180(v);            conv = 'names in SOFA azimuth 0..360 (90 = left): angle = -wrapped value';
else
    conv = 'names in 0..360 of unclear convention: kept as is, check the sign';
end
end

function a = local_parse_angle(name, pattern)
a = NaN; [~, name] = fileparts(name);
if ~isempty(pattern)
    t = regexp(name, pattern, 'names', 'once');
    if ~isempty(t) && isfield(t, 'ang'), a = str2double(t.ang); end
    return;
end
t = regexp(name, '(?:az|azimuth|ang|angle|deg)[_\-]?(?<ang>[-+]?\d+(\.\d+)?)', 'names', 'once', 'ignorecase');
if isempty(t), t = regexp(name, '(?<ang>[-+]?\d+(\.\d+)?)[_\-]?(?:deg|az)', 'names', 'once', 'ignorecase'); end
if isempty(t)
    n = regexp(name, '[-+]?\d+(\.\d+)?', 'match');
    n = n(~cellfun(@(s) numel(s) >= 4 && isempty(regexp(s, '[-+.]', 'once')), n));   % drop P0001-like numbers
    if ~isempty(n), t.ang = n{end}; end
end
if ~isempty(t), a = str2double(t.ang); end
end

function id = local_hrtf_id(p)
t = regexp(p, 'P\d{4}', 'match');
if isempty(t), id = 'unknown'; else, id = t{end}; end
end

function s = local_lastfolder(p)
[~, s] = fileparts(p);
end

function x = local_wrap180(x)
x = mod(x + 180, 360) - 180;
end

function s = local_tf(c, a, b)
if c, s = a; else, s = b; end
end
