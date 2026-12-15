function chk = effort_eeg_iccheck(EEG, comps, varargin)
% effort_eeg_iccheck  What would removing these ICA components take out of the ERP channels? (step 8b, before step 9)
%
%   chk = effort_eeg_iccheck(EEG, comps, 'name', value, ...)
%
%   EEG     the step 8 dataset: epoched, with the ICA and ALL its components. Run it BEFORE step 9
%           (after pop_subcomp the removed components no longer exist).
%   comps   the list: the components planned for removal (to_ICAreject from subject_EEG_cleaning)
%
% The check changes nothing in the data. It tests exactly the components it is given: the list, plus
% the ones named in 'also' (components that are NOT on the list: held out, or candidates). The table
% says for each one whether it is on the list.
%
% Why. A component is put on the list because an artifact is in it (map, spectrum, heartbeat, eye
% score). That does not say whether brain signal is in it as well, and removing a component removes
% everything it holds. This check asks of every component: if it is removed, how does the average
% response to the sound change at the channels we analyse? An artifact that has nothing to do with
% the sound averages out over trials and changes nothing. A change beyond chance means the component
% holds something locked to the sound. Its route and its shape say what kind:
%
%   leak    the component sits on one far electrode and reaches the ERP channels only through the
%           average reference (its weight there is under 'leakMax' of its peak weight). A sound-locked
%           artifact on that electrode; removing the component cleans the ERP.
%   spike   it reaches the ERP channels directly, but the deflection is thin (under 'spikeMs' wide
%           after the low-pass). Not a brain response; artifact.
%   WAVE    a slow deflection that reaches the ERP channels directly. May be brain signal: decide
%           before removing. The price of keeping the component is the artifact it also holds.
%
% Which channels ('regions'). The ERP channels are listed by region. The default covers the places
% where the P300 family is expected, plus the motor sites of the squeeze:
%   frontal    Fz                front of the midline (with FCz and Cz: the early, surprise-driven part)
%   central    C3, FCz, Cz, C4   centre of the head; C3 and C4 = motor cortex
%   parietal   P3, CPz, Pz, P4   back of the top of the head (the classic, later P300)
% A listed channel that is not in the dataset is skipped with a note. The side frontal sites (F3, F4)
% are left out on purpose: they border the eye and forehead-muscle zone. To add them, or any site:
%   'regions', {'frontal', {'F3','Fz','F4'}; 'central', {'C3','FCz','Cz','C4'}; 'parietal', {'P3','CPz','Pz','P4'}}
%
% What it measures. Each component's activity is low-passed like the final data ('lowpassHz'), baselined
% per trial ('baseline') and averaged over trials. Multiplied by the component's weight at a channel,
% that average IS the part of the channel's ERP the removal takes away. The table gives its largest
% size inside 'win' per region, and the channel and time where it is biggest overall. Chance is measured
% by flipping the sign of random trials ('nPerm' times), which destroys anything time-locked and leaves
% the noise of averaging: "x chance" = that size / the size 95% of the flipped averages stay below.
% A component is flagged (LOOK) when it reaches 'minUV' in any region and p < 'pMax'. Everything else
% cannot change the ERPs at these channels.
%
% Together. Pieces that are small one by one can add up. So the same measure is taken for the list as a
% whole, the eye components aside (their removal is meant to change the ERP), and for the list without
% its WAVE components. For that second one the time and the width of the largest change are given too:
% "spike" = thin, artifact; "SLOW" = a slow change is left although no single component was flagged.
%
% Options (defaults)
%   'also'      []           components that are not on the list, tested the same way (not removed)
%   'eyes'      []           components confirmed by the eye score: shown, not judged
%   'regions'   see above    N x 2 cell: {'name', {channels}; ...}
%   'keyChans'  {}           a plain list of channels instead of regions (one region, 'ERP channels')
%   'win'       [100 600]    ms after the sound: where the ERP claims are made
%   'baseline'  [-100 0]     ms; [] = no baseline (then a constant offset counts as a change)
%   'lowpassHz' 30           same low-pass as step 9; [] = none
%   'minUV'     0.2          a change smaller than this does not matter for a 1 uV effect
%   'pMax'      0.01         how sure it must be that the change is not averaging noise
%   'nPerm'     1000         sign flips
%   'leakMax'   0.05         largest ERP-channel weight / peak weight; below this = reference leak
%                            (a single electrode among 64 gives 1/63 = 0.016)
%   'spikeMs'   40           width at half height below this = spike (the 30 Hz low-pass alone makes
%                            a sharp transient about 20 to 30 ms wide)
%   'label'     ''           for the printout (subject ID); it is not written into the figure
%   'plotWin'   [-200 1000]  ms shown in the figure
%   'plot'      true         'figFile' '' (save the figure as this .png)      'fontSize' 11
%
% Output chk: comps (the list, then the 'also' ones), onList, peakChan, reach; regions (names), keyChans
%   (labels, in region order), keyRegion (region number of each key channel), skipped (listed channels
%   not in the dataset); found (key channels x comps, uV), foundRegion (regions x comps), largest,
%   atChan, atMs, chance, xChance, p, widthMs, kind ('eye', 'ok', 'leak', 'spike', 'wave'), verdict
%   (text); of the list: ok, artifact, wave, eye; of the 'also' ones: alsoWave, alsoFine; together
%   (found, chance, p, atMs, widthMs, kind per key channel; row 1 = the list, row 2 = the list without
%   its WAVE components, row 3 = the list plus the 'also' ones; eye components aside in all three); and
%   for the picture: times, erpBefore (nothing removed), erpEyesOut (only the eye components removed),
%   erpAfterList, erpAfterNoWave, erpAfterAll (key channels x time), part (comps x time: the part of
%   the ERP at the key channel where it is largest); o (options used).
%
% Figure. One row of panels per region, one panel per channel, all on the same uV scale: black thick =
% the ERP with only the eye components removed, orange = after removing the list, blue dashed = after
% removing the list without its WAVE components, grey dash-dot = if the 'also' components were removed
% as well; the grey band is 'win'. Where orange leaves black inside the band, the list changes the ERP
% you analyse. Bottom: the part each flagged component would take away (thick = WAVE).
%
% The flags are evidence for a decision, not the decision. A slow wave can also be a slow artifact
% (an eye movement toward the sound, a pulse wave if the heartbeat is locked to the sound, a skin
% potential). Judge a WAVE component together with its map, spectrum, eye and heart numbers; when in
% doubt keep it in the data.
%
% 2026-12-13: first version (six ERP channels). Same day: regions (frontal, central, parietal); 'also';
% the TOGETHER block leaves the eye components aside and reports time, width and kind.

% ---- options ----
o = struct('regions', {{'frontal', {'Fz'}; 'central', {'C3','FCz','Cz','C4'}; 'parietal', {'P3','CPz','Pz','P4'}}}, ...
           'keyChans', {{}}, 'also', [], 'win', [100 600], 'baseline', [-100 0], ...
           'lowpassHz', 30, 'minUV', 0.2, 'pMax', 0.01, 'nPerm', 1000, 'leakMax', 0.05, 'spikeMs', 40, ...
           'eyes', [], 'label', '', 'plotWin', [-200 1000], 'plot', true, 'figFile', '', 'fontSize', 11);
names = fieldnames(o);
if mod(numel(varargin), 2) ~= 0, error('effort_eeg_iccheck: options come as ''name'', value pairs.'); end
for v = 1:2:numel(varargin)
    hit = find(strcmpi(varargin{v}, names));
    if isempty(hit), error('effort_eeg_iccheck: unknown option ''%s''.', varargin{v}); end
    o.(names{hit}) = varargin{v+1};
end

% ---- checks ----
if isempty(EEG.icaweights) || isempty(EEG.icawinv)
    error('effort_eeg_iccheck: the dataset has no ICA. Run this on the step 8 dataset.');
end
if EEG.trials < 2, error('effort_eeg_iccheck: the dataset must be epoched.'); end
comps = double(comps(:)');
if isempty(comps), error('effort_eeg_iccheck: the list of components is empty.'); end
if any(comps ~= round(comps)) || any(comps < 1), error('effort_eeg_iccheck: comps must be component numbers.'); end
if numel(unique(comps)) < numel(comps)
    warning('effort_eeg_iccheck: the list holds duplicate component numbers; each one is used once. Tidy the list.');
    comps = unique(comps, 'stable');
end
also = double(o.also(:)');
if any(also ~= round(also)) || any(also < 1), error('effort_eeg_iccheck: ''also'' must hold component numbers.'); end
also  = unique(also, 'stable');
both  = also(ismember(also, comps));                          % named in 'also' but on the list: judged as listed
also  = also(~ismember(also, comps));
nList = numel(comps);
comps = [comps also];                                         % everything that is tested
onList = [true(1, nList), false(1, numel(also))];
nIC = size(EEG.icaweights, 1);
if any(comps > nIC)
    error(['effort_eeg_iccheck: component %d is to be tested but this dataset has only %d components. Run the check on the ' ...
           'step 8 dataset, BEFORE step 9 (after the removal the components are gone): re-run steps 5 and 7 first.'], max(comps), nIC);
end

% ---- ICA matrices ----
ics = EEG.icachansind; if isempty(ics), ics = 1:EEG.nbchan; end
W    = double(EEG.icaweights) * double(EEG.icasphere);       % components x channels
Winv = double(EEG.icawinv);                                   % channels x components
if ~isequal(size(Winv), [numel(ics) nIC]) || norm(Winv - pinv(W), 'fro') > 1e-3 * norm(Winv, 'fro')
    fprintf('effort_eeg_iccheck: icawinv does not match the weights; using pinv(icaweights * icasphere).\n');
    Winv = pinv(W);
end
labs = {EEG.chanlocs(ics).labels};

% ---- the ERP channels, by region ----
if ~isempty(o.keyChans)                                       % a plain list = one region
    if ischar(o.keyChans), o.keyChans = {o.keyChans}; end
    o.regions = {'ERP channels', o.keyChans};
end
R = o.regions;
if ~iscell(R) || isempty(R) || size(R, 2) ~= 2
    error('effort_eeg_iccheck: ''regions'' is a cell with one row per region: {''name'', {channels}; ...}.');
end
regName = {}; keyLab = {}; keyReg = []; rk = []; skipped = {};
for r = 1:size(R, 1)
    ch = R{r, 2}; if ischar(ch), ch = {ch}; end
    if ~ischar(R{r, 1}) || ~iscellstr(ch)
        error('effort_eeg_iccheck: row %d of ''regions'' must be a name and a cell of channel labels.', r);
    end
    got = false;
    for c = 1:numel(ch)
        hit = find(strcmpi(ch{c}, labs), 1);
        if isempty(hit), skipped{end+1} = ch{c}; continue, end                     %#ok<AGROW>
        if any(rk == hit), continue, end                                           % listed twice: used once
        if ~got, regName{end+1} = R{r, 1}; got = true; end                         %#ok<AGROW>
        keyLab{end+1} = labs{hit}; keyReg(end+1) = numel(regName); rk(end+1) = hit; %#ok<AGROW>
    end
end
if isempty(rk)
    error('effort_eeg_iccheck: none of the ERP channels (%s) is among the ICA channels of this dataset.', strjoin(skipped, ', '));
end
nR = numel(regName); nK = numel(rk);

% ---- time windows, filter ----
t  = double(EEG.times(:)');                                   % ms
wi = find(t >= o.win(1) & t <= o.win(2));
if numel(wi) < 3, error('effort_eeg_iccheck: the window ''win'' holds fewer than 3 samples of the epoch.'); end
if isempty(o.baseline)
    bi = [];
else
    bi = find(t >= o.baseline(1) & t <= o.baseline(2));
    if isempty(bi), error('effort_eeg_iccheck: the baseline window is outside the epoch.'); end
end
doLP = ~isempty(o.lowpassHz);
if doLP, [fb, fa] = butter(4, o.lowpassHz / (EEG.srate / 2)); end
nC = numel(comps); nP = EEG.pnts; nT = EEG.trials;

% ---- component activity: low-pass, baseline, average ----
D = reshape(EEG.data(ics, :, :), numel(ics), []);             % channels x samples
if any(isnan(D(:))), error('effort_eeg_iccheck: NaN in the EEG channels of the dataset.'); end
A = single(W(comps, :)) * single(D);                          % tested components x samples
clear D
abar = zeros(nP, nC);                                         % average over trials (component units)
Awin = zeros(numel(wi), nT, nC);                              % the window, every trial
for j = 1:nC
    a = double(reshape(A(j, :), nP, nT));
    if doLP, a = filtfilt(fb, fa, a); end
    if ~isempty(bi), a = a - mean(a(bi, :), 1); end
    abar(:, j)    = mean(a, 2);
    Awin(:, :, j) = a(wi, :);
end
clear A a

% ---- size of each component's part of the ERP, against chance ----
restore = false;
try, st = rng; rng(1); restore = true; catch, end              %#ok<CTCH> same flips every run
S = sign(randn(nT, o.nPerm)); S(S == 0) = 1;                  % one column of trial signs per flip
if restore, try, rng(st); catch, end, end                      %#ok<CTCH>
wK = Winv(rk, comps);                                         % weights at the key channels (key x comps)
amax = zeros(1, nC); imax = zeros(1, nC);
for j = 1:nC, [amax(j), imax(j)] = max(abs(abar(wi, j))); end
found = abs(wK) .* amax;                                      % uV, key channels x comps
[largest, kBest] = max(found, [], 1);
foundReg = zeros(nR, nC);                                     % the same per region
for r = 1:nR, foundReg(r, :) = max(found(keyReg == r, :), [], 1); end
atMs  = t(wi(imax));
i95   = ceil(0.95 * o.nPerm);
chance = zeros(1, nC); p = zeros(1, nC);
for j = 1:nC
    nul = sort(max(abs(Awin(:, :, j) * S), [], 1) / nT);      % largest size of each flipped average
    chance(j) = nul(i95) * abs(wK(kBest(j), j));
    p(j)      = (1 + sum(nul >= amax(j))) / (1 + o.nPerm);
end
xChance = largest ./ max(chance, eps);
[peakW, pk] = max(abs(Winv(:, comps)), [], 1);                % the component's own strongest electrode
reach = max(abs(wK), [], 1) ./ peakW;                         % how much of it arrives at the ERP channels
widthMs = zeros(1, nC);                                       % width of the main deflection at half its height
for j = 1:nC, widthMs(j) = local_width(abar(:, j), wi(imax(j)), EEG.srate); end

% ---- verdict per component ----
isEye = ismember(comps, o.eyes);
kind = cell(1, nC); verdict = cell(1, nC);
for j = 1:nC
    if isEye(j)
        kind{j} = 'eye';   verdict{j} = 'eye   not judged here (eye score)';
    elseif largest(j) < o.minUV
        kind{j} = 'ok';    verdict{j} = sprintf('ok    under %.2f uV at the ERP channels', o.minUV);
    elseif p(j) >= o.pMax
        kind{j} = 'ok';    verdict{j} = 'ok    within the noise of averaging';
    elseif reach(j) < o.leakMax
        kind{j} = 'leak';  verdict{j} = sprintf('LOOK  leak: artifact on %s, arriving through the average reference', labs{pk(j)});
    elseif widthMs(j) < o.spikeMs
        kind{j} = 'spike'; verdict{j} = sprintf('LOOK  spike: only %.0f ms wide, not a brain response', widthMs(j));
    else
        kind{j} = 'wave';  verdict{j} = sprintf('LOOK  WAVE: %.0f ms wide, may be brain signal', widthMs(j));
    end
end
isWave = strcmp(kind, 'wave');
isOK   = strcmp(kind, 'ok');
isArt  = ismember(kind, {'leak', 'spike'});
listWave = any(isWave & onList);
hasAlso  = any(~onList);

% ---- together, the eye components aside: the list, the list without its WAVEs, the list plus the 'also' ones ----
sets = {onList & ~isEye, onList & ~isEye & ~isWave, ~isEye};
tg = struct('found', zeros(3, nK), 'chance', zeros(3, nK), 'p', ones(3, nK), 'atMs', nan(3, nK), 'widthMs', nan(3, nK));
tg.kind = repmat({'ok'}, 3, nK);
A2 = reshape(Awin, [], nC);                                   % (window samples x trials) x comps
for s = 1:3
    if ~any(sets{s}), continue, end
    for k = 1:nK
        X = reshape(A2(:, sets{s}) * wK(k, sets{s})', numel(wi), nT);
        [tg.found(s, k), im] = max(abs(mean(X, 2)));
        nul = sort(max(abs(X * S), [], 1) / nT);
        tg.chance(s, k)  = nul(i95);
        tg.p(s, k)       = (1 + sum(nul >= tg.found(s, k))) / (1 + o.nPerm);
        tg.atMs(s, k)    = t(wi(im));
        tg.widthMs(s, k) = local_width(abar(:, sets{s}) * wK(k, sets{s})', wi(im), EEG.srate);
        if tg.found(s, k) >= o.minUV && tg.p(s, k) < o.pMax
            if tg.widthMs(s, k) < o.spikeMs, tg.kind{s, k} = 'spike'; else, tg.kind{s, k} = 'SLOW'; end
        end
    end
end
clear A2 Awin

% ---- the ERP at the key channels now, and after the removal (the eye components count as removed throughout) ----
keyIdx = ics(rk);
erpBefore = zeros(nK, nP);
for k = 1:nK
    x = double(reshape(EEG.data(keyIdx(k), :, :), nP, nT));
    if doLP, x = filtfilt(fb, fa, x); end
    if ~isempty(bi), x = x - mean(x(bi, :), 1); end
    erpBefore(k, :) = mean(x, 2)';
end
gone = isEye;                    erpEyesOut     = erpBefore - wK(:, gone) * abar(:, gone)';   % reference for the picture
gone = isEye | onList;           erpAfterList   = erpBefore - wK(:, gone) * abar(:, gone)';
gone = isEye | sets{2};          erpAfterNoWave = erpBefore - wK(:, gone) * abar(:, gone)';
erpAfterAll = erpBefore - wK * abar';                                                        % the list plus the 'also' ones
part = zeros(nC, nP);
for j = 1:nC, part(j, :) = wK(kBest(j), j) * abar(:, j)'; end

% ---- printout ----
lbl = o.label; if isempty(lbl), lbl = 'dataset'; end
line = repmat('=', 1, 110);
if isempty(o.baseline), blTxt = 'no baseline'; else, blTxt = sprintf('baseline %g..%g ms', o.baseline); end
if doLP, lpTxt = sprintf('%g Hz low-pass', o.lowpassHz); else, lpTxt = 'no low-pass'; end
regTxt = '';
for r = 1:nR, regTxt = [regTxt sprintf('%s: %s   ', regName{r}, strjoin(keyLab(keyReg == r), ', '))]; end   %#ok<AGROW>
fprintf('\n%s\n%s   COMPONENT REMOVAL CHECK: what would the planned removal take out of the ERP channels?\n%s\n', line, lbl, line);
fprintf('TESTED (the check removes nothing)\n');
fprintf('  on the list, %d: %s\n', nList, local_list(comps(onList)));
if hasAlso, fprintf('  NOT on the list, tested only, %d: %s\n', sum(~onList), local_list(comps(~onList))); end
if ~isempty(both), fprintf('  (''also'' names %s, which the list holds already: judged as on the list)\n', local_list(both)); end
fprintf('HOW TO READ (%d trials, %s, %s)\n', nT, lpTxt, blTxt);
fprintf('  ERP channels by region:  %s\n', strtrim(regTxt));
if ~isempty(skipped), fprintf('  NOT in this dataset, skipped: %s\n', strjoin(skipped, ', ')); end
fprintf('  list       = yes: step 9 would remove it. no: tested only.\n');
fprintf('  %s (uV) = the largest part of the average ERP this component would take away in that region,\n', strjoin(regName, ', '));
fprintf('               inside %g..%g ms. "largest at" and "ms" = the channel and the time where it is biggest overall.\n', o.win);
fprintf('  x chance   = that biggest size / what the noise of averaging alone reaches (95%% of %d random sign flips).\n', o.nPerm);
fprintf('  reach      = its weight at the ERP channels / its weight at its own strongest electrode (1/63 = 0.016 for one far electrode).\n');
fprintf('  LOOK when it reaches %.2f uV in a region and p < %.2g. Everything else cannot change the ERPs at these channels.\n', o.minUV, o.pMax);
fprintf('    leak  = reach under %.2f: an artifact on one far electrode, arriving through the average reference. Removing it cleans the ERP.\n', o.leakMax);
fprintf('    spike = under %g ms wide: not a brain response. Artifact.\n', o.spikeMs);
fprintf('    WAVE  = a slow deflection reaching the ERP channels directly: may be brain signal. Decide before removing; when in doubt keep it.\n\n');
rw  = max(9, max(cellfun(@numel, regName)) + 2);              % width of a region column
hdr = '   IC  list  peak at';
for r = 1:nR, hdr = [hdr sprintf(['%' num2str(rw) 's'], regName{r})]; end                                  %#ok<AGROW>
hdr = [hdr '   largest at    ms  x chance  width ms  reach   verdict'];
fprintf('%s\n  %s\n', hdr, repmat('-', 1, numel(hdr) + 36));
[~, ordJ] = sort(largest .* ~isEye, 'descend');
ordJ = [find(isEye), ordJ(~isEye(ordJ))];                     % eye components first, then by size
yn = {'no', 'yes'};
for j = ordJ
    fprintf('  %3d  %-4s  %-7s', comps(j), yn{onList(j) + 1}, labs{pk(j)});
    fprintf(['%' num2str(rw) '.2f'], foundReg(:, j));
    fprintf('   %-10s %5.0f  %8.1f  %8.0f  %5.2f   %s\n', keyLab{kBest(j)}, atMs(j), xChance(j), widthMs(j), reach(j), verdict{j});
end

cw = 7; gw = zeros(1, nR); h1 = ''; h2 = '';                  % TOGETHER: one column per key channel, grouped by region
for r = 1:nR
    seg   = sprintf(['%' num2str(cw) 's'], keyLab{keyReg == r});
    gw(r) = max(numel(seg), numel(regName{r}) + 1);           % a group is at least as wide as its name
    h1    = [h1 sprintf(['%' num2str(gw(r)) 's'], regName{r}) ' |'];                                        %#ok<AGROW>
    h2    = [h2 sprintf(['%' num2str(gw(r)) 's'], seg) ' |'];                                               %#ok<AGROW>
end
fprintf('\nTOGETHER, the eye components aside: largest change of the average ERP inside %g..%g ms\n', o.win);
fprintf('  %-37s %s\n  %-37s %s\n', '', h1, '', h2);
if listWave
    fprintf('  %-37s %s\n', 'removing the list, uV', local_row(tg.found(1, :), keyReg, '%7.2f', gw));
    fprintf('  %-37s %s\n', '     x chance', local_row(tg.found(1, :) ./ max(tg.chance(1, :), eps), keyReg, '%7.1f', gw));
    fprintf('  %-37s %s\n', 'the list without its WAVEs, uV', local_row(tg.found(2, :), keyReg, '%7.2f', gw));
else
    fprintf('  %-37s %s\n', 'removing the list, uV', local_row(tg.found(2, :), keyReg, '%7.2f', gw));
end
fprintf('  %-37s %s\n', '     x chance', local_row(tg.found(2, :) ./ max(tg.chance(2, :), eps), keyReg, '%7.1f', gw));
fprintf('  %-37s %s\n', '     at ms', local_row(tg.atMs(2, :), keyReg, '%7.0f', gw));
fprintf('  %-37s %s\n', '     width ms', local_row(tg.widthMs(2, :), keyReg, '%7.0f', gw));
fprintf('  %-37s %s\n', '     what that is', local_row(tg.kind(2, :), keyReg, '%7s', gw));
if hasAlso
    fprintf('  %-37s %s\n', 'the list plus the ones not on it, uV', local_row(tg.found(3, :), keyReg, '%7.2f', gw));
    fprintf('  %-37s %s\n', '     x chance', local_row(tg.found(3, :) ./ max(tg.chance(3, :), eps), keyReg, '%7.1f', gw));
end
fprintf('     ok = under %.2f uV or within the noise of averaging; spike = thin, artifact; SLOW = small pieces add up to a slow change.\n', o.minUV);

fprintf('\nSUMMARY\n');
fprintf('  ON THE LIST (step 9 removes these)\n');
fprintf('    cannot change these ERPs (ok):                %s\n', local_list(comps(isOK & onList)));
fprintf('    artifact inside the ERP window (leak, spike): %s   -> removing them cleans the ERP\n', local_list(comps(isArt & onList)));
fprintf('    may hold brain signal (WAVE):                 %s   -> decide before step 9; when in doubt take it off the list\n', local_list(comps(isWave & onList)));
fprintf('    eye components, not judged:                   %s\n', local_list(comps(isEye & onList)));
if hasAlso
    fprintf('  NOT ON THE LIST (tested only)\n');
    fprintf('    may hold brain signal (WAVE):                 %s   -> leave them off\n', local_list(comps(isWave & ~onList)));
    fprintf('    no objection from this check:                 %s   -> may be added if the map and the spectrum say artifact\n', local_list(comps(~isWave & ~isEye & ~onList)));
end
if listWave, restTxt = 'the list without its WAVEs, together:'; else, restTxt = 'the list, taken together:'; end
slow = find(strcmp(tg.kind(2, :), 'SLOW'));
if isempty(slow)
    fprintf('  %-46s no slow change at any ERP channel\n', restTxt);
else
    txt = '';
    for k = slow, txt = [txt sprintf('%s %.2f uV at %.0f ms; ', keyLab{k}, tg.found(2, k), tg.atMs(2, k))]; end   %#ok<AGROW>
    fprintf('  %-46s SLOW change at %s\n', restTxt, txt);
    fprintf('  %-46s -> small pieces add up there: look at the picture before step 9\n', '');
end
if any(isEye), refTxt = 'the ERP with only the eye components removed'; else, refTxt = 'the ERP now'; end
fprintf('  Picture: black thick = %s, orange = after removing the list', refTxt);
if listWave, fprintf(',\n           blue dashed = after removing the list without its WAVEs'); end
if hasAlso,  fprintf(',\n           grey dash-dot = if the ones not on the list were removed as well'); end
fprintf('. Grey band = %g..%g ms.\n', o.win);

% ---- figure ----
if o.plot
    pw   = t >= o.plotWin(1) & t <= o.plotWin(2);
    scr  = get(0, 'ScreenSize');                                          % [1 1 width height]; empty or 1 x 1 without a display
    if numel(scr) == 4 && scr(3) > 800 && scr(4) > 600
        fpos = [scr(1) + 0.02 * scr(3), scr(2) + 0.06 * scr(4), min(0.96 * scr(3), 1700), min(0.86 * scr(4), 1050)];
    else
        fpos = [40 40 1500 950];
    end
    fh   = figure('Name', 'component removal check', 'Color', 'w', 'Position', fpos);
    grey = [0.92 0.92 0.92]; cList = [0.835 0.369 0]; cNoW = [0 0.447 0.698]; cAll = [0.45 0.45 0.45];
    fsT  = o.fontSize; fsL = o.fontSize - 1; fsK = o.fontSize - 2;        % titles and axis labels / key and legend / ticks
    nCol = max(accumarray(keyReg(:), 1));                                 % one row of panels per region
    rowOf = keyReg; colOf = zeros(1, nK);
    for r = 1:nR
        kk = find(keyReg == r);
        colOf(kk) = floor((nCol - numel(kk)) / 2) + (1:numel(kk));        % a short row is centred
    end
    yy = [erpEyesOut(:, pw), erpAfterList(:, pw), erpAfterNoWave(:, pw), erpAfterAll(:, pw)];
    yl = [min(yy(:)) max(yy(:))]; yl = yl + [-1 1] * max(0.06 * diff(yl), 0.1);   % one scale for every channel panel
    gx = [0.075 0.985]; gy = [0.41 0.945];                                % the area of the channel panels
    cwid = diff(gx) / nCol; rhei = diff(gy) / nR;
    for k = 1:nK
        axes('Position', [gx(1) + (colOf(k) - 1) * cwid, gy(2) - rowOf(k) * rhei + 0.02, cwid - 0.02, rhei - 0.03]); %#ok<LAXES>
        hold on
        patch(o.win([1 2 2 1]), yl([1 1 2 2]), grey, 'EdgeColor', 'none');
        plot(o.plotWin, [0 0], '-', 'Color', [0.7 0.7 0.7], 'LineWidth', 0.5);
        plot([0 0], yl, ':', 'Color', [0.4 0.4 0.4]);
        if hasAlso, plot(t(pw), erpAfterAll(k, pw), '-.', 'Color', cAll, 'LineWidth', 1.1); end
        plot(t(pw), erpEyesOut(k, pw), 'k', 'LineWidth', 1.8);
        plot(t(pw), erpAfterList(k, pw), '-', 'Color', cList, 'LineWidth', 1.1);
        if listWave, plot(t(pw), erpAfterNoWave(k, pw), '--', 'Color', cNoW, 'LineWidth', 1.1); end
        xlim(o.plotWin); ylim(yl);
        set(gca, 'FontSize', fsK, 'Box', 'off', 'TickDir', 'out', 'Layer', 'top');
        text(0.03, 0.96, keyLab{k}, 'Units', 'normalized', 'VerticalAlignment', 'top', 'FontSize', fsT, 'FontWeight', 'bold');
        if colOf(k) == min(colOf(rowOf == rowOf(k)))                      % first panel of its row: the scale and the region
            ylabel(sprintf('%s (\\muV)', regName{rowOf(k)}), 'FontSize', fsT);
        else
            set(gca, 'YTickLabel', []);
        end
        if any(rowOf > rowOf(k) & colOf == colOf(k))                      % a panel sits below: it carries the time labels
            set(gca, 'XTickLabel', []);
        else
            xlabel('ms from sound', 'FontSize', fsT);
        end
    end
    if any(isEye), keyTxt = 'black thick = ERP with only the eye components removed'; else, keyTxt = 'black thick = ERP now'; end
    keyTxt = [keyTxt '     orange = after removing the list'];
    if listWave, keyTxt = [keyTxt '     blue dashed = the list without its WAVEs']; end
    if hasAlso,  keyTxt = [keyTxt '     grey dash-dot = if the ones not on the list went too']; end
    keyTxt = sprintf('Average of n = %d sounds, same scale in every panel.     %s', nT, keyTxt);
    annotation('textbox', [0.02 0.955 0.96 0.04], 'String', keyTxt, 'EdgeColor', 'none', ...
        'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', 'FontSize', fsL);

    axes('Position', [gx(1), 0.075, 0.69, 0.235]); hold on
    look = find(~isEye & ~isOK);
    [~, oo] = sort(largest(look), 'descend'); look = look(oo(1:min(10, numel(oo))));
    if isempty(look)
        text(0.5, 0.5, 'no component is flagged', 'Units', 'normalized', 'HorizontalAlignment', 'center', 'FontSize', fsT);
        axis off
    else
        pal = [0 0.62 0.45; 0.58 0.25 0.60; 0.55 0.35 0.05; 0.85 0.15 0.50; 0.50 0.55 0.10; 0.10 0.50 0.55; 0.15 0.20 0.55];
        sty = {'-', '--', ':'};
        yy = part(look, pw); yl = [min(yy(:)) max(yy(:))]; yl = yl + [-1 1] * max(0.08 * diff(yl), 0.05);
        patch(o.win([1 2 2 1]), yl([1 1 2 2]), grey, 'EdgeColor', 'none');
        plot(o.plotWin, [0 0], '-', 'Color', [0.7 0.7 0.7], 'LineWidth', 0.5);
        plot([0 0], yl, ':', 'Color', [0.4 0.4 0.4]);
        hc = cell(1, numel(look)); leg = cell(1, numel(look));
        for q = 1:numel(look)
            j = look(q);
            if isWave(j), lw = 2.2; else, lw = 0.9; end
            hc{q}  = plot(t(pw), part(j, pw), sty{ceil(q / size(pal, 1))}, 'Color', pal(mod(q - 1, size(pal, 1)) + 1, :), 'LineWidth', lw);
            leg{q} = sprintf('IC %d at %s (%s)', comps(j), keyLab{kBest(j)}, upper(kind{j}));
            if ~onList(j), leg{q} = [leg{q}(1:end-1) ', not on the list)']; end
        end
        xlim(o.plotWin); ylim(yl);
        set(gca, 'FontSize', fsK, 'Box', 'off', 'TickDir', 'out', 'Layer', 'top');
        xlabel('ms from sound', 'FontSize', fsT); ylabel('\muV', 'FontSize', fsT);
        title('What each flagged component would take away from the average ERP, at the ERP channel where that is largest (thick = WAVE)', ...
            'FontSize', fsT, 'FontWeight', 'normal');
        axes('Position', [gx(1) + 0.705, 0.075, gx(2) - gx(1) - 0.705, 0.235]); hold on    % the key, drawn by hand (same look everywhere)
        for q = 1:numel(look)
            yq = 1 - (q - 0.5) / max(numel(look), 7);
            plot([0 0.1], [yq yq], get(hc{q}, 'LineStyle'), 'Color', get(hc{q}, 'Color'), 'LineWidth', get(hc{q}, 'LineWidth'));
            text(0.14, yq, leg{q}, 'FontSize', fsL, 'VerticalAlignment', 'middle');
        end
        xlim([0 1]); ylim([0 1]); axis off
    end
    if ~isempty(o.figFile)
        try
            print(fh, '-dpng', '-r150', o.figFile);
        catch err
            warning('effort_eeg_iccheck: could not save the figure (%s).', err.message);
        end
    end
end

% ---- output ----
chk = struct('comps', comps, 'onList', onList, 'peakChan', {labs(pk)}, 'reach', reach, 'regions', {regName}, ...
    'keyChans', {keyLab}, 'keyRegion', keyReg, 'skipped', {skipped}, 'found', found, 'foundRegion', foundReg, ...
    'largest', largest, 'atChan', {keyLab(kBest)}, 'atMs', atMs, 'chance', chance, 'xChance', xChance, 'p', p, ...
    'widthMs', widthMs, 'kind', {kind}, 'verdict', {verdict}, 'ok', comps(isOK & onList), 'artifact', comps(isArt & onList), ...
    'wave', comps(isWave & onList), 'eye', comps(isEye & onList), 'alsoWave', comps(isWave & ~onList), ...
    'alsoFine', comps(~isWave & ~isEye & ~onList), 'together', tg, 'times', t, 'erpBefore', erpBefore, ...
    'erpEyesOut', erpEyesOut, 'erpAfterList', erpAfterList, 'erpAfterNoWave', erpAfterNoWave, 'erpAfterAll', erpAfterAll, ...
    'part', part, 'o', o);
end


function w = local_width(x, i0, srate)
% width (ms) at half height of the deflection of x that peaks at sample i0
s = sign(x(i0)); h = 0.5 * abs(x(i0)); n = numel(x);
L = i0; while L > 1 && s * x(L-1) >= h, L = L - 1; end
R = i0; while R < n && s * x(R+1) >= h, R = R + 1; end
w = (R - L + 1) * 1000 / srate;
end


function s = local_row(v, keyReg, fmt, gw)
% one printed row of the TOGETHER block: the values of each region (right-aligned in its group), then a bar
s = '';
for r = 1:max(keyReg)
    if iscell(v), seg = sprintf(fmt, v{keyReg == r}); else, seg = sprintf(fmt, v(keyReg == r)); end
    s = [s sprintf(['%' num2str(gw(r)) 's'], seg) ' |'];                   %#ok<AGROW>
end
end


function s = local_list(v)
% component numbers as text, 'none' when empty
if isempty(v), s = 'none'; else, s = ['[' strtrim(sprintf('%d ', sort(v))) ']']; end
end
