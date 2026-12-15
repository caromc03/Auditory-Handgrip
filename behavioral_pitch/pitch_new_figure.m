function fig = pitch_new_figure(widthPx, heightPx, opts)
% PITCH_NEW_FIGURE  White figure of a fixed size. The saved PNG always has the same size and text
% proportions, whatever the size of the screen (the paper size is set here, 100 pixels = 1 inch).
vis = 'on';
if ~opts.showFigures, vis = 'off'; end
fig = figure('Color', 'w', 'Visible', vis, 'Position', [40 40 widthPx heightPx]);
set(fig, 'PaperUnits', 'inches', 'PaperPositionMode', 'manual', ...
    'PaperSize', [widthPx heightPx] / 100, 'PaperPosition', [0 0 widthPx heightPx] / 100);
end
