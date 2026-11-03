function colorLumCheck()
% COLORLUMCHECK  Are my task colors isoluminant? If not, which RGB values would be?
%
% One file, two modes (S.mode below):
%   'ramps'  : characterize the monitor. Replaces the Excel sheet (black, R/G/B ramps, white).
%              Once per monitor, and again if monitor settings or room lighting change.
%   'colors' : shows each task color, you type the reading, you get a luminance plot,
%              the a*b* circle plot, and corrected RGB values that hit the target luminance.
%
% Workflow:  ramps (once)  ->  colors  ->  paste the printed S.colors table back in  ->  colors again
%            Usually 1-2 rounds until every color is within tolerance.
%
% Typing a reading:   Lv x y  + Enter    e.g.   28.4 .312 .335
%                     just Lv is fine when the meter shows no x,y (dark patches)
%                     b = redo previous patch      q or Esc = stop and keep what you have
%
% About "white" and the background:
%   * Isoluminant = same Lv (cd/m2) on the meter. The white point plays no role in that.
%   * The white point only sets the CENTER of the a*b* plot, i.e. which chromaticity counts as
%     neutral. Default = your measured task background, because that is what the eye adapts to.
%   * "How much of each gun makes white" is what the ramps measure: how much light each gun
%     gives at each RGB level. With that the script can add or remove light without changing hue.
%
% Before measuring: monitor on >= 30 min, room lights as in the experiment, same monitor
% settings as the task, meter perpendicular to the screen and aimed at the middle of the square.

%% =========================== USER SETTINGS ===========================
S.mode  = 'colors';          % 'ramps' or 'colors'
S.label = '426C';            % room / monitor label, used in file names
S.demo  = false;             % true = simulated monitor, no Psychtoolbox, no meter (to try the workflow)

% One row per task item:   name, [R G B], equalize
%   equalize = 1 : must sit at the target luminance -> gets a corrected RGB
%   equalize = 0 : measure and report only (backgrounds, text, colors that live inside a PNG)
% Rows with the same RGB are measured once.
S.colors = {
    'bgColor',                              [  0   0   0], 0
    'txtColor',                             [210 210 210], 0
    'task.baselineBgColor',                 [ 10  10  10], 0
    'task.preCueBaselineBgColor',           [ 15  15  15], 0
    'instructions.subtleStatusColor',       [130 130 130], 0
    'effortCue.statusColor',                [150 150 150], 0
    'effortCue.lowBgColor',                 [ 12  12  12], 0
    'effortCue.lowLabelColor',              [ 82  99 118], 1
    'effortCue.highBgColor',                [ 12  12  12], 0
    'effortCue.highLabelColor',             [ 82  99 118], 1
    'localization.arc_color',               [111 132 134], 1
    'responseMarkerColor',                  [128 128 128], 1
    'fdbk.arc_color',                       [111 132 134], 1
    'fdbk.correctArc',                      [ 48 145  96], 1
    'fdbk.incorrectArc',                    [183 108  94], 1
    'prediction.arc_color',                 [ 97 136 132], 1
    'barBackColor',                         [136 136 136], 0
    'barFrameColor',                        [100 100 100], 0
    'barFillColor',                         [ 55 145 190], 1
    'thrLineColor',                         [190 125  45], 1
    'drawFixation default',                 [255 255 255], 0
    'drawMarker default',                   [255 255 255], 0
    'openWindow bg',                        [  0   0   0], 0
    'playSoundSweep arcColor',              [110 110 110], 0
    'playSoundSweep dimColor',              [130 130 130], 0
    'playSoundSweep dotColor',              [255 255 255], 0
    'calibration/effortGate bar labels',    [150 150 150], 0
    'simulation curveColor',                [210 190 110], 0
    'simulation arrowColor',                [205 205 205], 0
    'sim_textScreen prompt text',           [150 150 150], 0
    % ---- colors inside the PNGs, measured from the files (median of the flat regions)
    'low.png / high.png background',        [ 12  12  12], 0
    'low.png line',                         [ 69  90 116], 0
    'high.png line',                        [ 61  80 103], 0
    'bee.png wings',                        [235 223 199], 0
    'bee.png outline + antennae',           [ 74  91 107], 0
    'bee.png head + dark stripes',          [ 52  61  72], 0
    'bee.png yellow stripes',               [226 184  95], 0
    'picnic.png wicker, lid (main)',        [ 93  55  32], 0
    'picnic.png wicker, light',             [109  69  42], 0
    'picnic.png weave lines',               [ 70  40  22], 0
    'picnic.png outline',                   [ 32  23  17], 0
    'picnic.png cloth red',                 [114  43  34], 0
    'picnic.png cloth cream',               [149 132 118], 0
    'swatter.png frame + handle',           [111 132 134], 0
    'swatter.png mesh',                     [146 162 164], 0
    % ---- PNGs not analysed yet: still the old approximations
    'squeezeHigh.png background (approx)',  [ 13  36  56], 0
    'squeezeHigh.png hand icon (approx)',   [ 63 107 147], 0
    'head.png circle (approx)',             [ 77  61  48], 0
    'hive.png body (approx)',               [232 185  90], 0
    };
S.bgRGB      = [0 0 0];      % task background. Patches are shown on it and it is measured too.

S.targetLum  = [];           % cd/m2.  [] = auto: median of your equalize colors (lowered if one of them cannot reach it)
                             %         'bg' = same luminance as the background
                             %         number = your choice; colors that cannot reach it get mixed with white
S.tolPct     = 2;            % accepted deviation from target, in %

S.whitePointXYZ = [];        % [] = neutral is the measured background; D65 if the background is too dark for x,y
                             % or XYZ, e.g. [110 100 90] to compare with the old lab files
S.circleRadius  = 50;        % reference circle in the a*b* plot
S.intendedLab   = [];        % optional, one row per S.colors row: [L* a* b*] the color was designed to have

S.rampLevels   = 0:17:255;   % RGB levels per gun in 'ramps' mode (same as the Excel sheet)
S.patchSizePx  = 400;
S.typeInWindow = true;       % true  = type readings inside the stimulus window (one monitor)
                             % false = type in the MATLAB command window (needs a second monitor)
S.useIdentityClut = true;    % the task must do the same:  LoadIdentityClut(win);  and nothing else
S.outDir = '';               % '' = folder of this file
%% =====================================================================

S = checkSettings(S);
switch S.mode
    case 'ramps',  runRamps(S);
    case 'colors', runColors(S);
    otherwise,     error('S.mode must be ''ramps'' or ''colors''.');
end
end

%% ============================== COLORS ==============================
function runColors(S)
names = S.names;  rgb = S.rgb;  isEq = S.equalize;  n = size(rgb,1);
cal = loadNewestCal(S);
if isempty(cal)
    fprintf('\nNo ramp file for "%s" yet: you get the measurements and plots, but no corrected RGB.\nRun S.mode = ''ramps'' once to get them.\n', S.label);
else
    fprintf('\nUsing ramps: %s\n', cal.file);
end

% ---- identical RGB rows (and the background) are measured once
[patches, map] = uniqueRowsStable([S.bgRGB; rgb]);
map = map(2:end);                                   % patch of every row; patch 1 = background
labels = cell(1, size(patches,1));  labels{1} = 'BACKGROUND (whole screen)';
for p = 2:size(patches,1)
    rows = find(map == p);
    labels{p} = names{rows(1)};
    if numel(rows) > 1, labels{p} = sprintf('%s (+%d with the same RGB)', labels{p}, numel(rows) - 1); end
end
[Rp, aborted] = measurePatches(S, patches, labels);
bg = Rp(1,:);  R = Rp(map,:);  Lv = R(:,1);  xy = R(:,2:3);
if all(isnan(Lv)), fprintf('No color was measured. Nothing saved.\n'); return, end

% ---- neutral point for CIELAB (Y = 100 cd/m2 is L* = 100, same convention as the old lab files)
if ~isempty(S.whitePointXYZ)
    Wn = double(S.whitePointXYZ(:)');  wpNote = 'XYZ set by you';
elseif all(~isnan(bg(2:3)))
    Wn = 100 * [bg(2)/bg(3), 1, (1-bg(2)-bg(3))/bg(3)];  wpNote = 'measured background';
else
    Wn = [95.047 100 108.883];  wpNote = 'D65 (no x,y for the background)';
end
lab = xyz2labLocal(xyY2XYZ([Lv xy]), Wn);

% ---- target luminance (only the equalize = 1 rows count)
use = isEq & ~isnan(Lv);
Ymax = nan(n,1);
if ~isempty(cal)
    for i = find(use)', Ymax(i) = maxLum(cal, rgb(i,:), Lv(i)); end
end
if ischar(S.targetLum) && strcmpi(S.targetLum, 'bg') && ~isnan(bg(1))
    T = bg(1);  tNote = 'background luminance';
elseif isnumeric(S.targetLum) && ~isempty(S.targetLum)
    T = S.targetLum(1);  tNote = 'set by you';
elseif any(use)
    T = median(Lv(use));  tNote = 'auto = median of your equalize colors';
    if any(~isnan(Ymax)) && min(Ymax) < T
        [T, lim] = min(Ymax);
        tNote = sprintf('auto = brightest level every equalize color can reach as it is; limited by %s', names{lim});
    end
else
    T = NaN;  tNote = 'none: no measured row has equalize = 1';
end

% ---- deviation and corrected RGB
dev = 100 * (Lv - T) / T;
ok  = abs(dev) <= S.tolPct;
sug = nan(n,3);  Ypred = nan(n,1);  mdl = nan(n,1);  notes = repmat({''}, n, 1);
for i = 1:n
    if isnan(Lv(i)), notes{i} = 'not measured'; continue, end
    if ~isempty(cal), [s, yp, nt, mdl(i)] = suggestRGB(cal, rgb(i,:), Lv(i), T); end
    if ~isEq(i), notes{i} = 'measure only'; continue, end
    if ok(i)
        sug(i,:) = rgb(i,:);  Ypred(i) = Lv(i);  notes{i} = 'ok - keep';
    elseif ~isempty(cal)
        sug(i,:) = s;  Ypred(i) = yp;  notes{i} = nt;
    end
end
allOk = any(isEq) && all(ok(isEq));

% ---- save first (so a plotting problem can never cost you the readings), then report
stamp = datestr(now, 'yyyy-mm-dd_HHMMSS');
base  = fullfile(S.outDir, sprintf('colorCheck_%s_%s', S.label, stamp));
out = struct('settings', S, 'names', {names}, 'rgb', rgb, 'equalize', isEq, 'background', bg, 'Lv', Lv, 'xy', xy, ...
    'lab', lab, 'whitePointXYZ', Wn, 'target', T, 'devPct', dev, 'suggestedRGB', sug, ...
    'predictedLv', Ypred, 'notes', {notes}, 'aborted', aborted, 'when', stamp);
if ~isempty(cal), out.rampFile = cal.file; end
save([base '.mat'], 'out');
writeColorsCsv([base '.csv'], names, rgb, isEq, [Lv xy], lab, dev, sug, Ypred, notes, bg, S.bgRGB);
try, assignin('base', 'colorLumCheckResult', out); catch, end

line = repmat('-', 1, 150);
fprintf('\n%s\n', repmat('=', 1, 150));
fprintf('Background [%d %d %d]:  Lv %.2f   x %.4f  y %.4f\n', S.bgRGB, bg);
fprintf('Neutral point of the a*b* plot: %s\n', wpNote);
fprintf('Target: %.2f cd/m2  (%s),  tolerance +/- %g%%\n', T, tNote, S.tolPct);
if any(~isnan(Ymax))
    fprintf('Brightest common luminance of the equalize colors without losing saturation: %.2f cd/m2\n', min(Ymax));
end
if bg(1) > 5
    fprintf('Target is %+.0f%% relative to the background (S.targetLum = ''bg'' makes colors and background equal).\n', 100*(T-bg(1))/bg(1));
end
if aborted || any(isnan(Lv))
    fprintf('STOPPED EARLY: %d of %d rows measured.\n', sum(~isnan(Lv)), n);
end
fprintf('%s\n', line);
fprintf('%3s %2s  %-38s %-13s %7s %7s %7s %6s %6s %6s %7s  %-13s %7s  %s\n', ...
    '#', 'eq', 'item', 'RGB', 'Lv', 'x', 'y', 'L*', 'a*', 'b*', 'dev%', 'new RGB', 'pred Lv', 'note');
for i = 1:n
    devStr = '';  sugStr = '';  predStr = '';
    if isEq(i) && ~isnan(dev(i)),   devStr  = sprintf('%+.1f', dev(i)); end
    if isEq(i) && ~isnan(sug(i,1)), sugStr  = sprintf('%3d %3d %3d', sug(i,:)); predStr = sprintf('%.2f', Ypred(i)); end
    fprintf('%3d %2d  %-38s %-13s %7.2f %7.4f %7.4f %6.1f %6.1f %6.1f %7s  %-13s %7s  %s\n', ...
        i, isEq(i), names{i}, sprintf('%3d %3d %3d', rgb(i,:)), Lv(i), xy(i,:), lab(i,:), devStr, sugStr, predStr, notes{i});
end
fprintf('%s\n', line);
if ~isempty(cal) && any(abs(mdl(isEq) - 1) > 0.10)
    fprintf('Note: some colors differ > 10%% from what the ramps predict. If that persists, redo the ramps.\n');
end
if allOk
    fprintf('ALL EQUALIZE COLORS WITHIN +/- %g%% of %.2f cd/m2. These are the values for the task.\n', S.tolPct, T);
elseif ~any(isEq)
    fprintf('No row has equalize = 1, so there is nothing to correct.\n');
elseif ~isempty(cal)
    fprintf('Not there yet. Paste this table into the settings and run again:\n\n');
    newRGB = rgb;  fix = isEq & ~isnan(sug(:,1));  newRGB(fix,:) = sug(fix,:);
    printTable(names, newRGB, isEq);
    if isempty(S.targetLum)
        fprintf('\nand fix the target so it does not move between rounds:   S.targetLum = %.2f;\n', T);
    end
else
    fprintf('Not all equalize colors are within tolerance. Run S.mode = ''ramps'' once and the script will propose corrected RGB values.\n');
end
fprintf('Saved: %s (.mat .csv .png)\n', base);

try
    fig = plotColors(S, rgb, isEq, map, Lv, lab, T, bg(1), wpNote);
    saveas(fig, [base '.png']);
catch err
    fprintf('Plot problem (data are saved anyway): %s\n', err.message);
end
end

%% =============================== RAMPS ===============================
function runRamps(S)
lev = S.rampLevels;  nz = lev(lev > 0);  nL = numel(nz);
gun = {'red', 'green', 'blue'};
patches = [0 0 0];  labels = {'black'};
for g = 1:3
    p = zeros(nL,3);  p(:,g) = nz(:);  patches = [patches; p]; %#ok<AGROW>
    for k = 1:nL, labels{end+1} = sprintf('%s %d', gun{g}, nz(k)); end %#ok<AGROW>
end
patches = [patches; 255 255 255];  labels{end+1} = 'white';

[R, aborted] = measurePatches(S, patches, labels);
if aborted || any(isnan(R(:,1)))
    fprintf('Ramps not complete, no ramp file written. Your readings so far are in colorLumCheck_autosave.mat\n');
    return
end

lum = nan(nL+1, 3);  x = lum;  y = lum;
lum(1,:) = R(1,1);  x(1,:) = R(1,2);  y(1,:) = R(1,3);
for g = 1:3
    rows = 1 + (g-1)*nL + (1:nL);
    lum(2:end,g) = R(rows,1);  x(2:end,g) = R(rows,2);  y(2:end,g) = R(rows,3);
end
white = R(end,:);

cal = buildLUT(lev, lum);
cal.levels = lev;  cal.lum = lum;  cal.x = x;  cal.y = y;  cal.white = white;
cal.label = S.label;  cal.bgRGB = S.bgRGB;  cal.useIdentityClut = S.useIdentityClut;
cal.when = datestr(now, 'yyyy-mm-dd_HHMMSS');
cal.primaries_xy = primariesFromRamps(lum, x, y);   % black-corrected; NaN if too few x,y readings

base = fullfile(S.outDir, sprintf('monitorRamps_%s_%s', S.label, cal.when));
save([base '.mat'], 'cal');
writeRampsCsv([base '.csv'], lev, lum, x, y, white);

fprintf('\n================================ RAMPS ================================\n');
fprintf('Black level: %.2f cd/m2\n', cal.black);
fprintf('Gun maxima above black (R G B): %.2f  %.2f  %.2f cd/m2\n', cal.gunMax);
predW = cal.black + sum(cal.gunMax);
fprintf('White: measured %.2f, R+G+B predicts %.2f  (%+.1f%%)\n', white(1), predW, 100*(predW-white(1))/white(1));
if abs(predW - white(1)) / white(1) > 0.05
    fprintf('  -> more than 5%% off: the guns do not add up. Switch off dynamic contrast / eco / auto-brightness on the monitor and redo.\n');
end
for g = 1:3
    bad = find(diff(lum(:,g)) < 0) + 1;
    for k = bad(:)', fprintf('  -> %s %d reads LOWER than the level below it (%.2f < %.2f). Typo?\n', gun{g}, lev(k), lum(k,g), lum(k-1,g)); end
end
if all(~isnan(cal.primaries_xy(:)))
    fprintf('Primaries, black-corrected (x y):  R %.3f %.3f   G %.3f %.3f   B %.3f %.3f\n', cal.primaries_xy');
end
fprintf('Saved: %s (.mat .csv .png)\nNext: S.mode = ''colors''.\n', base);

try
    fig = figure('Color', 'w', 'Position', [100 100 620 460]);  hold on
    col = {'r', [0 .6 0], 'b'};  v = 0:255;
    for g = 1:3
        plot(v, cal.black + cal.gunLum(:,g), '-', 'Color', col{g});
        plot(lev, lum(:,g), 'o', 'Color', col{g}, 'MarkerFaceColor', col{g});
    end
    set(gca, 'YScale', 'log', 'XLim', [0 255]);  grid on
    xlabel('RGB level');  ylabel('Lv (cd/m^2)');
    title('Ramps: dots = your readings, lines = what the script uses. A dot off its line = typo.');
    saveas(fig, [base '.png']);
catch err
    fprintf('Plot problem (data are saved anyway): %s\n', err.message);
end
end

%% ===================== showing patches, typing readings =====================
function [R, aborted] = measurePatches(S, patches, labels)
% R = [Lv x y] per patch (x,y = NaN when only Lv was typed)
n = size(patches,1);  R = nan(n,3);  aborted = false;
autosave = fullfile(S.outDir, 'colorLumCheck_autosave.mat');
D = [];
if ~S.demo
    D = openDisplay(S);
    cleaner = onCleanup(@() closeDisplay(D)); %#ok<NASGU>   % also runs on error or Ctrl-C
end
i = 1;  msg = '';
while i <= n
    head = sprintf('%d/%d   %s   [%d %d %d]', i, n, labels{i}, patches(i,:));
    if S.demo
        R(i,:) = simReading(patches(i,:));
        fprintf('%-34s -> %7.2f %7.4f %7.4f\n', head, R(i,:));
        i = i + 1;  continue
    end
    str = getLine(S, D, patches(i,:), head, msg);  msg = '';
    if isequal(str, -1), aborted = true; break, end
    if strcmpi(strtrim(str), 'b'), i = max(1, i-1); continue, end
    [vals, good, msg] = parseReading(str);
    if ~good, continue, end
    R(i,:) = vals;
    try, save(autosave, 'R', 'patches', 'labels'); catch, end
    i = i + 1;
end
if ~S.demo && ~D.osClutWasLinear
    fprintf(['\nNOTE: before this script loaded the identity table, the graphics card had a NON-linear gamma table\n' ...
             '(color profile, night light...). These measurements are only valid for the task if the task also calls\n' ...
             'LoadIdentityClut(win) and does not load anything afterwards.\n']);
end
end

function D = openDisplay(S)
D = struct('win', [], 'rect', [], 'oldSync', [], 'oldDebug', [], 'osClutWasLinear', true);
try
    AssertOpenGL;
    KbName('UnifyKeyNames');
    D.oldSync  = Screen('Preference', 'SkipSyncTests', 1);     % timing is irrelevant for static patches
    D.oldDebug = Screen('Preference', 'VisualDebugLevel', 1);
    [D.win, D.rect] = Screen('OpenWindow', max(Screen('Screens')), S.bgRGB);
    if S.useIdentityClut
        oldClut = LoadIdentityClut(D.win);                     % returns the OLD table, do not load it back
        lin = linspace(0, 1, size(oldClut,1))' * [1 1 1];
        D.osClutWasLinear = max(abs(oldClut(:) - lin(:))) < 0.02;
    end
    Screen('TextSize', D.win, 20);
    D.patchRect = CenterRect([0 0 S.patchSizePx S.patchSizePx], D.rect);
    m = mean(S.bgRGB);                                         % dim text, far from the patch
    if m < 128, D.txt = min(255, round(m + 70)) * [1 1 1]; else, D.txt = max(0, round(m - 70)) * [1 1 1]; end
    HideCursor;
    if S.typeInWindow, ListenChar(2); end                      % keep typed digits out of the editor
catch err
    closeDisplay(D);
    rethrow(err);
end
end

function closeDisplay(D)
try, ListenChar(0); catch, end
try, ShowCursor; catch, end
try, RestoreCluts; catch, end
try, Screen('CloseAll'); catch, end
try
    if ~isempty(D.oldSync),  Screen('Preference', 'SkipSyncTests', D.oldSync); end
    if ~isempty(D.oldDebug), Screen('Preference', 'VisualDebugLevel', D.oldDebug); end
catch
end
end

function drawPatch(S, D, rgb, line1, line2)
Screen('FillRect', D.win, S.bgRGB);
Screen('FillRect', D.win, rgb, D.patchRect);
if ~isempty(line1), Screen('DrawText', D.win, line1, 40, D.rect(4) - 95, D.txt); end
if ~isempty(line2), Screen('DrawText', D.win, line2, 40, D.rect(4) - 60, D.txt); end
Screen('Flip', D.win);
end

function str = getLine(S, D, rgb, head, msg)
% returns the typed text, or -1 for quit
hint = 'Lv x y + Enter   (b = back, q / Esc = quit)';
if ~S.typeInWindow
    drawPatch(S, D, rgb, '', '');
    if ~isempty(msg), fprintf('   %s\n', msg); end
    str = input(sprintf('%s   %s : ', head, hint), 's');
    if strcmpi(strtrim(str), 'q'), str = -1; end
    return
end
str = '';
top = [head '      ' hint];
if ~isempty(msg), top = [head '      ' msg]; end
drawPatch(S, D, rgb, top, '> ');
[~, ~, prev] = KbCheck(-1);
while true
    [~, ~, kc] = KbCheck(-1);
    newKeys = find(kc & ~prev);  prev = kc;  changed = false;
    for k = newKeys
        name = KbName(k);
        if iscell(name), name = name{1}; end
        if isempty(name) || ~ischar(name), continue, end
        switch name
            case {'Return', 'ENTER'}
                s = strtrim(str);
                if strcmpi(s, 'q'), str = -1; return, end
                if ~isempty(s), return, end
            case 'ESCAPE'
                str = -1;  return
            case {'BackSpace', 'DELETE'}
                if ~isempty(str), str(end) = []; changed = true; end
            case 'space'
                str(end+1) = ' ';  changed = true; %#ok<AGROW>
            case {'decimal', 'KP_Decimal'}
                str(end+1) = '.';  changed = true; %#ok<AGROW>
            otherwise
                c = name(1);
                if numel(name) <= 2 && any(c == '0123456789.')       % '5%' , '5' (keypad) , '.>' , '.'
                    str(end+1) = c;  changed = true; %#ok<AGROW>
                elseif numel(name) == 2 && c == ','                   % decimal comma
                    str(end+1) = '.';  changed = true; %#ok<AGROW>
                elseif numel(name) == 1 && isletter(c)
                    str(end+1) = c;  changed = true; %#ok<AGROW>
                end
        end
    end
    if changed, drawPatch(S, D, rgb, top, ['> ' str]); end
    WaitSecs(0.005);
end
end

function [vals, good, why] = parseReading(str)
vals = [NaN NaN NaN];  good = false;  why = '';
v = str2double(regexp(strtrim(strrep(str, ',', '.')), '\s+', 'split'));
if any(isnan(v)) || ~(numel(v) == 1 || numel(v) == 3)
    why = 'NOT UNDERSTOOD. Type:  Lv x y   or just  Lv';  return
end
if v(1) < 0 || v(1) > 5000, why = 'Lv looks wrong, type it again';  return, end
if numel(v) == 3
    if v(2) <= 0 || v(3) <= 0 || v(2) + v(3) >= 1
        why = 'x and y must be between 0 and 1 (order is Lv x y)';  return
    end
    vals = v;
else
    vals(1) = v;
end
good = true;
end

%% ============================ monitor model ============================
function cal = buildLUT(levels, lum)
% Per gun: luminance ABOVE BLACK for every RGB level 0..255 (monotone interpolation of the readings).
cal.black = lum(1,1);
cal.gunLum = zeros(256,3);
for g = 1:3
    yy = max(lum(:,g) - cal.black, 0);  yy(1) = 0;
    for k = 2:numel(yy), yy(k) = max(yy(k), yy(k-1)); end
    t = interp1(levels(:), yy(:), (0:255)', 'pchip');
    for k = 2:256, t(k) = max(t(k), t(k-1)); end
    cal.gunLum(:,g) = t + (0:255)' * 1e-9;          % strictly increasing, so it can be inverted
end
cal.gunMax = cal.gunLum(end,:);
end

function c = gunLumOf(cal, rgb)
idx = min(max(round(rgb), 0), 255) + 1;
c = [cal.gunLum(idx(1),1), cal.gunLum(idx(2),2), cal.gunLum(idx(3),3)];
end

function Ymax = maxLum(cal, rgb, Ymeas)
% brightest this color can get with the same hue and saturation (largest gun goes to 255)
c = gunLumOf(cal, rgb);  M = Ymeas - cal.black;  on = c > 1e-6;
if isnan(Ymeas) || M <= 0 || ~any(on), Ymax = NaN; return, end
Ymax = cal.black + M * min(cal.gunMax(on) ./ c(on));
end

function [rgbNew, Ypred, note, k] = suggestRGB(cal, rgb, Ymeas, T)
% Scale the light of all three guns by the same factor (hue and saturation stay), using the
% MEASURED luminance of the color, so errors of the ramp model cancel out. If a gun would have
% to go above 255, mix in just enough white to reach the target.
rgbNew = [NaN NaN NaN];  Ypred = NaN;  note = '';  k = NaN;
c = gunLumOf(cal, rgb);  S0 = sum(c);  M = Ymeas - cal.black;
if ~(S0 > 1e-6) || ~(M > 0), note = 'too dark to correct'; return, end
k = M / S0;                                  % measured / predicted by the ramps
need = (T - cal.black) / k;                  % light above black the model has to deliver
m = cal.gunMax;  W = sum(m);
if need <= 0, note = 'target is below the black level'; return, end
if need > W,  note = 'target is above what white can give'; return, end
a = need / S0;  cNew = a * c;  note = 'scaled';
if any(cNew > m)
    kk = c - S0 * m / W;  rhs = m * (1 - need / W);  pos = kk > 1e-12;
    a = max(0, min([a, rhs(pos) ./ kk(pos)]));
    b = (need - a * S0) / W;
    cNew = a * c + b * m;
    note = sprintf('mixed with white (%.0f%% of its light)', 100 * b * W / need);
end
cNew = min(max(cNew, 0), m);
v0 = zeros(1,3);
for g = 1:3, v0(g) = interp1(cal.gunLum(:,g), (0:255)', cNew(g)); end
best = inf;
for j = 0:7                                   % try rounding each gun down/up, keep the closest
    v = min(max(floor(v0) + bitget(j, 1:3), 0), 255);
    v(cNew < 1e-9) = 0;
    yp = cal.black + k * sum(gunLumOf(cal, v));
    if abs(yp - T) < best, best = abs(yp - T); rgbNew = v; Ypred = yp; end
end
end

function P = primariesFromRamps(lum, x, y)
% Slope of X and Z against Y along each ramp. The intercept soaks up the black level, so the
% result is the chromaticity of the gun itself, not gun + black.
P = nan(3,2);
for g = 1:3
    i = find(~isnan(x(:,g)) & ~isnan(y(:,g)));  i = i(i > 1);
    if numel(i) < 3, continue, end
    Y = lum(i,g);  X = Y .* x(i,g) ./ y(i,g);  Z = Y .* (1 - x(i,g) - y(i,g)) ./ y(i,g);
    pX = polyfit(Y, X, 1);  pZ = polyfit(Y, Z, 1);
    s = pX(1) + 1 + pZ(1);
    P(g,:) = [pX(1) / s, 1 / s];
end
end

function r = simReading(rgb)
% DEMO monitor: sRGB-like curve, 1 cd/m2 black, a bit of noise, no x,y below 5 cd/m2
m = [29 100 10.6];  P = [0.646 0.329; 0.300 0.600; 0.150 0.060];
v = rgb / 255;  f = ((v + 0.055) / 1.055) .^ 2.4;  f(v <= 0.04045) = v(v <= 0.04045) / 12.92;
XYZ = xyY2XYZ([1.0 0.28 0.31]);
for g = 1:3, XYZ = XYZ + m(g) * f(g) * xyY2XYZ([1 P(g,:)]); end
XYZ = XYZ * (1 + 0.004 * randn);
r = [round(XYZ(2) * 100) / 100, round(XYZ(1:2) / sum(XYZ) * 1e4) / 1e4];
if r(1) < 5, r(2:3) = NaN; end
end

%% ============================== color math ==============================
function XYZ = xyY2XYZ(LvXY)
Y = LvXY(:,1);  x = LvXY(:,2);  y = LvXY(:,3);
XYZ = [Y .* x ./ y, Y, Y .* (1 - x - y) ./ y];
end

function lab = xyz2labLocal(XYZ, Wn)
r = bsxfun(@rdivide, XYZ, Wn);
d = 6/29;  f = r .^ (1/3);  lo = r <= d^3;
f(lo) = r(lo) / (3*d^2) + 4/29;
lab = [116*f(:,2) - 16, 500*(f(:,1) - f(:,2)), 200*(f(:,2) - f(:,3))];
end

%% ============================ plots and files ============================
function fig = plotColors(S, rgb, isEq, map, Lv, lab, T, bgLv, wpNote)
% Numbers in both panels are the row numbers (#) of the printed table.
n = numel(Lv);
first = false(n,1);  [~, ia] = unique(map, 'first');  first(ia) = true;    % one marker per measured patch
fig = figure('Color', 'w', 'Position', [60 60 1250 540]);

axes('Position', [0.05 0.13 0.42 0.77]);  hold on            % (axes, not subplot: safe with EEGLAB/Biosig on the path)
bars = find(isEq & first & ~isnan(Lv));
if isempty(bars), bars = find(first & ~isnan(Lv)); end
nb = numel(bars);
top = 1.25 * max([Lv(bars); T]);
if ~(top > 0), top = 1; end
for j = 1:nb
    i = bars(j);
    rectangle('Position', [j - 0.38, 0, 0.76, max(Lv(i), 1e-6)], 'FaceColor', rgb(i,:) / 255, 'EdgeColor', 'k');
    d = 100 * (Lv(i) - T) / T;
    if abs(d) <= S.tolPct, tc = [0 .45 0]; else, tc = [.8 0 0]; end
    if ~isnan(d), text(j, Lv(i) + 0.04 * top, sprintf('%+.1f%%', d), 'HorizontalAlignment', 'center', 'Color', tc, 'FontWeight', 'bold'); end
end
xl = [0.4, max(nb,1) + 0.6];
if ~isnan(T)
    plot(xl, [T T], 'k-', 'LineWidth', 1.5);
    plot(xl, T * (1 + S.tolPct/100) * [1 1], 'k--');
    plot(xl, T * (1 - S.tolPct/100) * [1 1], 'k--');
end
if ~isnan(bgLv) && bgLv < top, plot(xl, [bgLv bgLv], ':', 'Color', [.4 .4 .4], 'LineWidth', 1.5); end
tick = cell(1, nb);  for j = 1:nb, tick{j} = sprintf('#%d', bars(j)); end
set(gca, 'XLim', xl, 'YLim', [0 top], 'XTick', 1:nb, 'XTickLabel', tick, 'Color', [.9 .9 .9]);
xlabel('row # of the table (equalize = 1 rows)');  ylabel('Lv (cd/m^2)');
title(sprintf('Luminance: target %.2f (solid), +/- %g%% (dashed), background %.2f (dotted)', T, S.tolPct, bgLv));

axes('Position', [0.56 0.13 0.40 0.77]);  hold on
th = linspace(0, 2*pi, 361);
plot(S.circleRadius * cos(th), S.circleRadius * sin(th), '-', 'Color', [.55 .55 .55]);
plot(0, 0, 'k+', 'MarkerSize', 10);
haveInt = isequal(size(S.intendedLab), [n 3]);
for i = find(first)'
    if any(isnan(lab(i,:))), continue, end
    if haveInt && ~any(isnan(S.intendedLab(i,:)))
        plot([S.intendedLab(i,2) lab(i,2)], [S.intendedLab(i,3) lab(i,3)], 'k-');
        plot(S.intendedLab(i,2), S.intendedLab(i,3), 'ks', 'MarkerSize', 11);
    end
    if isEq(i), ms = 13; ec = 'k'; lw = 1.5; else, ms = 8; ec = [.45 .45 .45]; lw = 0.5; end
    plot(lab(i,2), lab(i,3), 'o', 'MarkerSize', ms, 'MarkerFaceColor', rgb(i,:) / 255, 'MarkerEdgeColor', ec, 'LineWidth', lw);
    if isEq(i) || hypot(lab(i,2), lab(i,3)) > 8, text(lab(i,2) + 3, lab(i,3) + 3, sprintf('#%d', i)); end   % grays stay unlabeled
end
lim = 1.3 * max([S.circleRadius; abs(lab(:,2)); abs(lab(:,3))]);
axis equal;  set(gca, 'XLim', [-lim lim], 'YLim', [-lim lim], 'Color', [.9 .9 .9]);  grid on
xlabel('a*  (green - red)');  ylabel('b*  (blue - yellow)');
title(sprintf('CIELAB, center (+) = %s. Big markers = equalize rows', wpNote));
end

function printTable(names, rgb, isEq)
fprintf('S.colors = {\n');
for i = 1:numel(names)
    fprintf('    %-40s [%3d %3d %3d], %d\n', ['''' names{i} ''','], rgb(i,:), isEq(i));
end
fprintf('    };\n');
end

function writeColorsCsv(file, names, rgb, isEq, R, lab, dev, sug, Ypred, notes, bg, bgRGB)
fid = fopen(file, 'w');
if fid < 0, fprintf('Could not write %s\n', file); return, end
fprintf(fid, 'row,item,equalize,R,G,B,Lv,x,y,Lstar,astar,bstar,dev_pct,newR,newG,newB,predLv,note\n');
fprintf(fid, '0,"background",0,%d,%d,%d,%.3f,%.4f,%.4f,,,,,,,,,\n', bgRGB, bg);
for i = 1:numel(names)
    fprintf(fid, '%d,"%s",%d,%d,%d,%d,%.3f,%.4f,%.4f,%.2f,%.2f,%.2f,%.2f,%d,%d,%d,%.3f,"%s"\n', i, names{i}, isEq(i), rgb(i,:), ...
        R(i,:), lab(i,:), dev(i), sug(i,:), Ypred(i), notes{i});
end
fclose(fid);
end

function writeRampsCsv(file, lev, lum, x, y, white)
fid = fopen(file, 'w');
if fid < 0, fprintf('Could not write %s\n', file); return, end
fprintf(fid, 'level,R_Lv,R_x,R_y,G_Lv,G_x,G_y,B_Lv,B_x,B_y\n');
for k = 1:numel(lev)
    fprintf(fid, '%d,%.3f,%.4f,%.4f,%.3f,%.4f,%.4f,%.3f,%.4f,%.4f\n', lev(k), ...
        lum(k,1), x(k,1), y(k,1), lum(k,2), x(k,2), y(k,2), lum(k,3), x(k,3), y(k,3));
end
fprintf(fid, 'white,%.3f,%.4f,%.4f\n', white);
fclose(fid);
end

%% ============================== housekeeping ==============================
function cal = loadNewestCal(S)
cal = [];
d = dir(fullfile(S.outDir, sprintf('monitorRamps_%s_*.mat', S.label)));
if isempty(d), return, end
[~, i] = max([d.datenum]);
tmp = load(fullfile(S.outDir, d(i).name));
cal = tmp.cal;  cal.file = d(i).name;
if now - d(i).datenum > 180
    fprintf('Note: that ramp file is more than 6 months old.\n');
end
end

function S = checkSettings(S)
S.mode = lower(S.mode);
if isempty(S.outDir), S.outDir = fileparts(mfilename('fullpath')); end
if isempty(S.outDir), S.outDir = pwd; end
if S.demo, S.label = 'DEMO'; end
C = S.colors;
if ~iscell(C) || size(C,2) ~= 3, error('S.colors must be a cell table with 3 columns: name, [R G B], equalize.'); end
n = size(C,1);
S.names = cell(1,n);  S.rgb = zeros(n,3);  S.equalize = false(n,1);
for i = 1:n
    S.names{i} = char(C{i,1});
    v = round(double(C{i,2}(:)'));
    if numel(v) ~= 3 || any(v < 0 | v > 255), error('Row %d (%s): RGB must be three values 0-255.', i, S.names{i}); end
    S.rgb(i,:) = v;
    S.equalize(i) = logical(C{i,3});
end
S.bgRGB = round(double(S.bgRGB(:)'));
S.rampLevels = unique([0, round(double(S.rampLevels(:)')), 255]);
end

function [u, map] = uniqueRowsStable(M)
% unique rows in order of first appearance; map(i) = row of u that holds M(i,:)
u = zeros(0, size(M,2));  map = zeros(size(M,1), 1);
for i = 1:size(M,1)
    j = find(all(bsxfun(@eq, u, M(i,:)), 2), 1);
    if isempty(j), u(end+1,:) = M(i,:);  j = size(u,1); end %#ok<AGROW>
    map(i) = j;
end
end
