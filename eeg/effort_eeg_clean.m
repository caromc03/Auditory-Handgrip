function [EEG, epochNumbers] = effort_eeg_clean(EEG, to_interp, to_reject, cleanKey)
% effort_eeg_clean  Interpolate bad channels, reject bad trials, average-reference (step 5).
%
%   [EEG, epochNumbers] = effort_eeg_clean(EEG, to_interp, to_reject, cleanKey)
%
%   EEG           the raw epoched dataset (_EEGeyerawEpoched.mat)
%   to_interp     channel labels to interpolate (spherical spline from the neighbours)
%   to_reject     trial numbers to drop, counted over the whole recording (training first)
%   cleanKey      only for error messages
%   epochNumbers  current -> original map: epochNumbers(k) is the original number of the k-th kept trial
%
% Order matters: channels are interpolated BEFORE the average reference so a broken channel does not
% pollute every other channel through the average, and the online reference Cz is re-created as a real
% channel by pop_reref ('refloc').

if nargin < 4, cleanKey = ''; end

if sum(~cellfun(@isempty, {EEG.chanlocs.theta})) < 10        % electrode coordinates (pop_interp, topoplots)
    EEG = pop_chanedit(EEG, 'lookup', 'standard-10-5-cap385.elp');
    EEG = eeg_checkset(EEG);
end

if any(to_reject < 1) || any(to_reject > EEG.trials) || any(to_reject ~= round(to_reject))
    error('subject_EEG_cleaning(''%s''): to_reject must be whole numbers in 1..%d (they count over the whole recording, training first).', cleanKey, EEG.trials);
end
epochNumbers = 1:EEG.trials;
epochNumbers(to_reject) = [];

% interpolate bad channels (exact label match)
if ~isempty(to_interp)
    [found, badchans] = ismember(to_interp, {EEG.chanlocs.labels});
    if any(~found)
        error('subject_EEG_cleaning(''%s''): channel(s) not in the montage: %s', cleanKey, strjoin(to_interp(~found), ', '));
    end
    EEG.data = double(EEG.data);
    EEG = pop_interp(EEG, badchans, 'spherical');
end

% reject bad trials
if ~isempty(to_reject)
    binarized = zeros(1, EEG.trials);
    binarized(to_reject) = 1;
    EEG = pop_rejepoch(EEG, binarized, 0);
end

% average reference over the scalp channels (ECG and eye channels excluded), re-creating Cz
excl = find(ismember({EEG.chanlocs.type}, {'ECG', 'EYE'}));
EEG = pop_reref(EEG, [], 'exclude', excl, ...
    'refloc', struct('labels',{'Cz'},'type',{'EEG'},'theta',{0},'radius',{0}, ...
    'X',{0},'Y',{0},'Z',{1},'sph_theta',{0},'sph_phi',{90},'sph_radius',{1}, ...
    'urchan',{find(strcmpi({EEG.chanlocs.labels},'Cz'))},'ref',{''}));
end
