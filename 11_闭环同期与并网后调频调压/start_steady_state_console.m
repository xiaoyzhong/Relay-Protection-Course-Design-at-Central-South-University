function start_steady_state_console()
%START_STEADY_STATE_CONSOLE 只打开"稳态调频调压"交互面板的独立入口。
%
%   如果同时要看同期过程和并网后稳态控制，请使用：
%     start_closed_loop_sync_demo      （动态试验台）
%     interactive_sync_console         （实时操作台，含"稳态调频调压"标签页）
%
%   本函数提供一个只含稳态面板的轻量窗口，便于课堂单独演示调频调压。
p = closed_loop_sync_parameters();
fig = uifigure('Name','稳态调频调压交互台','Position',[60 60 1500 880], ...
    'Color',[.97 .98 1]);
g = uigridlayout(fig,[2 1]);
g.RowHeight = {64,'1x'};
g.Padding = [4 4 4 4];

head = uipanel(g,'BackgroundColor',[.06 .20 .34],'BorderType','none');
hg = uigridlayout(head,[1 2]);
hg.ColumnWidth = {'1x',430};
uilabel(hg,'Text','并网后稳态调频调压交互台','FontSize',22,'FontWeight','bold', ...
    'FontColor','white');
uilabel(hg,'Text','拖动给定值 → 立即解出新稳态工作点（解析解，无积分误差）', ...
    'FontSize',13,'FontColor',[.78 .86 .95],'HorizontalAlignment','right');

body = uipanel(g,'BackgroundColor',[.97 .98 1],'BorderType','none');
steady_state_panel(body,fig);

% 便于脚本化验收：把状态挂到图窗
fig.UserData = struct('role','steady_state_console','params',p);
end
