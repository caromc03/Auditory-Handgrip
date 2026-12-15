function file = pitch_save_figure(fig, folder, name, opts)
% PITCH_SAVE_FIGURE  Save a figure as <folder>/<name>.png (folder is made if needed); closes the
% figure afterwards when opts.showFigures is false.
if ~exist(folder, 'dir'), mkdir(folder); end
file = fullfile(folder, [name '.png']);
print(fig, file, '-dpng', sprintf('-r%d', opts.dpi));
fprintf('  saved %s\n', file);
if ~opts.showFigures, close(fig); end
end
