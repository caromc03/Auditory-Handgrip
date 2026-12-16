function pitch_print_summary(S)
% PITCH_PRINT_SUMMARY  Print one participant's main numbers in the Command Window.
%   pitch_print_summary(S)        S from pitch_participant_summary
fprintf('\n---- %s: %s version, %s ----\n', S.label, S.source, S.condition);
if S.nPractice > 0
    fprintf('Practice (printed only, not in the figures): %d rounds, mean error size %.2f semitones (block 1: %.2f, block 2: %.2f)\n', ...
        S.nPractice, S.practiceAbsErr, S.practiceAbsErrBlock1, S.practiceAbsErrBlock2);
else
    fprintf('Practice: no practice rounds in the files.\n');
end
if S.nMain == 0
    fprintf('Main sessions: no rounds in the files.\n');
    return;
end
tags = {'CP', 'OB', 'ALL'}; names = {'Changepoint', 'Oddball', 'Both styles'};
fprintf('Main sessions (errors in semitones; answer minus true note):\n');
fprintf('  %-12s %7s %10s %8s %10s %12s %12s %10s\n', '', 'rounds', 'err size', 'exact %', 'within 2', '1st key err', 'pred err', 'pred n');
for s = 1:3
    t = tags{s};
    fprintf('  %-12s %7d %10.2f %8.1f %9.1f%% %12.2f %12.2f %10d\n', names{s}, S.(['n_' t]), S.(['absErr_' t]), ...
        S.(['pctExact_' t]), S.(['pctWithin2_' t]), S.(['firstKeyAbsErr_' t]), S.(['predAbsErr_' t]), S.(['nPred_' t]));
end
fprintf('Pull of the answer toward the prediction (slope; 0 = none, 1 = answer on the prediction) [95%% interval]:\n');
kinds = {'normal', 'surprise'}; knames = {'ordinary rounds', 'shift / stray rounds'};
for s = 1:3
    t = tags{s};
    for k = 1:2
        a = sprintf('biasFinal_%s_%s', t, kinds{k}); b = sprintf('biasFirst_%s_%s', t, kinds{k});
        fprintf('  %-12s %-21s final answer %6.3f [%6.3f, %6.3f] | first key %6.3f [%6.3f, %6.3f] | n = %d\n', names{s}, knames{k}, ...
            S.(a), S.([a '_lo']), S.([a '_hi']), S.(b), S.([b '_lo']), S.([b '_hi']), S.([a '_n']));
    end
end
fprintf('The same pull with the note''s position on the keyboard in the fit (a check: if it stays close to the plain slope, the pull is not just answers that are off for another reason):\n');
for s = 1:3
    t = tags{s};
    for k = 1:2
        a = sprintf('biasFinalPos_%s_%s', t, kinds{k}); b = sprintf('biasFirstPos_%s_%s', t, kinds{k});
        fprintf('  %-12s %-21s final answer %6.3f [%6.3f, %6.3f] | first key %6.3f [%6.3f, %6.3f] | n = %d\n', names{s}, knames{k}, ...
            S.(a), S.([a '_lo']), S.([a '_hi']), S.(b), S.([b '_lo']), S.([b '_hi']), S.([a '_n']));
    end
end
fprintf('How far the prediction moved toward the new note (slope; 0 = not at all, 1 = all the way):\n');
for s = 1:3
    t = tags{s};
    a = sprintf('learn_%s_normal', t); b = sprintf('learn_%s_surprise', t);
    fprintf('  %-12s ordinary rounds %6.2f [%5.2f, %5.2f] (n = %d) | shift / stray rounds %6.2f [%5.2f, %5.2f] (n = %d)\n', names{s}, ...
        S.(a), S.([a '_lo']), S.([a '_hi']), S.([a '_n']), S.(b), S.([b '_lo']), S.([b '_hi']), S.([b '_n']));
end
fprintf('Keys played per answer (median): %g | time to answer (median): %.1f s\n', S.medKeysReport, S.medReportRT);
end
