function x = sim_semiX(layout, prefs, semi)
% sim_semiX  Horizontal pixel position of a semitone coordinate on the keyboard (linear between key
% centres, extrapolated beyond the ends), so dots, pointer, curve and arrows line up with the keys.
x = interp1(prefs.pitch.keysSemi(:), layout.keyCenterX(:), semi, 'linear', 'extrap');
end
