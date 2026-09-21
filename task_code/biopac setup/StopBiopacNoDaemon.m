function StopBiopacNoDaemon()
% Stop, disconnect, and unload the BIOPAC library safely.

libname = 'mpdev';
if ~libisloaded(libname)
    fprintf('BIOPAC library is not loaded. Nothing to stop.\n');
    return;
end

try
    retval = calllib(libname, 'stopAcquisition');
    fprintf('stopAcquisition: %s\n', rc_to_str_local(retval));
catch ME
    fprintf('stopAcquisition warning: %s\n', ME.message);
end

try
    retval = calllib(libname, 'disconnectMPDev');
    fprintf('disconnectMPDev: %s\n', rc_to_str_local(retval));
catch ME
    fprintf('disconnectMPDev warning: %s\n', ME.message);
end

try
    unloadlibrary(libname);
    fprintf('unloadlibrary(%s): success\n', libname);
catch ME
    fprintf('unloadlibrary warning: %s\n', ME.message);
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
