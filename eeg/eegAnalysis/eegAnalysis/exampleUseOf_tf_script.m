% Create some fake data:


addpath(genpath( '/Users/mattnassar/Dropbox/sharedMatlabUtilities/eegAnalysis'))

% Dims = 1 = channels, 2 = time within trial, 3 = trial
nTrials=10
EEG.srate=1000;
EEG.times=0:(1/EEG.sRate):10;


signal=sin(EEG.times.*10);
window=zeros(size(EEG.times));
window(4000:6000)=1;

timedSignal=signal.*window;


EEG.data= repmat(timedSignal, [1, 1, nTrials])    %
EEG.data(1,:,end+1)=zeros(1,length(EEG.times.*10))



% minTime   -- minimum time of frequency window (careful of edges)
% maxTime   -- maximum time of frequency window (careful of edges)
% sites     -- list of channels that you want in the analysis
% numcycles -- number of cycles (Jim's code used 4)
% num_freqs -- number of frequencies
% baseTime  -- [minBase maxBase] -- time to use as baseline
% doBaseline-- remove baseline power from each trial. Don't do this. 
% low       -- lowest frequency you want to look at
% high      -- highest frequency you want to look at


params.minTime   = 2;
params.maxTime   = 8;
params.sites     = 1; 
params.numcycles = 5;
params.num_freqs = 15;
params.baseTime  =[2, 3]; 
params.doBaseline=false;
params.low       = 1;
params.high      = 50; 


TF=TF_Script(EEG, params)

% Plot baseline power for each trial and frequency
imagesc(1:nTrials, log(TF.freqs), TF.baselinePower)
ylabel('log Frequency')
xlabel('Trial')
colorbar
title('Power')


% lets look at how phase and power change over time within a trial:
permTrialPhase=permute(TF.trialPhaseMap, [3, 1, 2]);
meanTrialPhase=squeeze(circ_mean(permTrialPhase));
imagesc( EEG.times, log(TF.freqs), meanTrialPhase)
ylabel('log Frequency')
xlabel('time within Trial')
colorbar
title('Phase')


% look at mean power across trials
avPower=mean(TF.trialPowerMap, 3) % take mean power across trials
imagesc(1:nTrials, log(TF.freqs),avPower)
ylabel('log Frequency')
xlabel('Time')
colorbar
title('Power')




