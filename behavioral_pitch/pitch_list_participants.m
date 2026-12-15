function list = pitch_list_participants(paths)
% PITCH_LIST_PARTICIPANTS  Participants of the pitch pilot = the folders in paths.pitch.pilotData
% (data/pitch_pilot/P001, P002, ...) that have a behavior folder. If paths.pitch.allParticipants is
% not empty, that list is used instead.
%
%   list = pitch_list_participants(paths)        cell array of labels, sorted

if isfield(paths.pitch, 'allParticipants') && ~isempty(paths.pitch.allParticipants)
    list = paths.pitch.allParticipants(:)';
    return;
end
root = paths.pitch.pilotData;
if ~exist(root, 'dir')
    error('pitch_list_participants: pilot data folder not found: %s', root);
end
d = dir(root);
list = {};
for i = 1:numel(d)
    nm = d(i).name;
    if ~d(i).isdir || nm(1) == '.' || strcmpi(nm, 'group'), continue; end
    if exist(fullfile(root, nm, 'behavior'), 'dir')
        list{end + 1} = nm; %#ok<AGROW>
    end
end
list = sort(list);
end
