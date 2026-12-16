function opts = pitch_options(opts)
% PITCH_OPTIONS  Fill in the default settings of the pitch behavior scripts.
%
%   opts = pitch_options()          all defaults
%   opts = pitch_options(opts)      keeps the fields you set, fills in the rest
%
%   showFigures       true  = figures open on screen and stay open
%                     false = figures are only saved as PNG and then closed (use for many people)
%   minTrialsRegress  fewest rounds for a line fit (default 5); with fewer the slope is left empty
%   lags              rounds after a shift / stray shown in the bias-after-surprise figure (0:4)
%   dpi               resolution of the saved PNG files (150)
%   groupScatterLimits  [x y] half-widths (semitones) of the panels of the group figure with one
%                     fitted line per person ([8 2]): lines are drawn over each person's own range
%                     of prediction errors, up to x; y grows by itself if a line needs more room
%   averagingReference  dotted mark in the group figure of the prediction updating: what a listener
%                     who averages the notes since the last shift would show on ordinary
%                     changepoint rounds (0.3, from a simulation of the task's note generator);
%                     [] = no mark
if nargin < 1 || isempty(opts), opts = struct(); end
if ~isfield(opts, 'showFigures'),      opts.showFigures = true; end
if ~isfield(opts, 'minTrialsRegress'), opts.minTrialsRegress = 5; end
if ~isfield(opts, 'lags'),             opts.lags = 0:4; end
if ~isfield(opts, 'dpi'),              opts.dpi = 150; end
if ~isfield(opts, 'groupScatterLimits'), opts.groupScatterLimits = [8 2]; end
if ~isfield(opts, 'averagingReference'), opts.averagingReference = 0.3; end
end
