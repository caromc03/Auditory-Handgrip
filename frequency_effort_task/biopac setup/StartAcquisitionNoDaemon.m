function StartAcquisitionNoDaemon()
% Start BIOPAC acquisition WITHOUT the acquisition daemon.
% Use this when the task reads with getMostRecentSample().

libname = 'mpdev';
if ~libisloaded(libname)
    error('BIOPAC library not loaded. Run SetupBiopac(channel, sampleRateMs) first.');
end

retval = calllib(libname, 'startAcquisition');
if ~ok_rc_local(retval)
    error('startAcquisition failed: %s', rc_to_str_local(retval));
end

fprintf('BIOPAC acquisition started WITHOUT daemon.\n');
fprintf('Do NOT call startMPAcqDaemon() when your task uses getMostRecentSample().\n');
end

function tf = ok_rc_local(rc)
if isnumeric(rc)
    tf = any(rc == [0 1 6]);
elseif isstring(rc)
    tf = any(strcmpi(char(rc), {'MPSUCCESS', 'MPREADY'}));
elseif ischar(rc)
    tf = any(strcmpi(rc, {'MPSUCCESS', 'MPREADY'}));
else
    tf = false;
end
end

function s = rc_to_str_local(rc)
if ischar(rc)
    s = rc;
elseif isstring(rc)
    s = char(rc);
elseif isnumeric(rc)
    s = num2str(rc);
else
    s = '<unknown>';
end
end
