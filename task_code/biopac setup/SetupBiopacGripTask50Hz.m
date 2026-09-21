function SetupBiopacGripTask50Hz(channel, sampleRateMs)
% Convenience wrapper for the grip task.
% Defaults: channel 1, 20 ms/sample (50 Hz), NO daemon.

if nargin < 1 || isempty(channel)
    channel = 1;
end
if nargin < 2 || isempty(sampleRateMs)
    sampleRateMs = 20;
end

fprintf('Running SetupBiopac(%d, %g) ...\n', channel, sampleRateMs);
SetupBiopac(channel, sampleRateMs);
StartAcquisitionNoDaemon();

fprintf('BIOPAC prepared for handgrip task with getMostRecentSample().\n');
fprintf('Do NOT call startMPAcqDaemon() in this workflow.\n');
end
