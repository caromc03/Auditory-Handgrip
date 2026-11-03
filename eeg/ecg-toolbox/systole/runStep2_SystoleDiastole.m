function phaseResult = runStep2_SystoleDiastole(ecg, samplingrate, peaks, opts)
% runStep2_SystoleDiastole  Step 2 of the ECG pipeline: cardiac phase.
%
%   phaseResult = runStep2_SystoleDiastole(ecg, samplingrate, peaks, opts)
%
%   Classifies every sample as systole (R-peak -> systole boundary) or
%   diastole (systole boundary -> next R-peak), and computes a continuous
%   cardiac-phase signal in [0, 2*pi).
%
%   The systole boundary is selected by opts.systoleDefinition:
%     'rToTPeak'        — R to T-peak
%     'rToTEnd'         — R to T-end (Trapezium, true end of T-wave)   [default]
%     'rToTEndTangent'  — R to T-end (Tangent / CSE clinical standard)
%     'rToTEndWavelet'  — R to T-inflection (Wavelet / Martinez)
%
%   Inputs
%   ------
%   ecg          numeric vector
%   samplingrate Hz
%   peaks        output of runStep1_DetectPeaks
%   opts         struct with .systoleDefinition and .showPlots
%
%   Output struct (forwarded from computeCardiacPhase)
%   --------------------------------------------------
%   .phase, .isSystole, .cycleSystole_s, .cycleDiastole_s, .cycleSystoleFrac

switch opts.systoleDefinition
    case 'rToTPeak'
        systoleBoundary = peaks.idxTPeak;
    case 'rToTEnd'
        systoleBoundary = peaks.idxTEnd;
    case 'rToTEndTangent'
        systoleBoundary = peaks.idxTEndTangent;
    case 'rToTEndWavelet'
        systoleBoundary = peaks.idxTEndWavelet;
    otherwise
        error('runStep2_SystoleDiastole:InvalidOption', ...
              ['systoleDefinition must be ''rToTPeak'', ''rToTEnd'', ' ...
               '''rToTEndTangent'' or ''rToTEndWavelet'' (got ''%s'').'], ...
              opts.systoleDefinition);
end

phaseResult = computeCardiacPhase(peaks.idxRPeak, systoleBoundary, ...
                                  numel(ecg), samplingrate, ...
                                  opts.showPlots, ecg);

end
