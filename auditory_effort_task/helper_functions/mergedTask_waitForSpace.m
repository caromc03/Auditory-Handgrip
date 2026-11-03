function mergedTask_waitForSpace(prefs, abortKey, minReadSec)
if nargin < 3
    minReadSec = 0;
end
spaceCandidates = [KbName('SPACE') KbName('space')];
spaceCandidates = spaceCandidates(isfinite(spaceCandidates) & spaceCandidates > 0);
spaceCandidates = unique(spaceCandidates);
if isempty(spaceCandidates)
    spaceCandidates = KbName(prefs.task.advanceKeyName);
end

% Prevent held keys from instantly skipping the next screen on Windows.
while true
    [kd, ~, kc] = KbCheck(-1);
    if kd && kc(abortKey)
        error('User:Abort', 'Aborted by user.');
    end
    if ~kd
        break;
    end
    WaitSecs('YieldSecs', 0.01);
end

mergedTask_waitOrAbort(minReadSec, abortKey);

while true
    [kd, ~, kc] = KbCheck(-1);
    if kd
        if kc(abortKey)
            error('User:Abort', 'Aborted by user.');
        end
        if any(kc(spaceCandidates))
            break;
        end
    end
    WaitSecs('YieldSecs', 0.005);
end

while true
    [kd, ~, kc] = KbCheck(-1);
    if kd && kc(abortKey)
        error('User:Abort', 'Aborted by user.');
    end
    if ~kd
        break;
    end
    WaitSecs('YieldSecs', 0.01);
end
end
