function plotEcgPeaks(idxTPeak, ecg)
% plotEcgPeaks  Visualise detected T-peaks overlaid on the ECG signal.
%
%   plotEcgPeaks(idxTPeak, ecg)
%
%   Produces two figures:
%     Figure 1: full ECG with T-peaks marked.
%     Figure 2: ECG split into five equally-sized segments.

figure,
plot(ecg)
hold on,
plot(idxTPeak, ecg(idxTPeak), 'ro')
title('ECG with detected T-peaks')

idxstop  = round(length(ecg) / 5);
idxstop2 = idxstop * 2;
idxstop3 = idxstop * 3;
idxstop4 = idxstop * 4;
idxstop5 = length(ecg);

figure,
subplot(3,2,1)
plot(ecg(1:idxstop))
iT = idxTPeak(idxTPeak < idxstop);
hold on, plot(iT, ecg(iT), 'ro')
title('Segment 1')

subplot(3,2,2)
plot(ecg(idxstop+1:idxstop2))
iT = idxTPeak(idxTPeak >= idxstop & idxTPeak < idxstop2);
hold on, plot(iT - idxstop, ecg(iT), 'ro')
title('Segment 2')

subplot(3,2,3)
plot(ecg(idxstop2+1:idxstop3))
iT = idxTPeak(idxTPeak >= idxstop2 & idxTPeak < idxstop3);
hold on, plot(iT - idxstop2, ecg(iT), 'ro')
title('Segment 3')

subplot(3,2,4)
plot(ecg(idxstop3+1:idxstop4))
iT = idxTPeak(idxTPeak >= idxstop3 & idxTPeak < idxstop4);
hold on, plot(iT - idxstop3, ecg(iT), 'ro')
title('Segment 4')

subplot(3,2,5)
plot(ecg(idxstop4+1:idxstop5))
iT = idxTPeak(idxTPeak >= idxstop4 & idxTPeak < idxstop5);
hold on, plot(iT - idxstop4, ecg(iT), 'ro')
title('Segment 5')

end