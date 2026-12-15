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
if nargin < 1 || isempty(opts), opts = struct(); end
if ~isfield(opts, 'showFigures'),      opts.showFigures = true; end
if ~isfield(opts, 'minTrialsRegress'), opts.minTrialsRegress = 5; end
if ~isfield(opts, 'lags'),             opts.lags = 0:4; end
if ~isfield(opts, 'dpi'),              opts.dpi = 150; end
end
