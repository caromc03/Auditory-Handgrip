function mergedTask_saveSession(data, prefs) %#ok<INUSD>
% mergedTask_saveSession
% Saves data to a temp file first, then renames to the canonical sessionFile.
% This prevents the canonical file from being corrupted if a write fails
% mid-stream (e.g. the existing file is locked on Windows).
resultsDir   = data.paths.subject.results.dir;
sessionFile  = data.paths.subject.results.sessionFile;
if ~exist(resultsDir, 'dir')
    mkdir(resultsDir);
end

tmpFile = [sessionFile(1:end-4) '_tmp.mat'];
save(tmpFile, 'data', '-v7.3');

% Atomic replace: only swap in the new file after a successful write.
if exist(sessionFile, 'file')
    delete(sessionFile);
end
movefile(tmpFile, sessionFile);
end
