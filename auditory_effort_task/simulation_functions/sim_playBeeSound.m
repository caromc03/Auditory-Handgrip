function sim_playBeeSound(devices, prefs, sim, dispAngle)
% sim_playBeeSound  Trigger the participant's spatialised stimulus at a bee's
% DISPLAY angle, reusing the task's audio path. Internal angle = display + 180
% (front = 180). No-op if audio is off or unavailable; never throws.
if isempty(devices), return; end
if ~(isfield(sim, 'playSound') && sim.playSound), return; end
internalAngle = round(dispAngle + 180);
try
    mergedTask_playAngleSound(devices, prefs, internalAngle);
catch
    % stay silent on any audio hiccup so the animation never stalls
end
end
