function p = pitch_participant_paths(paths, label)
% PITCH_PARTICIPANT_PATHS  The paths struct for another pitch-pilot participant, made from an
% existing one (quicker than calling effort_auditory_paths again, which re-adds every folder to the
% MATLAB path).
%
%   p = pitch_participant_paths(paths, 'P002')
p = paths;
p.pitch.label       = label;
p.pitch.rawBehavior = fullfile(paths.pitch.pilotData, label, 'behavior');
p.pitch.results     = fullfile(paths.pitch.resultsRoot, label, 'behavior');
end
