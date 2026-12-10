function tOnset = sim_playNote(devices, prefs, sim, semi, whenTime)
% sim_playNote  Play the key nearest to `semi` (semitones) through the task's tone bank, as the
% partner's note. With whenTime the start is scheduled (the caller flips the lit key for the same
% moment). No-op, returning NaN, if audio is off or unavailable; never throws.
if nargin < 5, whenTime = []; end
tOnset = NaN;
if isempty(devices) || ~isstruct(devices) || ~isfield(devices, 'pah') || isempty(devices.pah), return; end
if ~(isfield(sim, 'playSound') && sim.playSound), return; end
try
    tOnset = mergedTask_playKeySound(devices, prefs, sim_keyOf(prefs, semi), 'note', whenTime);
catch
    % stay silent on any audio hiccup so the animation never stalls
end
end
