% Master for sound calibration pre-session 

%% HRTF calibration, pre-session 
whichComp = 1;      % 1 = Mac (test), 2 = lab Windows computer
id = 'sub001';

if whichComp == 1 
audiodevreset;
addpath(genpath('/Users/caro/Brown Dropbox/Caroline Mclaughlin/Caro_tasks/handgrip_pupil_integrated/auditory_effort_task'))
end

if whichComp == 2 
addpath(genpath('C:\Users\mattLab\Documents\CarolinePupil\auditory_effort_task'))
end

%%
result = hrtfCalibration(id, whichComp); 

% absErr: average size of the error, ignoring direction in degrees
% bias: average signed error. Negative = the clicks were to the left of the true position. 
% scatter: spread of the errors around that bias (SD, degrees), is the bias constant or varies 
% slope: fit a line through clicked vs true angle. 1.0 = move by same degrees; < 1 = the clicks are slightly squeezed toward the middle;  above 1 = spread out.


%% left-to-right check with the assigned HRTF
playCalibratedHRTF(id, whichComp);

%% Manual override (skips the calibration for this participant)
% assignHRTF(id, 'P0012', whichComp) 
% simulate to test paths: hrtfCalibration('sub999', 1, 'simulate', true)
%% All assignments so far
assignHRTF('list', whichComp)