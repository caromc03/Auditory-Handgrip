function plot_angle_coverage(paths)
% Visualize how much of the 90-270 deg angle space was sampled.
% Figure 1: true sound angles (blue)
% Figure 2: perceptual reports (green)
% Arc bins are colored light -> dark by visit count.
% Usage: plot_angle_coverage(paths)

handgripMatPath = paths.mergedGripMat;
outDir          = paths.results.behavior;
if ~isfile(handgripMatPath)
    error('Merged grip mat not found: %s\nRun merge_sessions(paths) first.', handgripMatPath);
end
if ~exist(outDir, 'dir'), mkdir(outDir); end

%% Settings
bin_size_deg = 5;   % bin width in degrees — change between 1 and 15

S = load(handgripMatPath);
assert(isfield(S,'data') && isfield(S.data,'trials'), 'Expected merged-task MAT with data.trials');
T  = S.data.trials;

sigma      = NaN;
hazardRate = NaN;
if isfield(S.data,'prefs') && isfield(S.data.prefs,'task')
    if isfield(S.data.prefs.task,'sigma'),      sigma      = S.data.prefs.task.sigma;      end
    if isfield(S.data.prefs.task,'hazardRate'), hazardRate = S.data.prefs.task.hazardRate; end
end

% Keep successful MAIN trials
keep = true(height(T),1);
if ismember('phase', T.Properties.VariableNames)
    keep = keep & strcmpi(cellstr(string(T.phase)), 'MAIN');
end
if ismember('success', T.Properties.VariableNames)
    keep = keep & logical(T.success);
end
if ismember('soundPlayed', T.Properties.VariableNames)
    keep = keep & logical(T.soundPlayed);
end
T = T(keep,:);

true_angles   = double(T.soundAngleDeg);
true_angles   = true_angles(isfinite(true_angles));
report_angles = double(T.perceptualReportDeg);
report_angles = report_angles(isfinite(report_angles));

%% Bins (90-270 internal space)
bin_edges  = 90 : bin_size_deg : 270;
if bin_edges(end) < 270, bin_edges(end+1) = 270; end
nBins      = numel(bin_edges) - 1;

true_counts   = histcounts(true_angles,   bin_edges);
report_counts = histcounts(report_angles, bin_edges);

%% Colors (matching existing palette)
color_true   = [0.3, 0.3, 0.6];   % blue  — true sounds
color_report = [0.1, 0.7, 0.4];   % green — perceptual reports

%% Draw both figures
local_draw(true_counts,   color_true,   bin_edges, nBins, bin_size_deg, ...
    sigma, hazardRate, 'Sound Angle Coverage — True Angles', ...
    fullfile(outDir, 'angle_coverage_true.png'));

local_draw(report_counts, color_report, bin_edges, nBins, bin_size_deg, ...
    sigma, hazardRate, 'Sound Angle Coverage — Perceptual Reports', ...
    fullfile(outDir, 'angle_coverage_reported.png'));

fprintf('\nBin size: %d deg | %d bins\n', bin_size_deg, nBins);
fprintf('True angles    : n=%d | bins hit = %d / %d\n', numel(true_angles),   sum(true_counts>0),   nBins);
fprintf('Reported angles: n=%d | bins hit = %d / %d\n', numel(report_angles), sum(report_counts>0), nBins);
end


%% -----------------------------------------------------------------------
function local_draw(counts, base_color, bin_edges, nBins, bin_size_deg, ...
                    sigma, hazardRate, title_str, out_file)

r_in  = 0.58;
r_out = 1.00;

fig = figure('Position', [100 100 900 620], 'Color', 'w');
ax  = axes('Position', [0.06 0.08 0.78 0.86], 'Color', 'w');
hold(ax, 'on');
axis(ax, 'equal', 'off');

max_count = max(counts);
if max_count == 0, max_count = 1; end

for b = 1:nBins
    % Internal angle 90-270 maps to Cartesian: cart = 270 - internal
    % So bin [bin_edges(b), bin_edges(b+1)] → cart [270-bin_edges(b+1), 270-bin_edges(b)]
    a1 = 270 - bin_edges(b+1);
    a2 = 270 - bin_edges(b);

    intensity  = counts(b) / max_count;
    face_color = (1 - intensity) * [1 1 1] + intensity * base_color;

    theta = linspace(a1, a2, max(4, round((a2-a1)*4)));
    xp = [r_in*cosd(theta),  fliplr(r_out*cosd(theta))];
    yp = [r_in*sind(theta),  fliplr(r_out*sind(theta))];
    patch(ax, xp, yp, face_color, 'EdgeColor', [0.75 0.75 0.75], 'LineWidth', 0.4);
end

% Arc outlines
th = linspace(0, 180, 300);
plot(ax, r_in *cosd(th), r_in *sind(th), 'k-', 'LineWidth', 1.8);
plot(ax, r_out*cosd(th), r_out*sind(th), 'k-', 'LineWidth', 1.8);
plot(ax, [r_in, r_out]*cosd(0),   [r_in, r_out]*sind(0),   'k-', 'LineWidth', 1.8);
plot(ax, [r_in, r_out]*cosd(180), [r_in, r_out]*sind(180), 'k-', 'LineWidth', 1.8);

% Tick marks every 30 deg (internal: 90,120,...,270 → cart: 180,150,...,0)
for internal_deg = 90 : 30 : 270
    cart_deg = 270 - internal_deg;
    display_deg = internal_deg;  % 90 to 270
    xT = [r_out, r_out+0.06] * cosd(cart_deg);
    yT = [r_out, r_out+0.06] * sind(cart_deg);
    plot(ax, xT, yT, 'k-', 'LineWidth', 1.2);
    text(ax, (r_out+0.14)*cosd(cart_deg), (r_out+0.14)*sind(cart_deg), ...
        sprintf('%d°', display_deg), ...
        'HorizontalAlignment', 'center', 'FontSize', 11, 'Color', [0.2 0.2 0.2]);
end

% Front label
text(ax, 0, r_out+0.26, '180°  front', 'HorizontalAlignment', 'center', ...
    'FontSize', 13, 'FontWeight', 'bold');

% Parameter annotation
text(ax, 0, -0.18, sprintf('sigma = %g deg    h = %.2f    n trials = %d    bin = %d deg', ...
    sigma, hazardRate, sum(counts), bin_size_deg), ...
    'HorizontalAlignment', 'center', 'FontSize', 12, 'Color', [0.35 0.35 0.35]);

title(ax, title_str, 'FontSize', 17, 'FontWeight', 'bold');
xlim(ax, [-1.45 1.55]);
ylim(ax, [-0.35 1.35]);

% Colorbar: white → base_color
cb = axes('Position', [0.87 0.18 0.035 0.50]);
n_cb = 64;
cb_img = zeros(n_cb, 1, 3);
for ch = 1:3
    cb_img(:,1,ch) = linspace(1, base_color(ch), n_cb)';
end
image(cb, cb_img);
set(cb, 'XTick', [], 'YDir', 'reverse', ...
    'YTick', [1, n_cb/4, n_cb/2, 3*n_cb/4, n_cb], ...
    'YTickLabel', {'0', num2str(round(max_count*0.25)), num2str(round(max_count*0.50)), num2str(round(max_count*0.75)), num2str(max_count)}, ...
    'FontSize', 11);
ylabel(cb, 'Count', 'FontSize', 12);

saveas(fig, out_file);
fprintf('Saved: %s\n', out_file);
end
