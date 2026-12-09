function f = ne_figure(tag)
%NE_FIGURE 创建一个不抢焦点的白底图形窗口（所有研究图统一风格）。
if nargin < 1 || isempty(tag), tag = 'ne'; end
f = figure('Color','w','Name',tag,'NumberTitle','off', ...
           'Position',[60 60 1080 720], 'Visible','on');
end
