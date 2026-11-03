function [runLog, runsInEEG, autoRuns] = effort_eeg_runlog(paths, runsInEEG)
% effort_eeg_runlog  Task logs of the runs contained in a subject's EEG recording (step 1).
%
%   [runLog, runsInEEG, autoRuns] = effort_eeg_runlog(paths, runsInEEG)
%
%   runsInEEG  run numbers in recording order (0 training, 1 session1, 2 session2). [] = every run whose
%              grip file exists; then autoRuns is true and effort_eeg_epoch may still drop the training
%              run if the EEG turns out not to contain it (recorder started after training).
%   runLog(i)  .run, .tag ('training' / 'session1' / 'session2'), .codes (TTL codes the task sent, as
%              plain doubles in the order sent), .eyeAsc (path of the run's EyeLink .asc)
%
% Call this BEFORE EEGLAB is on the path: its plugins shadow the table functions triggerLog needs.
% data.triggerLog also holds log-only rows with code = NaN (SIM_REMINDER_* markers): no port pulse was
% sent for them, effort_ttl_triggers drops them, and the sequence then matches the EEG marker stream.

subjectID = paths.subjectID;

runsAvail = [];
for s = [0 1 2]
    rf = effort_run_files(paths, s);                       % grip file name to look for
    if exist(rf.gripMat, 'file') == 2, runsAvail(end+1) = s; end %#ok<AGROW>
end
autoRuns = isempty(runsInEEG);
if autoRuns, runsInEEG = runsAvail; end
if isempty(runsInEEG), error('%s: no grip file found in %s.', subjectID, paths.rawBehavior); end
missingRun = setdiff(runsInEEG, runsAvail);
if ~isempty(missingRun), error('%s: no grip file for run(s) %s.', subjectID, mat2str(missingRun)); end

runLog = struct('run', {}, 'tag', {}, 'codes', {}, 'eyeAsc', {});
for i = 1:numel(runsInEEG)
    rf = effort_run_files(paths, runsInEEG(i));
    S  = load(rf.gripMat);
    [ttl, markers] = effort_ttl_triggers(S.data.triggerLog);
    runLog(i).run    = runsInEEG(i);
    runLog(i).tag    = rf.tag;
    runLog(i).codes  = double(ttl.code(:));
    runLog(i).eyeAsc = rf.eyeAsc;
    fprintf('%s %-9s: %d TTL triggers in the task log (%d log-only marker rows ignored)\n', ...
        subjectID, rf.tag, numel(runLog(i).codes), height(markers));
end
end
