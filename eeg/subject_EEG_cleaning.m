function [to_interp, to_reject, to_ICAreject, found] = subject_EEG_cleaning(cleanKey)
% SUBJECT_EEG_CLEANING  Per-subject cleaning specifications for the auditory effort EEG pipeline.
%
%   cleanKey      subject ID, e.g. 'sub002': one spec per EEG recording, i.e. per continuous file
%                 <id>_all.vhdr (training + session 1 + session 2). A subject recorded one file per
%                 run gets one case per run, keyed '<id>_<run>' (e.g. 'sub001_session1').
%   to_interp     cell array of channel labels to interpolate (spherical)
%   to_reject     epoch numbers to reject. Epochs are numbered over the WHOLE recording in sound-onset
%                 order: training epochs first, then session 1, then session 2. EEG_preprocessing prints
%                 each run's range after epoching, and effort_eeg_rmscheck prints flagged trials already
%                 converted to this numbering. Keep the passes as separate named lists (see the template)
%                 so it stays clear where each number came from.
%   to_ICAreject  ICA component numbers to remove (eye, and heart if identified)
%   found         true if a case exists for cleanKey. EEG_preprocessing errors when it is false unless
%                 firstPass = true, so a typo in a case label cannot silently give zero rejections.
%
% Workflow reminder (EEG_preprocessing steps):
%   5-6  clean + inspect before ICA -> fill to_interp and the first to_reject list, repeat until clean
%   7-8  ICA + components           -> fill to_ICAreject
%   9-10 remove + final check       -> add the final-check list to to_reject, re-run 5, 7 (weights reused), 9

to_interp    = {};
to_reject    = [];
to_ICAreject = [];
found        = true;

switch cleanKey

    % ---- template ----
    % case 'sub00X'
    %     to_interp    = {'P8'};                       % channels to interpolate (check alpha first)
    %     preICA       = [];                           % step 6: muscle / electrode noise / huge artifacts
    %     finalCheck   = [];                           % step 10: flagged on the filtered data
    %     to_reject    = [preICA, finalCheck];
    %     to_ICAreject = [1 2];                        % eye components (and heart if identified)


    case 'sub001'
        to_interp    = {'F5', 'Fp1', 'TP9', 'TP10', 'P8'};
        preICA       = [];
        finalCheck   = [117 309 312 313 314 316 317 343 344 345];
        to_reject    = [preICA, finalCheck];
        to_ICAreject = [1 2 14 17 18 24 25 26 28 32 33]; 
        
    case 'sub002'
        to_interp    = {'TP10' 'AF7','F5','TP9','F7','CP2'};
        preICA       = [];
        finalCheck   = [350 71 78 79 103 104 153 156 349 351];
        to_reject    = [preICA, finalCheck];
        to_ICAreject = [1 2 37];
        
    case 'sub003'
        to_interp    = {'TP9','TP10'};
        preICA       = [];
        finalCheck   = [13 14 15 135 136 213 214 215 224 225 226 231 232 234 306 343 344 354 410 411 416 417 418 429 430 431 440 441 442 443 446 464 466 467 468 469];
        to_reject    = [preICA, finalCheck];
        to_ICAreject = [1 2 27 22 58]; 
        
     case 'sub004'
        to_interp    = {'Pz'};
        preICA       = [136 271];
        finalCheck   = [18 113 131 132 205 284 295 303 331 378];
        to_reject    = [preICA, finalCheck];
        to_ICAreject =  [1 2 19 21 22]; 
        
     case 'sub005' % only one pupil, and no pupil for training... pupil tracking lost changed position for a few trials 
        to_interp    = {'F5','TP10', 'C2'}; 
        preICA       = [24 25 35 38 43 188 261 262];
        finalCheck   = [34 45 159 187 209 307 387 388 389 395  26 27 42 50 263];
        to_reject    = [preICA, finalCheck];
        to_ICAreject = [1 2  7 8 10 11 14 15 18 20 23 25 28 31 41 54]; 
        
    case 'sub006' % only one pupil, and no pupil for training... pupil tracking lost changed position for a few trials 
        to_interp    = {};
        preICA       = [];
        finalCheck   = [];
        to_reject    = [preICA, finalCheck];
        to_ICAreject = []; % no CFA    
        
     case 'sub007'
        to_interp    = {'T8', 'CP3','FC4', 'AF7'};
        preICA    = [3 4 5 6 7 8 9 10 11 12 35 55 92 102 206 239 320 321 356 357 358 359 425 496];
        finalCheck = [105 122 378 56 207 319 360 394];
        to_reject    = [preICA, finalCheck];
        to_ICAreject = [1 2  8 21  4 5 7 12 13 14 15 16 19 20 25 26 27 28]; % rebuilt 2026-12-13 on the final 59-component ICA: eyes | heart | 14 single edge electrodes (muscle or contact)        
    
    otherwise
        found = false;
        warning('subject_EEG_cleaning: no cleaning spec for ''%s''. Returning empty lists (first pass only).', cleanKey);
end
end
