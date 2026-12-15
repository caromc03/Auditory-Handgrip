function st = pitch_style()
% PITCH_STYLE  Colors and sizes shared by the pitch behavior figures (same palette as the
% angle-task figures: changepoint blue, oddball / surprise magenta, normal slate).
st.cp       = [0.20 0.60 0.80];    % changepoint
st.ob       = [0.70 0.20 0.50];    % oddball
st.both     = [0.15 0.15 0.15];    % both styles together
st.normal   = [0.30 0.35 0.45];    % ordinary rounds
st.surprise = [0.85 0.15 0.50];    % shift / stray rounds
st.note     = [0.15 0.15 0.15];    % note played
st.report   = [0.13 0.40 0.67];    % note reproduced
st.pred     = [0.85 0.37 0.01];    % prediction
st.center   = [0.60 0.60 0.60];    % hidden center of the passage
st.grey     = [0.55 0.55 0.55];
st.font     = 14;                  % axis numbers and labels
st.fontTitle = 16;
st.styles     = {'CHANGEPOINT', 'ODDBALL', 'ALL'};          % 'ALL' = both styles together
st.styleNames = {'Changepoint', 'Oddball', 'Both styles'};
st.styleShort = {'CP', 'OB', 'ALL'};
st.styleColors = {st.cp, st.ob, st.both};
st.surpriseNames = {'shift rounds', 'stray rounds', 'shift / stray rounds'};
st.condColors = {[0.25 0.25 0.25], [0.85 0.37 0.01], [0.00 0.50 0.45], [0.45 0.30 0.65]};   % one color per group of people (no limit, 3 tries, ...)
end
