
% =======================================================================
% 
% File:         ReadBiopac.m - MATLAB function file
% 
% Author:       Naresh Subramaniam
%               Department of Psychiatry
%               University of Cambridge
% 
% Date created: 25/JUN/2009
%
% Description:  receives Biopac data, assumes SetupBiopac has already 
%               been called to establish connection with MP150.
%               
%               Code below is based on C example provided at:
%               http://www.biopac.com/manuals/bhapi2_support/mpdev_8h.html
%
% Log any changes here:
% 
% =======================================================================


function data = ReadBiopac(numValuesToRead)

numRead = 0;
buffer = zeros(numValuesToRead, 1);
data = zeros(numValuesToRead, 1);
offset = 1;

while (numValuesToRead > 0)
    [retval, buffer, numRead]  = calllib('mpdev', 'receiveMPData', ...
                                        buffer, numValuesToRead, numRead);
    if ~strcmp(retval,'MPSUCCESS')
       fprintf(1,'Failed to receive MP150 data.\n');
       calllib('mpdev', 'disconnectMPDev');
       return
    else
        numValuesToRead = numValuesToRead - numRead;
        data = buffer(offset:offset + numRead - 1);
        offset = offset + numRead;
    end
end

