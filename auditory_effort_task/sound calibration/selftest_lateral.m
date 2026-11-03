function res = selftest_lateral(root, varargin)
% SELFTEST_LATERAL  Can you tell 45 from 75 (and 60 from 90) with a given rendering?  Self-test.
%   Plays the existing task WAVs at +-30, +-45, +-60, +-75, +-90 in random order (5 repeats each,
%   50 sounds, about 6 minutes). A dot slides along a half-circle with your mouse; click to report.
%   Feedback after every click. At the end: mean report per angle and d' for the pairs that matter.
%
%   res = selftest_lateral(root)                                        % current rendering, P0001
%   res = selftest_lateral(root, 'condition', 'boost', 'boostDb', 12)   % level cue enlarged at the sides
%   res = selftest_lateral(root, 'profile', 'P0005')                    % another profile
%   res = selftest_lateral(root, 'preview', false)                      % skip the sweep demo
%   root = the 'HRTF files' folder (root/PXXXX/pulses_5x50ms/*.wav). Any other WAV bank with the same
%   layout (e.g. a dry render) can be passed as root.
%
%   Conditions
%     'current' : the WAV as it is
%     'boost'   : far-ear channel attenuated above 'shelfHz' (timing cue untouched), by
%                 boostShape 'sides' (default): 0 up to boostFrom (45), rising linearly to boostDb at 90
%                 boostShape 'sin'            : boostDb * |sin(angle)| (already 0.7 x boostDb at 45)
%   Preview: before the test, the sounds sweep left to right and back in 15-deg steps, rendered in the
%   same condition, with a green dot showing where each one is.
%   Scoring: left-side trials are mirrored. d'(a,b) = |mean b - mean a| / pooled SD, per-15-deg in [].
%   Results saved to <root>/selftest_<name>_<condition>_<profile>_<timestamp>.csv.

opt.profile    = 'P0001';
opt.stimulus   = 'pulses_5x50ms';
opt.condition  = 'current';     % 'current' | 'boost'
opt.boostDb    = 12;            % far-ear attenuation at 90 deg (dB), 'boost' only
opt.boostShape = 'sides';       % 'sides' | 'sin'
opt.boostFrom  = 45;            % 'sides': no boost below this angle
opt.shelfHz    = 2000;          % boost applies above this frequency
opt.angles     = [30 45 60 75 90];
opt.reps       = 5;             % per angle and side
opt.feedback   = true;
opt.preview    = true;
opt.name       = 'me';
opt.wavPattern = '';
opt.level      = 1.0;
for k = 1:2:numel(varargin), opt.(varargin{k}) = varargin{k+1}; end
root = char(root);

%% WAV bank
folder = fullfile(root, opt.profile, opt.stimulus);
if ~isfolder(folder), folder = fullfile(root, opt.profile); end
L = dir(fullfile(folder, '**', '*.wav'));
assert(~isempty(L), 'No WAV files under %s', folder);
raw = nan(numel(L), 1);
for i = 1:numel(L), raw(i) = local_parse_angle(L(i).name, opt.wavPattern); end
[bankAng, conv] = local_to_calibration_convention(raw);
fprintf('%d WAVs in %s (%s)\n', numel(L), folder, conv);
getSound = @(ang) local_load(L, bankAng, ang, opt);

%% trial list
trials = [];
for a = opt.angles
    for s = [-1 1], trials = [trials; repmat(s * a, opt.reps, 1)]; end %#ok<AGROW>
end
trials = trials(randperm(numel(trials)));
nT = numel(trials);

%% figure: half circle, front (180) at the top
fig = figure('Color', 'w', 'Name', sprintf('selftest %s %s', opt.condition, opt.profile), 'MenuBar', 'none', 'NumberTitle', 'off');
set(fig, 'Position', [200 150 820 540]);
ax = axes('Parent', fig); hold(ax, 'on'); axis(ax, 'equal'); axis(ax, [-1.25 1.25 -0.25 1.25]); axis(ax, 'off');
th = linspace(-pi/2, pi/2, 200);
plot(ax, sin(th), cos(th), 'k-', 'LineWidth', 2);
for a = -90:30:90
    plot(ax, [0.97 1.03] * sind(a), [0.97 1.03] * cosd(a), 'k-');
    text(ax, 1.12 * sind(a), 1.12 * cosd(a), sprintf('%d', 180 + a), 'HorizontalAlignment', 'center', 'FontSize', 9, 'Color', [0.5 0.5 0.5]);
end
plot(ax, 0, 0, 'k^', 'MarkerFaceColor', 'k', 'MarkerSize', 10);
msg  = title(ax, '', 'FontSize', 13);
dot  = plot(ax, 0, 1, 'o', 'Color', [0.1 0.3 0.8], 'MarkerFaceColor', [0.1 0.3 0.8], 'MarkerSize', 11, 'Visible', 'off');
fb   = plot(ax, 0, 1, 'o', 'Color', [0.1 0.6 0.2], 'MarkerFaceColor', [0.1 0.6 0.2], 'MarkerSize', 13, 'Visible', 'off');
setappdata(fig, 'angle', 0);
set(fig, 'WindowButtonMotionFcn', @(s, e) local_follow(fig, ax, dot));
set(fig, 'WindowButtonDownFcn', @(s, e) uiresume(fig));
set(fig, 'Pointer', 'custom', 'PointerShapeCData', nan(16, 16));   % hide the arrow, the dot is the pointer

%% preview sweep
if opt.preview
    set(msg, 'String', sprintf('Preview (%s): sounds sweep left to right and back. Press any key.', opt.condition)); drawnow;
    figure(fig); waitforbuttonpress;
    sweep = [-90:15:90, 75:-15:-90];
    for a = sweep
        set(fb, 'XData', sind(a), 'YData', cosd(a), 'Visible', 'on'); drawnow;
        [x, fs] = getSound(a);
        p = audioplayer(x, fs); playblocking(p); pause(0.25);
    end
    set(fb, 'Visible', 'off');
end
set(msg, 'String', 'Test: move the dot to where the sound came from and click. Press any key to start.'); drawnow;
figure(fig); waitforbuttonpress;

%% run
report = nan(nT, 1); rt = nan(nT, 1);
for t = 1:nT
    ang = trials(t);
    [x, fs] = getSound(ang);
    set(msg, 'String', sprintf('Sound %d of %d', t, nT)); set(dot, 'Visible', 'off'); drawnow;
    pause(0.5);
    p = audioplayer(x, fs); playblocking(p);
    set(dot, 'Visible', 'on'); drawnow;
    tic; uiwait(fig);
    if ~ishandle(fig), warning('Window closed, stopping after %d sounds', t - 1); trials = trials(1:t-1); report = report(1:t-1); rt = rt(1:t-1); break; end
    rt(t) = toc;
    r = getappdata(fig, 'angle'); report(t) = r;
    if opt.feedback
        set(fb, 'XData', sind(ang), 'YData', cosd(ang), 'Visible', 'on');
        set(msg, 'String', sprintf('Sound %d of %d: you %+.0f, true %+d', t, nT, r, ang)); drawnow;
        pause(0.8); set(fb, 'Visible', 'off');
    end
end
if ishandle(fig), set(msg, 'String', 'Done'); set(fig, 'Pointer', 'arrow'); drawnow; end

%% score
absAng = abs(trials); absRep = report .* sign(trials);
res = struct('name', opt.name, 'condition', opt.condition, 'profile', opt.profile, 'opt', opt, 'trials', trials, 'report', report, 'rt', rt);
cond = opt.condition; if strcmpi(cond, 'boost'), cond = sprintf('boost %g dB (%s)', opt.boostDb, opt.boostShape); end
fprintf('\n%s, %s, %s: mean report per unsigned angle (n = %d each)\n', opt.name, cond, opt.profile, 2 * opt.reps);
for a = opt.angles
    m = absAng == a; if ~any(m), continue; end
    fprintf('  %2d -> %5.1f  (SD %4.1f)\n', a, mean(absRep(m)), std(absRep(m)));
end
pairs = [30 45; 45 60; 60 75; 75 90; 45 75; 60 90];
fprintf('  d'' per pair [per 15 deg]:');
for k = 1:size(pairs, 1)
    a = absRep(absAng == pairs(k, 1)); b = absRep(absAng == pairs(k, 2));
    if numel(a) < 2 || numel(b) < 2, continue; end
    d = abs(mean(b) - mean(a)) / sqrt((var(a) + var(b)) / 2);
    fprintf('  %d/%d: %.2f [%.2f]', pairs(k, 1), pairs(k, 2), d, d * 15 / diff(pairs(k, :)));
end
fprintf('\n');
Tt = table(trials, report, absAng, absRep, rt);
tagc = opt.condition; if strcmpi(tagc, 'boost'), tagc = sprintf('boost%g%s', opt.boostDb, opt.boostShape); end
out = fullfile(root, sprintf('selftest_%s_%s_%s_%s.csv', opt.name, tagc, opt.profile, datestr(now, 'yyyymmdd_HHMMSS')));
writetable(Tt, out); fprintf('Saved %s\n', out);
end

%% ----------------------------------------------------------------------
function [x, fs] = local_load(L, bankAng, ang, opt)
[~, j] = min(abs(bankAng - ang));
if abs(bankAng(j) - ang) > 1.5, warning('No WAV within 1.5 deg of %d (nearest %.0f)', ang, bankAng(j)); end
[x, fs] = audioread(fullfile(L(j).folder, L(j).name));
if size(x, 2) < 2, error('WAV %s is not stereo', L(j).name); end
if strcmpi(opt.condition, 'boost'), x = local_boost(x, fs, ang, opt); end
x = x * opt.level;
end

function x = local_boost(x, fs, ang, opt)
% attenuate the far ear above shelfHz; channel 1 = left; + angle = right
switch lower(opt.boostShape)
    case 'sin',   g = opt.boostDb * abs(sind(ang));
    otherwise,    g = opt.boostDb * max(0, (abs(ang) - opt.boostFrom) / (90 - opt.boostFrom));
end
if g <= 0 || ang == 0, return; end
far = 1 + (ang < 0);
[bl, al] = butter(4, opt.shelfHz / (fs / 2), 'low');
[bh, ah] = butter(4, opt.shelfHz / (fs / 2), 'high');
c = x(:, far);
x(:, far) = filtfilt(bl, al, c) + filtfilt(bh, ah, c) * 10^(-g / 20);
end

function local_follow(fig, ax, dot)
cp = get(ax, 'CurrentPoint'); r = atan2d(cp(1, 1), cp(1, 2)); r = max(-90, min(90, r));
set(dot, 'XData', sind(r), 'YData', cosd(r));
setappdata(fig, 'angle', r);
end

function [ang, conv] = local_to_calibration_convention(raw)
ang = raw; ok = ~isnan(raw); conv = 'unknown';
if ~any(ok), return; end
v = raw(ok);
if any(v < 0),                      conv = 'names in -90..90, + = right';
elseif all(v >= 90 & v <= 270),     ang(ok) = v - 180;                    conv = 'names in 90..270 (180 = front): value - 180';
elseif all(v <= 90 | v >= 270),     ang(ok) = -(mod(v + 180, 360) - 180); conv = 'names in SOFA azimuth (90 = left): -wrapped value';
else,                               conv = 'names in 0..360, unclear convention, kept';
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
    n = n(~cellfun(@(s) numel(s) >= 4 && isempty(regexp(s, '[-+.]', 'once')), n));
    if ~isempty(n), t.ang = n{end}; end
end
if ~isempty(t), a = str2double(t.ang); end
end
