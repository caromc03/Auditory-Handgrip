function convert_grip_mat_to_v7(paths, subjectID)
% CONVERT_GRIP_MAT_TO_V7  One-time re-save of a subject's grip_*.mat files so they load fast.
%
% Problem: the grip files are saved as MATLAB 7.3 (HDF5). Fields such as
% data.effortLog.effortType / .phase / .subblockType are cell arrays of repeated strings, one cell
% per continuous sample (thousands of entries per run). HDF5 stores every cell element as its own
% small object, and MATLAB's v7.3 loader has heavy per-object overhead, so a struct with ~15,000-
% 50,000 of these tiny objects (as in sub001's session1/session2 files) can take minutes to load --
% looking exactly like MATLAB has frozen -- even though e.g. localization_byrun.m only ever reads
% data.trials.
%
% Fix: load each file once (slow, same as today) and re-save with '-v7', MATLAB's classic
% zlib-compressed binary format. '-v7' does not have the HDF5 per-object overhead, so every load
% after this one-time conversion is fast. The original v7.3 file is kept alongside as
% <name>_v73_backup.mat so nothing is lost.
%
% Usage
%   convert_grip_mat_to_v7(paths, 'sub001')

tags = {'training', 'session1', 'session2'};
behaviorDir = fullfile(paths.dataFolder, subjectID, 'behavior');
for t = 1:numel(tags)
    f = fullfile(behaviorDir, sprintf('%s_grip_%s.mat', subjectID, tags{t}));
    if ~isfile(f)
        fprintf('skip (not found): %s\n', f);
        continue;
    end
    d = dir(f);
    fprintf('loading %s (%.0f MB on disk, this is the slow part and only happens once)...\n', f, d.bytes / 1e6);
    tic; S = load(f); t1 = toc; %#ok<NASGU>
    fprintf('  loaded in %.1f s, re-saving as -v7...\n', t1);
    backup = strrep(f, '.mat', '_v73_backup.mat');
    if ~isfile(backup)
        copyfile(f, backup);
    end
    save(f, '-struct', 'S', '-v7');
    fprintf('  done: %s now loads fast (original kept as %s)\n', f, backup);
    clear S
end
end
