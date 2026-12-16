function st = pitch_style()
% PITCH_STYLE  Colors, marker shapes and sizes shared by the pitch behavior figures. Change a color
% here and every figure (single participants and group) follows.
% Dark, matte tones (chosen 2026-12-14): changepoint deep blue, oddball deep berry, ordinary rounds
% grey. Changepoint and oddball also differ in marker shape (circle, square), so they can be told
% apart without color.
st.cp       = [0.173 0.357 0.494];   % changepoint                      #2C5B7E
st.ob       = [0.486 0.180 0.341];   % oddball                          #7C2E57
st.both     = [0.15 0.15 0.15];      % both styles together
st.normal   = [0.52 0.52 0.52];      % ordinary rounds
st.surprise = [0.55 0.24 0.18];      % shift / stray rounds where the style is not told apart  #8C3D2E
st.note     = [0.15 0.15 0.15];      % note played
st.report   = [0.20 0.42 0.42];      % note reproduced                  #336B6B
st.pred     = [0.34 0.42 0.20];      % prediction                       #576B33
st.center   = [0.60 0.60 0.60];      % hidden center of the passage
st.grey     = [0.55 0.55 0.55];
st.final    = [0.15 0.15 0.15];      % final answer
st.firstKey = [0.60 0.40 0.12];      % first key played                 #99661F
st.font     = 14;                    % axis numbers and labels
st.fontTitle = 16;
st.styles     = {'CHANGEPOINT', 'ODDBALL', 'ALL'};          % 'ALL' = both styles together
st.styleNames = {'Changepoint', 'Oddball', 'Both styles'};
st.styleShort = {'CP', 'OB', 'ALL'};
st.styleColors = {st.cp, st.ob, st.both};
st.styleMarkers = {'o', 's', 'd'};                           % circle, square, diamond
st.surpriseNames = {'shift rounds', 'stray rounds', 'shift / stray rounds'};
st.surpriseColors = {st.cp, st.ob, st.surprise};             % shift / stray rounds in a changepoint, oddball, both-styles panel
st.condColors = {[0.25 0.25 0.25], [0.60 0.40 0.12], [0.20 0.42 0.42], [0.40 0.30 0.50]};   % spare: one color per group of people
end
