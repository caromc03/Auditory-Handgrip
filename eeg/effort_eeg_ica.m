function EEG = effort_eeg_ica(EEG, icaFile, to_interp, hpHz, reuse)
% effort_eeg_ica  ICA for the cleaned dataset, computed once per subject (step 7).
%
%   EEG = effort_eeg_ica(EEG, icaFile, to_interp, hpHz, reuse)
%
%   icaFile    the saved _EEGeyeICA.mat of this recording (may not exist yet)
%   to_interp  the channels interpolated in this pass (reuse is only valid if they are unchanged)
%   hpHz       ICA runs on a copy of the data high-passed at hpHz (1 Hz recommended: ICA separates sources
%              better without slow drift); the unmixing weights are then transferred to EEG, which keeps its
%              0.1 Hz data. 0 = run ICA on the data as they are.
%   reuse      true = if icaFile exists, was made with the same to_interp and the same channels, copy its
%              weights instead of recomputing. Dropping a few more trials barely changes the weights, so
%              re-entering this step after a new round of rejections costs seconds instead of 30-45 min.
%              A new interpolated channel changes the data and does trigger a new ICA.
%
% Only the scalp channels (type 'EEG') go into ICA. pop_runica detects rank deficiency (interpolated
% channels, average reference) and reduces the dimension itself.

eegCh = find(strcmpi({EEG.chanlocs.type}, 'EEG'));

if reuse && exist(icaFile, 'file') == 2
    L = load(icaFile, 'EEG', 'to_interp');
    sameInterp = isfield(L, 'to_interp') && isequal(sort(L.to_interp(:)), sort(to_interp(:)));
    sameChans  = isequal({L.EEG.chanlocs.labels}, {EEG.chanlocs.labels});
    if sameInterp && sameChans && ~isempty(L.EEG.icaweights)
        EEG.icaweights  = L.EEG.icaweights;
        EEG.icasphere   = L.EEG.icasphere;
        EEG.icachansind = L.EEG.icachansind;
        EEG.icawinv     = pinv(EEG.icaweights * EEG.icasphere);
        EEG.icaact      = [];
        EEG = eeg_checkset(EEG);
        fprintf('ICA weights reused from %s (same channels, same to_interp).\n', icaFile);
        return
    end
    fprintf('Existing ICA file cannot be reused (to_interp or channel set changed): running ICA again.\n');
end

if hpHz > 0
    % short zero-phase IIR high-pass on each epoch (edge effect ~0.3 s, irrelevant for ICA); a long FIR
    % would not fit in a 4 s epoch
    [b, a] = butter(2, hpHz / (EEG.srate/2), 'high');
    EEGica = EEG;
    D = double(EEG.data);
    for k = 1:EEG.trials
        D(eegCh,:,k) = filtfilt(b, a, D(eegCh,:,k)')';
    end
    EEGica.data = D; clear D
    EEGica = pop_runica(EEGica, 'icatype', 'runica', 'chanind', eegCh);
    EEG.icaweights  = EEGica.icaweights;
    EEG.icasphere   = EEGica.icasphere;
    EEG.icachansind = EEGica.icachansind;
    EEG.icawinv     = pinv(EEG.icaweights * EEG.icasphere);
    EEG.icaact      = [];
    EEG = eeg_checkset(EEG);
    fprintf('ICA computed on a %g Hz high-passed copy; weights transferred to the 0.1 Hz data.\n', hpHz);
else
    EEG = pop_runica(EEG, 'icatype', 'runica', 'chanind', eegCh);
end
end
