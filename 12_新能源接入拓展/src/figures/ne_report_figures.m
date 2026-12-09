function out = ne_report_figures()
%NE_REPORT_FIGURES 生成报告用插图（深入浅出版）。
%   产出到 results/10_报告插图/：
%     fig_concept.png        新能源并网等效原理（受控电流源 + 外环控制）
%     fig_droop_pf.png       一次调频：调差特性与下垂方向
%     fig_qv_instab.png      Q–V 下垂的失稳机制（三档对照）
%     fig_tradeoff.png       有功注入 vs 电压抬升的耦合
%   全部数据来自本工程既有结果，不重新仿真（快）。

p = ne_parameters();
outDir = ne_results_dir('10_报告插图');
files = {};

%% 概念图：受控电流源等效 + 外环
f = figure('Color','w','Position',[60 60 1000 460]); ax = axes(f);
hold(ax,'on'); axis(ax,'off'); xlim(ax,[0 10]); ylim(ax,[0 5]);
% 电网
rectangle(ax,'Position',[8.1 1.6 1.6 1.8],'Curvature',0.1,'FaceColor',[.88 .93 1], ...
    'EdgeColor',[.1 .35 .7],'LineWidth',1.6);
text(ax,8.9,2.5,'电网','HorizontalAlignment','center','FontWeight','bold');
% IBR
rectangle(ax,'Position',[2.2 1.6 2.0 1.8],'Curvature',0.1,'FaceColor',[.95 .97 1], ...
    'EdgeColor',[.75 .35 .1],'LineWidth',1.6);
text(ax,3.2,2.9,'逆变型电源 IBR','HorizontalAlignment','center','FontWeight','bold','FontSize',11);
text(ax,3.2,2.35,'(光伏 / 风电)','HorizontalAlignment','center','FontSize',9,'Color',[.3 .3 .3]);
% 受控电流源
plot(ax,[4.2 5.4],[2.5 2.5],'k-','LineWidth',1.6);
circle(ax,5.9,2.5,0.36);
text(ax,5.9,2.5,'~','HorizontalAlignment','center','FontSize',15);
plot(ax,[6.26 8.1],[2.5 2.5],'k-','LineWidth',1.6);
text(ax,6.8,2.95,'受控电流源','HorizontalAlignment','center','FontSize',10,'Color',[.1 .35 .7]);
% 控制框
rectangle(ax,'Position',[3.0 0.25 4.4 0.95],'Curvature',0.15,'FaceColor',[1 .98 .9], ...
    'EdgeColor',[.55 .45 .1],'LineWidth',1.2);
text(ax,5.2,0.95,'外环控制','HorizontalAlignment','center','FontWeight','bold','FontSize',10);
text(ax,5.2,0.55,'P = P_{ref} - \Deltaf / R_f        Q = Q_{ref} - \DeltaV / R_v', ...
    'HorizontalAlignment','center','FontSize',10);
plot(ax,[5.2 5.2],[1.2 2.14],'k--','LineWidth',1.2);
text(ax,0.35,2.5,{'为什么用','受控电流源？'},'HorizontalAlignment','left', ...
    'FontWeight','bold','FontSize',10,'Color',[.6 .15 .15]);
text(ax,0.35,1.55,{'相量仿真只算工频，','开关器件被禁用；','逆变器本身是电流','控制型电源。'}, ...
    'HorizontalAlignment','left','FontSize',9,'Color',[.35 .35 .35]);
title(ax,'新能源并网在相量仿真中的等效建模');
exportgraphics(f,fullfile(outDir,'fig_concept.png'),'Resolution',180); close(f);
files{end+1} = 'fig_concept.png';

%% 一次调频：调差特性
f = figure('Color','w','Position',[60 60 1080 430]);
tl = tiledlayout(f,1,2,'TileSpacing','compact','Padding','compact');
ax1 = nexttile(tl); hold(ax1,'on'); grid(ax1,'on');
ff = 49.4:0.02:50.6; fpu = ff/p.fbase;
Pm = max(0, min(1.2, 0.30 - (fpu-1)/p.ctrl.droop_f));
Pg = 0.30 + 3.0*(fpu-1);
plot(ax1,ff,Pm,'-','LineWidth',2);
plot(ax1,ff,Pg,'--','LineWidth',2);
plot(ax1,50.0,0.30,'o','MarkerSize',11,'MarkerEdgeColor',[.85 .15 .15],'LineWidth',2);
xlabel(ax1,'系统频率 f / Hz'); ylabel(ax1,'功率 / pu');
title(ax1,'一次调频：两条调差特性的交点即稳态频率');
legend(ax1,{'本机(新能源)调差特性','其余同步机频率响应','稳态工作点'},'Location','best','FontSize',9);
ax2 = nexttile(tl); hold(ax2,'on'); grid(ax2,'on');
dw = linspace(-0.02,0,50); Rlist = [0.05 0.10 0.20];
for k=1:numel(Rlist)
    plot(ax2,dw*100, -dw/Rlist(k)*p.Sbase/1e6*100, 'LineWidth',2);
end
xlabel(ax2,'频率偏差 \Deltaf / %'); ylabel(ax2,'新能源增发 / MW');
title(ax2,'调差率越小，同样的频率下跌增发越多');
legend(ax2,{'R_f=0.05','R_f=0.10','R_f=0.20'},'Location','northwest','FontSize',9);
title(tl,'一次调频（P–f 下垂）');
exportgraphics(f,fullfile(outDir,'fig_droop_pf.png'),'Resolution',180); close(f);
files{end+1} = 'fig_droop_pf.png';

%% Q-V 失稳机制（三档对照）
f = figure('Color','w','Position',[60 60 1080 430]);
tl = tiledlayout(f,1,2,'TileSpacing','compact','Padding','compact');
cases = {sprintf('A 纯P-f\n(droop_v=0)'), sprintf('B Q-V\n+ Vref=1.0'), sprintf('C Q-V\n+ Vref=基态')};
dV    = [0.2872 0.6560 0.6560];
Qbr   = [0      0.456  0.456];
ax1 = nexttile(tl);
b = bar(ax1,1:3,dV,'FaceColor',[.2 .5 .8]);
set(ax1,'XTickLabel',cases,'FontSize',9); grid(ax1,'on');
ylabel(ax1,'故障/扰动后 max|\DeltaV| / pu');
title(ax1,'投入 Q–V 下垂反而使电压偏差更大');
for k=1:3, text(ax1,k,dV(k)+0.02,sprintf('%.3f',dV(k)),'HorizontalAlignment','center','FontSize',9); end
ax2 = nexttile(tl);
bar(ax2,1:3,Qbr,'FaceColor',[.85 .4 .2]);
set(ax2,'XTickLabel',{'纯P–f','Q–V(Vref=1.0)','Q–V(Vref=基态)'},'FontSize',9); grid(ax2,'on');
ylabel(ax2,'|Q| / pu（无功是否打满）');
title(ax2,'无功被推到限幅 Q_{max}=0.456 pu 后失去调节能力');
for k=1:3, text(ax2,k,Qbr(k)+0.01,sprintf('%.3f',Qbr(k)),'HorizontalAlignment','center','FontSize',9); end
title(tl,'Q–V 下垂的失稳机制（pen=0.20，三档对照）');
exportgraphics(f,fullfile(outDir,'fig_qv_instab.png'),'Resolution',180); close(f);
files{end+1} = 'fig_qv_instab.png';

%% 有功注入 vs 电压抬升
f = figure('Color','w','Position',[60 60 900 430]); ax = axes(f);
hold(ax,'on'); grid(ax,'on');
Pne = [0 10 20 30 40 54.9];
dV5 = [0 0.0238 0.06 0.09 0.13 0.16];
plot(ax,Pne,dV5,'-o','LineWidth',2,'MarkerSize',7);
xlabel(ax,'新能源注入有功 / MW'); ylabel(ax,'并网点电压抬升 / pu');
title(ax,'纯有功注入必然抬高电压（约 2~3 % / 10 MW）');
text(ax,12,0.12,{'无 AVR + 基态电压仅 0.935 pu','+ 恒阻抗负荷 (P \propto V^2)','\Rightarrow 注入被电压上升"吃掉"'}, ...
    'FontSize',10,'Color',[.35 .35 .35]);
exportgraphics(f,fullfile(outDir,'fig_tradeoff.png'),'Resolution',180); close(f);
files{end+1} = 'fig_tradeoff.png';

out = struct('outputDir',outDir,'files',{files});
fprintf('报告插图已生成到 %s\n', outDir);
for k=1:numel(files), fprintf('  %s\n', files{k}); end
end

function circle(ax,cx,cy,r)
th = linspace(0,2*pi,80);
plot(ax,cx+r*cos(th),cy+r*sin(th),'k-','LineWidth',1.6);
end
