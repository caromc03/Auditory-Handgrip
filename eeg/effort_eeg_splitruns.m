function effort_eeg_splitruns(filtFile, paths, subjectID)
% effort_eeg_splitruns  Split the cleaned, filtered epochs of the recording into one file per run (step 11).
%
%   effort_eeg_splitruns(filtFile, paths, subjectID)
%
%   filtFile  the last saved _FILT_STIM.mat (run this after the LAST pass through step 9)
%
% Writes <id>_EEG_finalpreproc_training / _session1 / _session2 (what effort_erp loads), each holding
%   EEG           that run's surviving epochs
%   epochNumbers  numbered within the run (the k-th kept epoch is the epochNumbers(k)-th sound onset of
%                 that run), exactly as in the old one-file-per-run pipeline
%   runInfo       run number and tag, the recording bookkeeping (rec, including provenance), and the
%                 kept epochs' numbers in the recording's numbering

L = load(filtFile);
EEG = L.EEG; epochNumbers = L.epochNumbers; epochRun = L.epochRun; epochInRun = L.epochInRun; rec = L.rec; clear L
runKept = epochRun(epochNumbers);                     % run of each surviving epoch (current numbering)
for i = 1:numel(rec.runs)
    r   = rec.runs(i);
    rf  = effort_run_files(paths, r);
    sel = find(runKept == r)';                        % surviving epochs of this run, current numbering
    if isempty(sel)
        warning('%s %s: no surviving epochs, no file written.', subjectID, rf.tag);
        continue
    end
    out = struct();
    out.EEG = pop_select(EEG, 'trial', sel);
    out.EEG.setname = sprintf('%s %s sound-onset epochs', subjectID, rf.tag);
    out.epochNumbers = epochInRun(epochNumbers(sel))';   % numbered within the run
    out.runInfo = struct('subjectID', subjectID, 'run', r, 'tag', rf.tag, 'recording', rec, ...
        'nSoundOnsets', rec.nSoundOnsets(i), 'epochNumbersRecording', epochNumbers(sel));
    save(rf.finalpreproc, '-struct', 'out', '-v7.3');
    fprintf('Saved %s %-9s: %d of %d epochs kept -> %s\n', subjectID, rf.tag, numel(sel), rec.nSoundOnsets(i), rf.finalpreproc);
end
end
