function row = mergedTask_sendTrigger(ioObj, devices, prefs, code, label)
% mergedTask_sendTrigger
% Sends an 8-bit TTL pulse when enabled and mirrors the same numeric code
% to EyeLink when enabled.

if nargin < 5
    label = '';
end

ts = GetSecs();

if ~isnan(code)
    if isfield(prefs, 'useParallelPort') && prefs.useParallelPort && ~isempty(ioObj)
        try
            io64(ioObj, prefs.LPTaddr, code);
            WaitSecs(prefs.triggerPulseMs / 1000);
            io64(ioObj, prefs.LPTaddr, 0);
        catch ME
            fprintf('[Trigger warning] Parallel-port trigger failed: %s\n', ME.message);
        end
    end

    if isfield(devices, 'useEL') && devices.useEL && prefs.sendEyelinkMsgs
        try
            Eyelink('Message', '%d', code);
        catch ME
            fprintf('[Trigger warning] EyeLink message failed: %s\n', ME.message);
        end
    end
end

row = cell2table({ts, double(code), string(label)}, ...
    'VariableNames', {'timestamp', 'code', 'label'});
end
