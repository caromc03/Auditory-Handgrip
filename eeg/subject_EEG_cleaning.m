function [to_interp, to_reject, to_ICAreject] = subject_EEG_cleaning(subno)
% SUBJECT_EEG_CLEANING  Per-subject cleaning specifications for the auditory
% effort EEG pipeline.
%
%   to_interp     cell array of channel labels to interpolate (spherical)
%   to_reject     epoch numbers to reject (combine first- AND second-pass here)
%   to_ICAreject  ICA component numbers to remove (blinks / eye movements)
%
% Add a new "case <subno>" block for each subject. Leave any of the three
% empty ({} or []) if there is nothing to reject for that category.
%
% Workflow reminder:
%   1st pass  -> run preprocessing, inspect RMS plots, fill to_interp/to_reject
%   ICA       -> run ICA, inspect components, fill to_ICAreject
%   2nd pass  -> add second-pass epochs to to_reject, re-run through filtering

to_interp    = {};
to_reject    = [];
to_ICAreject = [];

switch subno

    % ---- Caro auditory-effort subjects 
    % case 1
    %     to_interp    = {}; channels noisy and want to interpolate
    %     to_reject    = []; trials to reject keep below 50 
    %     to_ICAreject = [];

    case 'sub001'
        to_interp    = {'AF8', 'Fp2', 'TP10', 'FT10'};
        to_reject    = [6, 18, 105, 160:166, 170:178, 183:192, 195, 197:208, 211:220, 222]; % added second pass 17, 170:174, 195, 222
        to_ICAreject = [1, 2, 3];
    
    otherwise
        warning('subject_EEG_cleaning: no cleaning spec for subject %d. Returning empty (first pass).', subno);
end
end
