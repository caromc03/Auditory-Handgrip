function mergedTask_waitOrAbort(waitSec, abortKey)
% mergedTask_waitOrAbort
% Interruptible wait that checks for the abort key during the pause.

if nargin < 1 || isempty(waitSec) || waitSec <= 0
    return;
end
if nargin < 2 || isempty(abortKey)
    WaitSecs(waitSec);
    return;
end

t0 = GetSecs();                 
while (GetSecs() - t0) < waitSec
    [kd, ~, kc] = KbCheck(-1);
    if kd && kc(abortKey)   
        error('User:Abort', 'Aborted by user.');
    end
    remaining = waitSec - (GetSecs() - t0);
    WaitSecs('YieldSecs', min(0.01, max(0.001, remaining)));
end
end
