function [ttl, markers] = effort_ttl_triggers(triggerLog)
% effort_ttl_triggers  Split a task triggerLog into rows that were sent as TTL / EyeLink codes
% and log-only marker rows.
%
%   [ttl, markers] = effort_ttl_triggers(data.triggerLog)
%
% Since September 2026 the task appends LOG-ONLY rows to data.triggerLog with code = NaN
% (SIM_REMINDER_START_* / SIM_REMINDER_END_*, bracketing the in-task environment reminder that
% precedes MAIN_BLOCK_START). They carry no parallel-port pulse and no numeric EyeLink code, so
% anything that matches triggerLog codes against the EEG or EyeLink event stream must use `ttl`,
% not the raw table. Use `markers` to find the reminder window (e.g. to trim it out).

if ~istable(triggerLog) || ~ismember('code', triggerLog.Properties.VariableNames)
    error('effort_ttl_triggers: expected the task triggerLog table (timestamp, code, label).');
end
isTTL   = isfinite(double(triggerLog.code));
ttl     = triggerLog(isTTL, :);
markers = triggerLog(~isTTL, :);
end
