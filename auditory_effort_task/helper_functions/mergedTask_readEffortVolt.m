function v = mergedTask_readEffortVolt(prefs)
% mergedTask_readEffortVolt
persistent buf

if isempty(buf)
    buf = libpointer('doublePtr', zeros(prefs.biopacNumAnalogChannels, 1));
end

if ~libisloaded(prefs.biopacLib)
    error('BIOPAC library %s is not loaded.', prefs.biopacLib);
end

rc = calllib(prefs.biopacLib, 'getMostRecentSample', buf);
if ~local_ok_rc(rc)
    WaitSecs(0.002);
    rc = calllib(prefs.biopacLib, 'getMostRecentSample', buf);
    if ~local_ok_rc(rc)
        error('getMostRecentSample failed with code/status: %s', local_rc_to_str(rc));
    end
end

data = buf.Value;
if numel(data) < prefs.biopacInputChannel
    error('BIOPAC returned fewer channels than expected.');
end

v = double(data(prefs.biopacInputChannel));
if ~isfinite(v) || abs(v) > 10
    fprintf('[BIOPAC warning] suspicious value %.6f V replaced with 0\n', v);
    v = 0;
end
end

function tf = local_ok_rc(rc)
if isnumeric(rc)
    tf = any(rc == [0 1 6]);
elseif ischar(rc)
    tf = any(strcmpi(rc, {'MPSUCCESS', 'MPREADY'}));
elseif isstring(rc)
    tf = any(strcmpi(char(rc), {'MPSUCCESS', 'MPREADY'}));
else
    tf = false;
end
end

function s = local_rc_to_str(rc)
if isnumeric(rc)
    s = num2str(rc);
elseif isstring(rc)
    s = char(rc);
elseif ischar(rc)
    s = rc;
else
    s = '<unknown>';
end
end
