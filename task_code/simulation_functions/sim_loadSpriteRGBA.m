function rgba = sim_loadSpriteRGBA(fname, keyThresh)
% sim_loadSpriteRGBA  Load a themed sprite as an RGBA matrix for MakeTexture.
% Standalone copy of run_auditoryTask's local_load_sprite_rgba so the explainer
% does not depend on that file's private helpers. Themed PNGs (bee/picnic/hive)
% have baked-in BLACK backgrounds and no alpha, so near-black pixels are
% colour-keyed to transparent (soft edge). Pure MATLAB -> identical on Mac/Windows.
if nargin < 2 || isempty(keyThresh), keyThresh = 40; end
[img, map, alphaIn] = imread(fname);
if ~isempty(map)
    img = uint8(ind2rgb(img, map) * 255);          % indexed/palette -> RGB
    alphaIn = [];
end
if islogical(img)
    img = uint8(img) * 255;
elseif isa(img, 'uint16')
    img = uint8(double(img) / 65535 * 255);
elseif ~isa(img, 'uint8')
    m = max(img(:));
    if isempty(m) || double(m) <= 1
        img = uint8(double(img) * 255);
    else
        img = uint8(double(img) / double(m) * 255);
    end
end
if size(img, 3) == 1
    img = repmat(img, [1 1 3]);
end
img = img(:, :, 1:3);
if ~isempty(alphaIn)
    A = alphaIn;
else
    maxC  = double(max(img, [], 3));
    loThr = 0.2 * keyThresh;
    hiThr = max(loThr + 1, keyThresh);
    A = uint8(min(255, max(0, (maxC - loThr) ./ (hiThr - loThr) .* 255)));
end
% Crop fully-transparent margins so the artwork fills its destination rect.
rows = find(any(A > 0, 2));
cols = find(any(A > 0, 1));
if ~isempty(rows) && ~isempty(cols)
    img = img(rows(1):rows(end), cols(1):cols(end), :);
    A   = A(rows(1):rows(end), cols(1):cols(end));
end
rgba = cat(3, img, A);
end
