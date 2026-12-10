function k = sim_keyOf(prefs, semi)
% sim_keyOf  Index of the key nearest to a semitone coordinate (1..nKeys).
[~, k] = min(abs(prefs.pitch.keysSemi(:) - semi));
end
