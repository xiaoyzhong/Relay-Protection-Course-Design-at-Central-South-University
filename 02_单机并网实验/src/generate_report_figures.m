function files = generate_report_figures(outputDir,resultDir)
%GENERATE_REPORT_FIGURES 从当前有效19工况生成课程报告用图。
% resultDir 可指定 run_single_psb_batch 输出的 19 工况目录。

projectRoot=fileparts(fileparts(mfilename('fullpath')));
if nargin<1||strlength(string(outputDir))==0
    outputDir=fullfile(fileparts(projectRoot),'07_课程设计报告_LaTeX','pictures');
end
outputDir=char(outputDir);
if ~isfolder(outputDir),mkdir(outputDir);end
if nargin<2 || strlength(string(resultDir))==0
    resultDir=fullfile(projectRoot,'results','live_batches','20260919_111321');
end
matFile=fullfile(resultDir,'PSB_19工况完整结果.mat');
if ~isfile(matFile)
    error('PSB:BatchResultNotFound', ...
        '找不到完整结果 %s。请运行 run_single_psb_batch，再传入 summary.outputDir。',matFile);
end
S=load(matFile,'results');R=S.results;
tClose=R(1).data.closeTime;

% 选取电压+10%、频率+0.5 Hz、相角+20°，并保留理想同期作为基准。
idx=[3 5 12 18];
titles={'理想同期','电压差 +10%','频率差 +0.5 Hz','相角差 +20°'};
f=figure('Visible','off','Color','w','Position',[40 40 1350 820]);
tl=tiledlayout(f,2,2,'TileSpacing','compact','Padding','compact');
for k=1:4
    r=R(idx(k));d=r.data;ax=nexttile(tl);hold(ax,'on');
    tRel_ms=(d.t(:)-tClose)*1e3;
    current=[d.ia(:),d.ib(:),d.ic(:)];
    window=tRel_ms>=-5 & tRel_ms<=60;
    xline(ax,0,'k--','合闸','LabelVerticalAlignment','bottom');
    yline(ax,0,'Color',[.62 .62 .62],'LineWidth',.65);grid(ax,'on');
    xlim(ax,[-5 60]);
    if k==1
        % 理想同期时电压仍是50 Hz时变量，但断路器两侧电压重合，
        % 因而空载并网电流理论上为零。这里画两侧A相电压而不是放大
        % 毫安以下的数值残差，避免“零电流等于没有动态”的误解。
        plot(ax,tRel_ms,d.ugen(:),'LineWidth',1.8,'Color',[0 .447 .741]);
        plot(ax,tRel_ms,d.ugrid(:),'--','LineWidth',1.35,'Color',[.85 .325 .098]);
        duMax_V=max(abs((d.ugen(window)-d.ugrid(window))*1e3));
        voltageLimit=1.10*max(abs([d.ugen(window);d.ugrid(window)]));
        ylim(ax,[-voltageLimit voltageLimit]);
        ylabel(ax,'A相瞬时电压 / kV');
        title(ax,sprintf('%s：max|\\Delta u_A|=%.3g V，max|i|=%.3f mA', ...
            titles{k},duMax_V,r.metrics.I_peak_A*1e3));
        legend(ax,{'U_{Ga}','U_{grid,a}'},'Location','best');
    else
        shownPeak=max(abs(current(window,:)),[],'all');
        plot(ax,tRel_ms,current(:,1),'LineWidth',1.0);
        plot(ax,tRel_ms,current(:,2),'LineWidth',1.0);
        plot(ax,tRel_ms,current(:,3),'LineWidth',1.0);
        yLimit=max(1,1.10*shownPeak);
        ylim(ax,[-yLimit yLimit]);
        title(ax,sprintf('%s：前60 ms max|i|=%.2f A',titles{k},shownPeak));
        ylabel(ax,'三相瞬时电流 / A');
    end
    xlabel(ax,'相对合闸时刻 / ms');
end
title(tl,{'理想同期电压重合与非理想工况的三相并网电流', ...
    '理想同期电压仍随时间变化但压差为零；非理想电流含合闸直流衰减分量'}, ...
    'FontWeight','bold');
files.current=fullfile(outputDir,'single_machine_case_waveforms.png');
exportgraphics(f,files.current,'Resolution',200);close(f);

idx=[5 12 18];titles={'电压差 +10%','频率差 +0.5 Hz','相角差 +20°'};
f=figure('Visible','off','Color','w','Position',[40 40 1350 820]);
tl=tiledlayout(f,3,1,'TileSpacing','compact','Padding','compact');
for k=1:3
    r=R(idx(k));d=r.data;ax=nexttile(tl);hold(ax,'on');
    plot(ax,d.t,d.p,'LineWidth',1.35);plot(ax,d.t,d.q,'LineWidth',1.35);
    xline(ax,tClose,'k--','合闸','LabelVerticalAlignment','bottom');grid(ax,'on');
    xlim(ax,[tClose-0.02 min(d.t(end),tClose+0.25)]);
    xlabel(ax,'时间 / s');ylabel(ax,'功率 / pu');title(ax,titles{k});
    legend(ax,{'P','Q'},'Location','best');
end
title(tl,'典型失配工况的有功和无功响应','FontWeight','bold');
files.power=fullfile(outputDir,'single_machine_power_response.png');
exportgraphics(f,files.power,'Resolution',200);close(f);

% 用清晰的相量图说明幅值差和相角差；右侧给出频差导致的相角漂移。
f=figure('Visible','off','Color','w','Position',[40 40 1250 480]);
tl=tiledlayout(f,1,2,'TileSpacing','compact','Padding','compact');
ax=nexttile(tl);hold(ax,'on');axis(ax,'equal');grid(ax,'on');
quiver(ax,0,0,1,0,0,'LineWidth',2.2,'Color',[0.08 .35 .75],'MaxHeadSize',.16);
quiver(ax,0,0,1.10*cosd(20),1.10*sind(20),0,'LineWidth',2.2,'Color',[.90 .35 .08],'MaxHeadSize',.16);
plot(ax,[1 1.10*cosd(20)],[0 1.10*sind(20)],'k--','LineWidth',1.4);
text(ax,1.03,-.06,'U_s');text(ax,1.10*cosd(20)+.03,1.10*sind(20),'E_G');
text(ax,.78,.19,'\Delta U','FontWeight','bold');
xlim(ax,[-.1 1.3]);ylim(ax,[-.2 .65]);xlabel(ax,'实轴');ylabel(ax,'虚轴');
title(ax,'电压幅值差和相角差形成合闸压差');
ax=nexttile(tl);t=linspace(0,1,500);hold(ax,'on');
for df=[.1 .2 .5]
    plot(ax,t,360*df*t,'LineWidth',1.7,'DisplayName',sprintf('\\Delta f=%.1f Hz',df));
end
grid(ax,'on');xlabel(ax,'等待时间 / s');ylabel(ax,'相角漂移 / (°)');
title(ax,'频率差使相角随时间持续漂移');legend(ax,'Location','northwest');
files.mechanism=fullfile(outputDir,'synchronizing_conditions_mechanism.png');
exportgraphics(f,files.mechanism,'Resolution',200);close(f);
end
