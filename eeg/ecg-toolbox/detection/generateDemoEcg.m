function data = generateDemoEcg(sampleIndex)
% generateDemoEcg  Create a synthetic ECG signal for demo and testing.
%
%   data = generateDemoEcg(sampleIndex)
%
%   sampleIndex  1 (default) or 2 — two different heart rates / noise levels.
%
%   Returns a struct with fields .ecg, .samplingrate, .time.

if nargin < 1
    sampleIndex = 1;
end

samplingrate    = 500;
durationSeconds = 30;
time = 0 : 1/samplingrate : (durationSeconds - 1/samplingrate);
ecg  = 0.03 * sin(2*pi*0.33*time) + 0.01 * sin(2*pi*0.07*time);

switch sampleIndex
    case 1
        beatInterval = 0.80;  tOffset = 0.26;
        noiseScale   = 0.015; rAmplitude = 1.0; tAmplitude = 0.35;
    otherwise
        beatInterval = 1.05;  tOffset = 0.28;
        noiseScale   = 0.02;  rAmplitude = 0.9; tAmplitude = 0.28;
end

beatTimes = 1 : beatInterval : (durationSeconds - 1);
for iBeat = 1:numel(beatTimes)
    rCenter = beatTimes(iBeat);
    tCenter = rCenter + tOffset;
    ecg = ecg + rAmplitude * exp(-((time - rCenter) / 0.012).^2);
    ecg = ecg + tAmplitude * exp(-((time - tCenter) / 0.045).^2);
end

rng(100 + sampleIndex);
ecg = ecg + noiseScale * randn(size(ecg));

data = struct('ecg', ecg, 'samplingrate', samplingrate, 'time', time);

end