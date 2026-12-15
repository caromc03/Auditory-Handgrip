function [EEG, recon] = reconstruct_split_triggers(EEG, varargin)
% RECONSTRUCT_SPLIT_TRIGGERS  Rebuild full 8-bit task trigger codes from EEG
% whose parallel-port byte was split across the BrainVision 'S' and 'R' inputs.
%
% THE LOGIC (brief):
%   A parallel port sends 0-255 over 8 wires = two nibbles of 4 bits each: a
%   LOW nibble (value 0-15) and a HIGH nibble (0-7 for our codes, max 126).
%   Any code = 16*highNibble + lowNibble  (base-16 version of "tens and ones";
%   e.g. 71 = 4*16 + 7). On this rig the cable routed the low nibble to the
%   Stimulus input and the high nibble to the Response input, so each code >= 16
%   was logged as a SIMULTANEOUS pair, e.g. 71 -> 'S 7' + 'R 4'. That is why 'S'
%   never exceeds 15 and 'R' never exceeds 7. We pair the S and R marks at the
%   same latency and recombine:  code = 16*R + S  (lossless -- the full byte was
%   always there, just spread across two streams). Codes < 16 appear as 'S'
%   alone; exact multiples of 16 appear as 'R' alone.
%
%   The task code is fine (it writes the full byte; EyeLink got it intact) -- the
%   split is purely the EEG trigger wiring. Permanent fix: route all 8 lines to
%   one input. Until then, call this once per dataset before epoching.
%
% USAGE
%   EEG = reconstruct_split_triggers(EEG);
%   EEG = reconstruct_split_triggers(EEG, 'triggerLog', data.triggerLog);
%   [EEG, recon] = reconstruct_split_triggers(EEG, 'tol', 2, 'prefix', 'c');
%   % then: EEG = pop_epoch(EEG, {'c71','c72','c73','c74','c75','c76'}, [-2 2]);
%
% OPTIONS (name/value)
%   'tol'          cluster tolerance in SAMPLES for treating S+R as simultaneous
%                  (default 2; keep well below your inter-trigger spacing).
%   'prefix'       prepended to reconstructed event types so they are easy to
%                  epoch on and never clash with the original S/R (default 'c').
%   'swap'         false (default): code = 16*R + S. Set true if the HIGH nibble
%                  was routed to 'S' instead (then code = 16*S + R).
%   'triggerLog'   optional data.triggerLog table -> prints a count + unique-code
%                  validation against the task log.
%   'keepOriginal' true (default): append reconstructed events and KEEP the
%                  original S/R/boundary events (boundary still guards epoching
%                  across recording breaks). false: keep only reconstructed.
%   'verbose'      true (default): print a short summary.
%
% OUTPUT
%   EEG    same struct with reconstructed events appended (types '<prefix><code>')
%   recon  struct: .code (Nx1) and .latency (Nx1 samples), in time order.
%
% Run ONCE per dataset (re-running would duplicate events).

% ---- options ------------------------------------------------------------
p = inputParser;
p.addParameter('tol', 2, @(x) isnumeric(x) && isscalar(x) && x >= 0);
p.addParameter('prefix', 'c', @(x) ischar(x) || isstring(x));
p.addParameter('swap', false, @(x) islogical(x) || ismember(x,[0 1]));
p.addParameter('triggerLog', [], @(x) isempty(x) || istable(x) || isnumeric(x));
p.addParameter('keepOriginal', true, @(x) islogical(x) || ismember(x,[0 1]));
p.addParameter('verbose', true, @(x) islogical(x) || ismember(x,[0 1]));
p.parse(varargin{:});
opt = p.Results;
prefix = char(opt.prefix);

if ~isfield(EEG, 'event') || isempty(EEG.event)
    error('reconstruct_split_triggers:noEvents', 'EEG.event is empty -- nothing to reconstruct.');
end

% guard against accidental double-run
existingTypes = string({EEG.event.type});
if any(startsWith(existingTypes, prefix) & ~ismissing(str2double(extractAfter(existingTypes, prefix))))
    warning('reconstruct_split_triggers:rerun', ...
        'Events starting with prefix ''%s'' already exist -- this looks like a re-run. Reload the raw EEG first to avoid duplicate events.', prefix);
end

% ---- parse S / R markers ------------------------------------------------
nEv  = numel(EEG.event);
lat  = nan(nEv,1);
val  = nan(nEv,1);
kind = strings(nEv,1);
for i = 1:nEv
    if isfield(EEG.event(i), 'latency') && ~isempty(EEG.event(i).latency)
        lat(i) = double(EEG.event(i).latency);
    end
    tok = regexp(strtrim(char(string(EEG.event(i).type))), '^([SR])\s*(\d+)$', 'tokens', 'once');
    if ~isempty(tok)
        kind(i) = tok{1};
        val(i)  = str2double(tok{2});
    end
end

keep = (kind ~= "") & isfinite(lat);
if ~any(keep)
    error('reconstruct_split_triggers:noSR', ...
        'No S/R markers found. Check unique({EEG.event.type}) -- types should look like ''S 71''/''R 4''.');
end
lat = lat(keep); val = val(keep); kind = kind(keep);
[lat, ord] = sort(lat); val = val(ord); kind = kind(ord);

% ---- cluster simultaneous marks (one cluster = one trigger) -------------
cid = cumsum([true; diff(lat) > opt.tol]);
nC  = max(cid);
codeRec = nan(nC,1);
latRec  = nan(nC,1);
highNibble = nan(nC,1);   % the wire that must stay 0-7 (R, or S if swapped); >7 cannot be a real task code
for c = 1:nC
    sel = (cid == c);
    s = val(sel & kind == "S");
    r = val(sel & kind == "R");
    sv = 0; rv = 0;
    if ~isempty(s), sv = s(1); end
    if ~isempty(r), rv = r(1); end
    if opt.swap
        codeRec(c) = 16*sv + rv; highNibble(c) = sv;
    else
        codeRec(c) = 16*rv + sv; highNibble(c) = rv;
    end
    latRec(c) = min(lat(sel));
end

% a high nibble > 7 is impossible for a real task code (see header); drop it as electrical noise
% (e.g. a stray pulse between runs) rather than let it silently shift every later trigger by one
noiseCluster = highNibble > 7;
if any(noiseCluster) && opt.verbose
    fprintf('[reconstruct] dropped %d cluster(s) with high nibble > 7 (code %s): not a valid task code, treated as noise.\n', ...
        sum(noiseCluster), mat2str(codeRec(noiseCluster)'));
end
codeRec(noiseCluster) = []; latRec(noiseCluster) = []; nC = numel(codeRec);
recon = struct('code', codeRec, 'latency', latRec);

% ---- optional validation against the task log ---------------------------
logCodes = [];
if ~isempty(opt.triggerLog)
    if istable(opt.triggerLog) && ismember('code', opt.triggerLog.Properties.VariableNames)
        logCodes = double(opt.triggerLog.code);     % table form (clean MATLAB path)
    elseif isnumeric(opt.triggerLog)
        logCodes = double(opt.triggerLog(:));        % plain code vector (EEGLAB-safe)
    end
end
if ~isempty(logCodes)
    okCount  = (nC == numel(logCodes));
    okUnique = isequal(sort(unique(codeRec)), sort(unique(logCodes)));
    if opt.verbose
        fprintf('[reconstruct] reconstructed %d | triggerLog %d  -> %s\n', ...
            nC, numel(logCodes), local_tern(okCount, 'COUNT MATCH', 'COUNT MISMATCH'));
        fprintf('[reconstruct] unique codes match: %s\n', local_tern(okUnique, 'YES', 'NO'));
        if ~okUnique
            fprintf('[reconstruct] codes look scrambled -- try ''swap'', true (reversed nibble wiring).\n');
        end
    end
end

% ---- write reconstructed events back ------------------------------------
if opt.keepOriginal
    n0 = numel(EEG.event);
    for c = 1:nC
        EEG.event(n0+c).type    = sprintf('%s%d', prefix, codeRec(c));
        EEG.event(n0+c).latency = latRec(c);
    end
else
    clear E;
    for c = 1:nC
        E(c).type    = sprintf('%s%d', prefix, codeRec(c)); %#ok<AGROW>
        E(c).latency = latRec(c);                           %#ok<AGROW>
    end
    EEG.event = E;
end

EEG = eeg_checkset(EEG, 'eventconsistency');

if opt.verbose
    fprintf('[reconstruct] added %d events ''%s<code>'' (e.g. %s71); epoch on those.\n', ...
        nC, prefix, prefix);
end
end

% ------------------------------------------------------------------------
function out = local_tern(cond, a, b)
if cond, out = a; else, out = b; end
end
