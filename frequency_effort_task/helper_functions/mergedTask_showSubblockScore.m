function mergedTask_showSubblockScore(window, prefs, abortKey, sc, scRun, spec, isLast, isTraining)
% mergedTask_showSubblockScore
% -------------------------------------------------------------------------
% Score + self-paced break screen shown after every subblock (training and main).
%
%   sc      score struct for the subblock that just ended (mergedTask_computeScore: scoreRep = finding the
%           note, scorePred = predicting the next note; the prediction line is shown only when something was predicted)
%   scRun   score struct over all subblocks of this run so far (shown as the run average after
%           the last subblock, when the run had more than one)
%   spec    the schedule entry of the subblock
%   isLast  true after the last subblock of the run
%   isTraining  training run (practice blocks) or main session
%
% Scores are 0..100 with random clicking = 50 and perfect = 100 (see mergedTask_computeScore).
% Between the two main subblocks the screen also carries the break text
% (prefs.instructions.breakText) and waits for SPACE; the abort key still works.
% -------------------------------------------------------------------------

adv = local_get(prefs, {'task', 'advanceKeyName'}, 'SPACE');
showPred   = logical(local_get(prefs, {'points', 'scorePrediction'}, true));
minReadSec = double(local_get(prefs, {'points', 'screenMinReadSec'}, 2));
titleSize  = double(local_get(prefs, {'points', 'titleTextSize'}, 44));
bodySize   = double(local_get(prefs, {'points', 'textSize'}, local_get(prefs, {'instructions', 'textSize'}, 30)));
textFont   = local_get(prefs, {'instructions', 'textFont'}, 'Arial');
breakText  = local_get(prefs, {'instructions', 'breakText'}, 'Take a short break before the next subblock.');
noteColor  = local_get(prefs, {'instructions', 'subtleStatusColor'}, [130 130 130]);
noteSize   = double(local_get(prefs, {'instructions', 'subtleStatusSize'}, 18));

if isTraining
    blockWord = 'Practice block';
else
    blockWord = 'Subblock';
end
titleText = sprintf('%s %d complete!', blockWord, double(spec.effortSubblockIndex));

scoreLines = {sprintf('Finding the note:  %s / 100', local_fmt(sc.scoreRep))};
if showPred && isfinite(sc.nPred) && sc.nPred > 0
    scoreLines{end + 1} = sprintf('Predicting the next note:  %s / 100', local_fmt(sc.scorePred));
end
if isLast && isstruct(scRun) && isfinite(scRun.nRep) && scRun.nRep > sc.nRep
    % More than one subblock in this run: add the run average.
    runLine = sprintf('Session average:  finding the note %s / 100', local_fmt(scRun.scoreRep));
    if showPred && isfinite(scRun.nPred) && scRun.nPred > 0
        runLine = [runLine sprintf(',  predicting %s / 100', local_fmt(scRun.scorePred))];
    end
    scoreLines{end + 1} = '';
    scoreLines{end + 1} = runLine;
end
bodyText = strjoin(scoreLines, '\n');

if isLast
    footerText = sprintf('Press %s to finish.', adv);
elseif isTraining
    footerText = sprintf('Press %s to continue.', adv);
else
    footerText = sprintf('%s\n\nPress %s when you are ready to continue.', breakText, adv);
end

wrapat = max(28, floor(0.82 * window.screenX / (0.55 * bodySize)));

Screen('FillRect', window.onScreen, prefs.bgColor);
Screen('TextStyle', window.onScreen, 0);
Screen('TextFont', window.onScreen, textFont);

Screen('TextSize', window.onScreen, titleSize);
DrawFormattedText(window.onScreen, titleText, 'center', round(0.18 * window.screenY), prefs.txtColor);

Screen('TextSize', window.onScreen, bodySize);
DrawFormattedText(window.onScreen, bodyText, 'center', round(0.38 * window.screenY), prefs.txtColor, wrapat, [], [], 1.6);

Screen('TextSize', window.onScreen, bodySize);
DrawFormattedText(window.onScreen, footerText, 'center', round(0.72 * window.screenY), prefs.txtColor, wrapat, [], [], 1.4);

Screen('Flip', window.onScreen);
mergedTask_waitForSpace(prefs, abortKey, minReadSec);
end


function s = local_fmt(x)
if isfinite(x)
    s = sprintf('%d', round(x));
else
    s = '--';
end
end

function v = local_get(s, path, defaultValue)
% Nested field read with a default, e.g. local_get(prefs, {'points', 'textSize'}, 30).
v = defaultValue;
for i = 1:numel(path)
    if isstruct(s) && isfield(s, path{i}) && ~isempty(s.(path{i}))
        s = s.(path{i});
    else
        return;
    end
end
v = s;
end
