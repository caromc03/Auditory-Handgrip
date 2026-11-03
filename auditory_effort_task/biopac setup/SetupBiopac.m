
% =======================================================================
% 
% File:         SetupBiopac.m - MATLAB function file
% 
% Author:       Naresh Subramaniam
%               Department of Psychiatry
%               University of Cambridge
% 
% Date created: 25/JUN/2009
%
% Description:  connects to Biopac MP150 hardware using the vendor
%               supplied dll mpdev.dll.
%               Requires mpdev.dll and mpdev.h to be in a directory
%               where Matlab could find them.
%               
%               Code below is based on C example provided at:
%               http://www.biopac.com/manuals/bhapi2_support/mpdev_8h.html
%
% Log any changes here:
% 
% =======================================================================


function SetupBiopac(channel, sampleRate)
%sampleRate = 10   2 , 50HZ? 
% channel=1 
% Biopac library info. 
libname = 'mpdev';
headerfile = 'mpdev.h';
mptype = 'MP150';       % Biopac machine type: MP35, MP100 or MP150
mpmethod = 'MPUDP';     % data transfer protocol: MPUSB or MPUDP
sn = 'auto';

% unload if already in use.
if libisloaded(libname)
    calllib(libname, 'disconnectMPDev');
    unloadlibrary(libname);
end

% load lib and display available functions.
loadlibrary(libname, headerfile);
fprintf(1,'\nBiopac library loaded sucessfully\n');
fprintf(1,'\navailable functions:\n');
libfunctions(libname, '-full');

% setup biopac acquisition.
try
    % connect to Biopac.
    fprintf(1,'connecting to biopac...\n');
    retval = calllib(libname, 'connectMPDev', mptype, mpmethod, sn);
    Status(retval, 'Connecting to biopac: checking network settings');
    
    % set sample rate.
    try
        retval = calllib(libname, 'setSampleRate', sampleRate);
%     catch me
%    %     keyboard
    end
    Status(retval, 'Setting Sample Rate');
    
    channel_list = zeros(1, 16, 'int32');
    channel_list(channel) = 1;
    retval = calllib(libname, 'setAcqChannels', channel_list);
    Status(retval, 'Setting up Acquisition Channels: make sure gripp force is set to Channel 1');
    
catch ex
    HandlerBiopacError('');
    % rethrow actual systerm error
    rethrow(ex);
end

% end function


function Status(val, msg)

    if ~strcmp(val,'MPSUCCESS')
        HandlerBiopacError([msg ': FAILED\n']);
        return
    else
        fprintf(1, [msg ': SUCCESS\n']);        
    end

% end function


function HandlerBiopacError(msg)

libname = 'mpdev';
fprintf(1, msg);
if libisloaded(libname)
    calllib(libname, 'disconnectMPDev');
    unloadlibrary(libname);
end

% end function


