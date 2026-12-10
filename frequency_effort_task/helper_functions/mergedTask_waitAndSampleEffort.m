function [t_abs, v_out] = mergedTask_waitAndSampleEffort(waitSec, abortKey, prefs, zeroOffset)
% mergedTask_waitAndSampleEffort
% -----------------------------------------------------------------------
% Drop-in replacement for mergedTask_waitOrAbort that also samples the
% grip force voltage on every iteration of the wait loop.
%
% Inputs:
%   waitSec    - duration to wait/sample (seconds)
%   abortKey   - KbName index of the abort key (optional)
%   prefs      - task prefs struct
%   zeroOffset - calibration baseline voltage to subtract so samples are in
%                the SAME eff units as the gate trace and the calibrated
%                thresholds (calibration.lowThr/highThr). Defaults to 0 and
%                is treated as 0 if missing/non-finite.
%
% Returns:
%   t_abs  - absolute GetSecs() timestamps of each sample
%   v_out  - corresponding effort voltages, eff units = max(0, raw - zeroOffset)
%
% If prefs.useHandgrip is false or prefs is not supplied, falls back to a
% plain mergedTask_waitOrAbort call and returns empty arrays.
% -----------------------------------------------------------------------

t_abs = [];
v_out = [];

if nargin < 1 || isempty(waitSec) || waitSec <= 0, return; end
if nargin < 2, abortKey = []; end
if nargin < 4 || isempty(zeroOffset) || ~isfinite(zeroOffset), zeroOffset = 0; end

% Fall back to plain wait if no handgrip or prefs not provided
if nargin < 3 || isempty(prefs) || ~isfield(prefs, 'useHandgrip') || ~prefs.useHandgrip
    mergedTask_waitOrAbort(waitSec, abortKey);
    return;
end

capacity = max(500, ceil(waitSec * 500));
t_buf = nan(capacity, 1);
v_buf = nan(capacity, 1);
n = 0;

t0 = GetSecs();
while (GetSecs() - t0) < waitSec
    if ~isempty(abortKey)
        [kd, ~, kc] = KbCheck(-1);
        if kd && kc(abortKey), error('User:Abort', 'Aborted by user.'); end
    end
    nowT = GetSecs();
    v    = max(0, mergedTask_readEffortVolt(prefs) - zeroOffset);   % eff units (match gate trace)
    n = n + 1;
    if n > numel(t_buf)
        t_buf = [t_buf; nan(capacity, 1)]; %#ok<AGROW>
        v_buf = [v_buf; nan(capacity, 1)]; %#ok<AGROW>
    end
    t_buf(n) = nowT;
    v_buf(n) = v;
    remaining = waitSec - (GetSecs() - t0);
    WaitSecs('YieldSecs', min(0.005, max(0.001, remaining)));
end

t_abs = t_buf(1:n);
v_out = v_buf(1:n);
end
