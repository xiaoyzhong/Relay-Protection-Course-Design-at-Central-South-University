function out = export_steady_state_figures(varargin)
%EXPORT_STEADY_STATE_FIGURES 导出稳态调频调压教学图表（可直接放进课程报告）。
%
%   out = EXPORT_STEADY_STATE_FIGURES()
%   out = EXPORT_STEADY_STATE_FIGURES('OutputDir',dir)
%
%   生成四张图：
%     fig1_droop_characteristic.png  一次调频调差特性与稳态交点
%     fig2_frequency_response.png    本机出力与系统频率随负荷变化
%     fig3_voltage_reactive.png      调压：AVR 与手动励磁的无功—电压特性对比
%     fig4_operating_point.png       稳态运行点相量图
%   以及一张数据表 steady_state_table.csv。
%
%   所有数据来自 steady_state_regulation.m 的解析解算。

ip = inputParser;
here = fileparts(mfilename('fullpath'));
addParameter(ip,'OutputDir',fullfile(here,'results','steady_state_figures'), ...
    @(x)ischar(x)||isstring(x));
addParameter(ip,'Verbose',true,@(x)islogical(x)||ismember(x,[0 1]));
parse(ip,varargin{:});
outDir = char(ip.Results.OutputDir);
if ~isfolder(outDir), mkdir(outDir); end

p = closed_loop_sync_parameters();
f0 = p.f0;
files = {};

%% 图1：调差特性与稳态交点
S = steady_state_regulation(p);
g = S.grid;
f = figure('Color','w','Position',[60 60 900 620]);
ax = axes(f); hold(ax,'on'); grid(ax,'on');
fSpan = linspace(S.freq_Hz-0.9,S.freq_Hz+0.9,200);
fpu = fSpan/f0;
Pm = min(max(S.P0-(fpu-1)/S.droop,0),1.2);
Pg = min(max(g.PgridRef+g.Kgrid*(fpu-1),g.PgridMin),g.PgridMax);
plot(ax,fSpan,Pm,'-','LineWidth',2,'DisplayName',sprintf('本机调差特性 P_m=P_0-(f-1)/R，R=%.3f',S.droop));
plot(ax,fSpan,Pg,'--','LineWidth',2,'DisplayName',sprintf('等值电网频率响应 P_{grid}=P_{ref}+K_{grid}(f-1)，K=%.2f',g.Kgrid));
plot(ax,S.freq_Hz,S.P_pu,'o','MarkerSize',12,'LineWidth',2,'MarkerEdgeColor',[0.85 0.15 0.15], ...
    'DisplayName',sprintf('稳态交点 f^*=%.4f Hz，P=%.4f pu',S.freq_Hz,S.P_pu));
xline(ax,f0,'k:','HandleVisibility','off');
xlabel(ax,'系统频率 f / Hz'); ylabel(ax,'功率 / pu');
title(ax,'一次调频：两条调差特性的交点即稳态频率');
legend(ax,'Location','best');
exportgraphics(f,fullfile(outDir,'fig1_droop_characteristic.png'),'Resolution',180);
close(f); files{end+1} = 'fig1_droop_characteristic.png';

%% 图2：负荷变化下的频率与出力
refs = 0.20:0.02:0.60;
fq = zeros(size(refs)); Pq = zeros(size(refs));
for k=1:numel(refs)
    s = steady_state_regulation(p,struct('grid',struct('PloadRef',refs(k))));
    fq(k) = s.freq_Hz; Pq(k) = s.P_pu;
end
f = figure('Color','w','Position',[60 60 1000 420]);
tl = tiledlayout(f,1,2,'TileSpacing','compact','Padding','compact');
ax1 = nexttile(tl); plot(ax1,refs,fq,'-o','LineWidth',2,'MarkerSize',4); grid(ax1,'on');
xlabel(ax1,'电网侧有功负荷基准 / pu'); ylabel(ax1,'稳态频率 / Hz');
title(ax1,'负荷增加 -> 一次调频使频率下降');
ax2 = nexttile(tl); plot(ax2,refs,Pq,'-s','LineWidth',2,'MarkerSize',4); grid(ax2,'on');
xlabel(ax2,'电网侧有功负荷基准 / pu'); ylabel(ax2,'本机出力 / pu');
title(ax2,'本机按调差率分担功率缺额');
title(tl,'稳态一次调频特性（有限容量等值电网）');
exportgraphics(f,fullfile(outDir,'fig2_frequency_response.png'),'Resolution',180);
close(f); files{end+1} = 'fig2_frequency_response.png';

%% 图3：AVR 与手动励磁的无功—电压特性
qs = -0.30:0.05:0.40;
utA = zeros(size(qs)); qA = zeros(size(qs)); efdA = zeros(size(qs));
utM = zeros(size(qs)); qM = zeros(size(qs));
for k=1:numel(qs)
    a = steady_state_regulation(p,struct('PloadQ',qs(k),'mode','avr'));
    b = steady_state_regulation(p,struct('PloadQ',qs(k),'mode','manual','Efd',1.0));
    utA(k)=a.Ut_pu; qA(k)=a.Q_pu; efdA(k)=a.Efd_pu;
    utM(k)=b.Ut_pu; qM(k)=b.Q_pu;
end
f = figure('Color','w','Position',[60 60 1000 430]);
tl = tiledlayout(f,1,2,'TileSpacing','compact','Padding','compact');
ax1 = nexttile(tl); hold(ax1,'on'); grid(ax1,'on');
plot(ax1,qs,utA,'-o','LineWidth',2,'DisplayName','AVR 自动调压：U_t 锁定在给定值');
plot(ax1,qs,utM,'-s','LineWidth',2,'DisplayName','手动固定励磁 E_{fd}=1.0：U_t 随无功负荷变化');
xlabel(ax1,'电网侧无功负荷增量 / pu'); ylabel(ax1,'机端电压 / pu');
title(ax1,'调压：自动励磁与手动励磁对比'); legend(ax1,'Location','best');
ax2 = nexttile(tl); hold(ax2,'on'); grid(ax2,'on');
plot(ax2,qs,qA,'-o','LineWidth',2,'DisplayName','AVR 无功出力');
plot(ax2,qs,efdA,'-^','LineWidth',2,'DisplayName','AVR 励磁电势 E_{fd}');
xlabel(ax2,'电网侧无功负荷增量 / pu'); ylabel(ax2,'/ pu');
title(ax2,'AVR 的无功出力与励磁变化'); legend(ax2,'Location','best');
title(tl,'稳态调压特性');
exportgraphics(f,fullfile(outDir,'fig3_voltage_reactive.png'),'Resolution',180);
close(f); files{end+1} = 'fig3_voltage_reactive.png';

%% 图4：稳态运行点相量
f = figure('Color','w','Position',[60 60 640 620]);
ax = axes(f); hold(ax,'on'); grid(ax,'on'); axis(ax,'equal');
X = p.X; Xtot = X + g.Xt; Zt = p.R + 1j*Xtot;
dl = deg2rad(S.delta_deg); Eg = S.E_pu*exp(1j*dl);
I = (1.0-Eg)/Zt; Ut = Eg - 1j*X*I;
quiver(ax,0,0,1,0,0,'LineWidth',2.2,'Color',[0.10 0.45 0.80],'DisplayName','电网节点电压 U_{bus}=1.0∠0°');
quiver(ax,0,0,real(Eg),imag(Eg),0,'LineWidth',2.2,'Color',[0.75 0.35 0.10], ...
    'DisplayName',sprintf('暂态电势 E''=%.4f∠%+.2f°',S.E_pu,S.delta_deg));
quiver(ax,0,0,real(Ut),imag(Ut),0,'LineWidth',2.2,'Color',[0.15 0.60 0.30], ...
    'DisplayName',sprintf('机端电压 U_t=%.4f pu',abs(Ut)));
quiver(ax,0,0,real(-I),imag(-I),0,'LineWidth',1.8,'Color',[0.85 0.15 0.15], ...
    'DisplayName',sprintf('送出电流 I=%.4f pu',abs(I)));
lim = max([1.35, abs(Eg)*1.25]);
xlim(ax,[-lim lim]); ylim(ax,[-lim lim]);
xlabel(ax,'实部 / pu'); ylabel(ax,'虚部 / pu');
title(ax,sprintf('稳态运行点相量（P=%.4f pu, Q=%.4f pu）',S.P_pu,S.Q_pu));
legend(ax,'Location','best');
exportgraphics(f,fullfile(outDir,'fig4_operating_point.png'),'Resolution',180);
close(f); files{end+1} = 'fig4_operating_point.png';

%% 数据表
T = table();
rows = {};
for ref = [0.20 0.30 0.40 0.50]
    s = steady_state_regulation(p,struct('grid',struct('PloadRef',ref)));
    rows{end+1} = table("调频",ref,0,s.freq_Hz,s.df_Hz,s.P_pu,s.Pm_pu,s.Q_pu,s.Ut_pu,s.Ubus_pu,s.Efd_pu, ...
        'VariableNames',{'Scenario','PloadRef_pu','PloadQ_pu','Frequency_Hz','DeltaF_Hz', ...
        'P_pu','Pm_pu','Q_pu','Ut_pu','Ubus_pu','Efd_pu'}); %#ok<AGROW>
end
for q = [-0.2 0 0.2 0.4]
    a = steady_state_regulation(p,struct('PloadQ',q,'mode','avr'));
    b = steady_state_regulation(p,struct('PloadQ',q,'mode','manual','Efd',1.0));
    rows{end+1} = table("AVR调压",NaN,q,a.freq_Hz,a.df_Hz,a.P_pu,a.Pm_pu,a.Q_pu,a.Ut_pu,a.Ubus_pu,a.Efd_pu, ...
        'VariableNames',{'Scenario','PloadRef_pu','PloadQ_pu','Frequency_Hz','DeltaF_Hz', ...
        'P_pu','Pm_pu','Q_pu','Ut_pu','Ubus_pu','Efd_pu'}); %#ok<AGROW>
    rows{end+1} = table("手动励磁",NaN,q,b.freq_Hz,b.df_Hz,b.P_pu,b.Pm_pu,b.Q_pu,b.Ut_pu,b.Ubus_pu,b.Efd_pu, ...
        'VariableNames',{'Scenario','PloadRef_pu','PloadQ_pu','Frequency_Hz','DeltaF_Hz', ...
        'P_pu','Pm_pu','Q_pu','Ut_pu','Ubus_pu','Efd_pu'}); %#ok<AGROW>
end
T = vertcat(rows{:});
writetable(T,fullfile(outDir,'steady_state_table.csv'),'Encoding','UTF-8');
files{end+1} = 'steady_state_table.csv';

out = struct('outputDir',outDir,'files',{files});
if ip.Results.Verbose
    fprintf('稳态调频调压图表已导出到：%s\n',outDir);
    for k=1:numel(files), fprintf('  %s\n',files{k}); end
end
end
