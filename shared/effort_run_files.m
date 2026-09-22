function f = effort_run_files(paths, s)
% effort_run_files  Files of one task run, by run number.
%
%   f = effort_run_files(paths, s)     s = 0 (training run), 1 or 2 (main sessions)
%
% The task writes one set of files per run (sessionNum 0, 1, 2 in master_script). The per-session
% scripts (eyecleaning_handgrip, check_trigger_alignment, check_sampling_rates) take the run number
% and get all their file names from here, so s = 0 works the same way as s = 1 or 2.
%
% Fields: sessionNum, tag ('training' / 'session1' / 'session2'), gripMat, eyeAsc, eegRaw,
%         pupilCsvRaw, pupilCsvClean, pupilMatClean, triggerAlignMat, finalpreproc

if ~isnumeric(s) || ~isscalar(s) || ~ismember(s, [0 1 2])
    error('effort_run_files: s must be 0 (training run), 1 or 2 (main sessions). Got: %s', mat2str(s));
end

f = struct();
f.sessionNum = s;
if s == 0
    f.tag             = 'training';
    f.gripMat         = paths.training.gripMat;
    f.eyeAsc          = paths.training.eyeAsc;
    f.eegRaw          = local_field(paths.training, 'eegRaw');
    f.pupilCsvRaw     = paths.training.pupilCsvRaw;
    f.pupilCsvClean   = paths.training.pupilCsvClean;
    f.pupilMatClean   = paths.training.pupilMatClean;
    f.triggerAlignMat = paths.training.triggerAlignMat;
    f.finalpreproc    = paths.training.finalpreproc;
else
    f.tag             = sprintf('session%d', s);
    f.gripMat         = paths.gripMat{s};
    f.eyeAsc          = paths.eyeAsc{s};
    f.eegRaw          = local_cell(local_field(paths, 'eegRaw'), s);
    f.pupilCsvRaw     = paths.pupilCsvRaw{s};
    f.pupilCsvClean   = paths.pupilCsvClean{s};
    f.pupilMatClean   = paths.pupilMatClean{s};
    f.triggerAlignMat = paths.triggerAlignMat{s};
    f.finalpreproc    = paths.finalpreprocSession{s};
end
end

function v = local_field(st, name)
if isstruct(st) && isfield(st, name), v = st.(name); else, v = ''; end
end

function v = local_cell(c, s)
if iscell(c) && numel(c) >= s, v = c{s}; else, v = ''; end
end
