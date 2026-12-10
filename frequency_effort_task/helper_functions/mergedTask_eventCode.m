function code = mergedTask_eventCode(prefs, eventName, effortType, subblockType)
% mergedTask_eventCode
% Keeps all shared trigger values in the 1..255 range.
%
% Combo events (cue/threshold/sound/click) always use the fixed
% effort x auditory-model identity, regardless of task order.
% Main block start/end use the auditory main-block identity in this version.

if nargin < 3 || isempty(effortType)
    effortType = 'LOW_EFFORT';
end
if nargin < 4 || isempty(subblockType)
    subblockType = 'RANDOM';
end

effortIdx = find(strcmpi(effortType, prefs.canonicalEffortTypes), 1);
subIdx    = find(strcmpi(subblockType, prefs.canonicalSubblockTypes), 1);
if isempty(effortIdx), effortIdx = 1; end
if isempty(subIdx),    subIdx = 1; end
comboIdx = (effortIdx - 1) * numel(prefs.canonicalSubblockTypes) + subIdx; % 1..6

switch upper(eventName)
    case {'MAIN_BLOCK_START','EFFORT_BLOCK_START'}
        code = 10 + subIdx;
    case {'MAIN_BLOCK_END','EFFORT_BLOCK_END'}
        code = 20 + subIdx;
    case 'SUBBLOCK_START'
        code = 30 + comboIdx;
    case 'SUBBLOCK_END'
        code = 40 + comboIdx;
    case 'EFFORT_CUE'
        code = 50 + comboIdx;
    case 'THRESHOLD_CROSS'
        code = 60 + comboIdx;
    case 'SOUND_ONSET'
        code = 70 + comboIdx;
    case 'LOCALIZATION_CLICK'
        code = 80 + comboIdx;
    case 'PREDICTION_CLICK'
        code = 90 + comboIdx;
    case 'LOCALIZATION_ONSET'
        code = 110 + comboIdx;
    case 'PREDICTION_ONSET'
        code = 120 + comboIdx;
    case 'TRAINING_START'
        code = 100;
    case 'TRAINING_END'
        code = 101;
    otherwise
        code = NaN;
end
end
