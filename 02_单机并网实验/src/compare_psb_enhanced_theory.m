function comparison = compare_psb_enhanced_theory(resultDir)
%COMPARE_PSB_ENHANCED_THEORY 单机并网PSB与增强理论的同口径比较。
%
% 优化内容：
% 1) 使用仿真记录的同一t_close；
% 2) 从合闸前波形提取实际DeltaU、Deltaf和DeltaPhi；
% 3) 保留实际A相合闸点；
% 4) 等值阻抗加入同步机Xd''和定子电阻；
% 5) 数值求解三相RL微分方程，保留直流衰减分量；
% 6) 理论与PSB均提取合闸后首周波正序基波RMS。

if nargin<1 || strlength(string(resultDir))==0
    projectRoot=fileparts(fileparts(mfilename('fullpath')));
    batchRoot=fullfile(projectRoot,'results','live_batches');
    dirs=dir(fullfile(batchRoot,'20*'));dirs=dirs([dirs.isdir]);
    if isempty(dirs),error('PSB:NoBatchResult','未找到批量结果。');end
    [~,idx]=max([dirs.datenum]);resultDir=fullfile(batchRoot,dirs(idx).name);
else
    projectRoot=fileparts(fileparts(mfilename('fullpath')));
end
resultDir=char(resultDir);
sourceFile=fullfile(resultDir,'PSB_19工况完整结果.mat');
S=load(sourceFile,'results','metrics');results=S.results;T=S.metrics;

%% 从活动SLX读取参数，不在脚本中猜测同步机参数
modelFile=fullfile(projectRoot,'models','psb_generator_sync_demo.slx');
iface=prepare_psb_live_model(modelFile);load_system(modelFile);
nominal=str2num(get_param(iface.Machine,'NominalParameters')); %#ok<ST2NM>
reactances=str2num(get_param(iface.Machine,'Reactances1')); %#ok<ST2NM>
rsPu=str2double(get_param(iface.Machine,'StatorResistance'));
Rline=str2double(get_param([iface.Model '/并网线路RL'],'Resistance'));
Lline=str2double(get_param([iface.Model '/并网线路RL'],'Inductance'));
Sn=nominal(1);Vll=nominal(2);f0=nominal(3);XdppPu=reactances(3);
Zbase=Vll^2/Sn;Rs=rsPu*Zbase;Xdpp=XdppPu*Zbase;
Ldpp=Xdpp/(2*pi*f0);Req=Rline+Rs;Leq=Lline+Ldpp;tau=Leq/Req;
close_system(iface.Model,0);

n=height(T);
simRms=zeros(n,1);theoryRms=zeros(n,1);simPeak=zeros(n,1);theoryPeak=zeros(n,1);
simPhasor=zeros(n,1);theoryPhasor=zeros(n,1);gridClosePoint=zeros(n,1);
measuredDU=zeros(n,1);measuredDF=zeros(n,1);measuredDP=zeros(n,1);
dcTheoryA=zeros(n,1);dcSimA=zeros(n,1);

for k=1:n
    d=results(k).data;tc=d.closeTime;fg=f0+T.Deltaf_Hz(k);
    preStart=max(d.t(1),tc-0.10);preEnd=tc-0.003;
    [Eg,~]=fitSinusoid(d.t,d.ugen*1000,fg,preStart,preEnd,[]);
    [Ug,~]=fitSinusoid(d.t,d.ugrid*1000,f0,preStart,preEnd,[]);
    measuredDU(k)=abs(Eg)/max(abs(Ug),eps)-1;
    measuredDF(k)=fg-f0;
    measuredDP(k)=wrap180(rad2deg(angle(Eg)+2*pi*fg*tc-angle(Ug)-2*pi*f0*tc));
    gridClosePoint(k)=wrap180(rad2deg(angle(Ug)+2*pi*f0*tc));

    % 三相理论电压源与实际A相合闸点使用同一全局时间参考。
    tt=linspace(tc,tc+1/f0,2001)';
    shifts=[0 -2*pi/3 2*pi/3];ith=zeros(numel(tt),3);
    isim=[interp1(d.t,d.ia,tt,'linear','extrap'), ...
          interp1(d.t,d.ib,tt,'linear','extrap'), ...
          interp1(d.t,d.ic,tt,'linear','extrap')];
    allI=[d.ia d.ib d.ic];
    for ph=1:3
        i0=interp1(d.t,allI(:,ph),tc-1e-7,'linear','extrap');
        src=@(time) real(Eg*exp(1j*(2*pi*fg*time+shifts(ph))) ...
            -Ug*exp(1j*(2*pi*f0*time+shifts(ph))));
        ode=@(time,current)(src(time)-Req*current)/Leq;
        sol=ode45(ode,[tc tc+1/f0],i0,odeset('RelTol',1e-9,'AbsTol',1e-8,'MaxStep',2e-5));
        ith(:,ph)=deval(sol,tt);
    end

    [theoryPhasor(k),dcTheoryA(k)]=positiveSequenceRms(tt,ith,f0,tc,tau);
    [simPhasor(k),dcSimA(k)]=positiveSequenceRms(tt,isim,f0,tc,tau);
    theoryRms(k)=abs(theoryPhasor(k));simRms(k)=abs(simPhasor(k));
    theoryPeak(k)=max(abs(ith),[],'all');simPeak(k)=max(abs(isim),[],'all');
end

%% 基准残差校正：仅作为工程校正结果，不能称为纯独立理论
idealIndex=find(T.CaseID=="P03",1);
if isempty(idealIndex),idealIndex=find(T.DeltaU_pu==0&T.Deltaf_Hz==0&T.DeltaPhi_deg==0,1);end
theoryIncrement=theoryPhasor-theoryPhasor(idealIndex);
correctedPhasor=simPhasor(idealIndex)+theoryIncrement;
correctedRms=abs(correctedPhasor);

pureErrorPct=100*(simRms-theoryRms)./max(theoryRms,1e-9);
correctedErrorPct=100*(simRms-correctedRms)./max(correctedRms,1e-9);
pureErrorPct(theoryRms<1)=NaN;correctedErrorPct(correctedRms<1)=NaN;
peakErrorPct=100*(simPeak-theoryPeak)./max(theoryPeak,1e-9);
peakErrorPct(theoryPeak<1)=NaN;

comparisonTable=table(T.CaseID,T.Category,T.Case,T.DeltaU_pu,T.Deltaf_Hz,T.DeltaPhi_deg,T.tClose_s, ...
    measuredDU,measuredDF,measuredDP,gridClosePoint,simRms,theoryRms,pureErrorPct, ...
    correctedRms,correctedErrorPct,simPeak,theoryPeak,peakErrorPct,dcSimA,dcTheoryA, ...
    'VariableNames',{'CaseID','Category','Case','DeltaU_set_pu','Deltaf_set_Hz','DeltaPhi_set_deg', ...
    'tClose_s','DeltaU_measured_pu','Deltaf_measured_Hz','DeltaPhi_close_measured_deg', ...
    'Grid_A_close_point_deg','PSB_first_cycle_I1_RMS_A','Theory_Xdpp_RL_I1_RMS_A', ...
    'PureTheoryError_pct','BaselineCorrectedTheory_I1_RMS_A','CorrectedTheoryError_pct', ...
    'PSB_first_cycle_instant_peak_A','Theory_RL_instant_peak_A','PeakError_pct', ...
    'PSB_A_DC_fit_A','Theory_A_DC_fit_A'});

nonIdeal=~(T.DeltaU_pu==0&T.Deltaf_Hz==0&T.DeltaPhi_deg==0);
validPure=nonIdeal&isfinite(pureErrorPct);validCorr=nonIdeal&isfinite(correctedErrorPct);
mapePure=mean(abs(pureErrorPct(validPure)),'omitnan');
mapeCorrected=mean(abs(correctedErrorPct(validCorr)),'omitnan');
rmsePure=sqrt(mean((simRms(validPure)-theoryRms(validPure)).^2));
rmseCorrected=sqrt(mean((simRms(validCorr)-correctedRms(validCorr)).^2));
groups=["电压差","频率差","相角差"];
mapeRmsByGroup=zeros(3,1);mapePeakByGroup=zeros(3,1);
for g=1:3
    idx=T.Category==groups(g)&nonIdeal;
    mapeRmsByGroup(g)=mean(abs(pureErrorPct(idx)),'omitnan');
    mapePeakByGroup(g)=mean(abs(peakErrorPct(idx)),'omitnan');
end

csvFile=fullfile(resultDir,'单机PSB_增强理论首周波RMS比较.csv');
pngFile=fullfile(resultDir,'单机PSB_增强理论首周波RMS比较.png');
mdFile=fullfile(resultDir,'单机PSB_增强理论首周波RMS比较.md');
writetable(comparisonTable,csvFile,'Encoding','UTF-8');
plotComparison(T,simRms,theoryRms,simPeak,theoryPeak,pngFile);
writeMarkdown(mdFile,sourceFile,Req,Leq,tau,XdppPu,Xdpp,Rs,Rline,Lline, ...
    mapePure,mapeCorrected,rmsePure,rmseCorrected,groups,mapeRmsByGroup,mapePeakByGroup,comparisonTable);

comparison=struct('table',comparisonTable,'mapePure_pct',mapePure, ...
    'mapeCorrected_pct',mapeCorrected,'rmsePure_A',rmsePure, ...
    'rmseCorrected_A',rmseCorrected,'groups',groups,'mapeRmsByGroup_pct',mapeRmsByGroup, ...
    'mapePeakByGroup_pct',mapePeakByGroup,'csvFile',csvFile,'pngFile',pngFile,'mdFile',mdFile);
end

function [C,offset]=fitSinusoid(t,x,f,t1,t2,tau)
tu=linspace(t1,t2,max(500,round((t2-t1)*2e4)))';
xu=interp1(t,x,tu,'linear','extrap');w=2*pi*f;
M=[cos(w*tu) sin(w*tu) ones(size(tu))];
if ~isempty(tau),M=[M exp(-(tu-t1)/tau)];end
b=M\xu;C=b(1)-1j*b(2);offset=b(3);
end

function [I1,dcA]=positiveSequenceRms(t,iabc,f,tClose,tau)
w=2*pi*f;phasors=zeros(1,3);dcA=0;
for ph=1:3
    M=[cos(w*t) sin(w*t) ones(size(t)) exp(-(t-tClose)/tau)];
    b=M\iabc(:,ph);
    phasors(ph)=(b(1)-1j*b(2))/sqrt(2);
    if ph==1,dcA=b(4);end
end
a=exp(1j*2*pi/3);
Ipos=(phasors(1)+a*phasors(2)+a^2*phasors(3))/3;
Ineg=(phasors(1)+a^2*phasors(2)+a*phasors(3))/3;
% 兼容测量模块可能采用的B/C排列，取占主导的旋转序分量。
if abs(Ineg)>abs(Ipos),I1=Ineg;else,I1=Ipos;end
end

function y=wrap180(x)
y=mod(x+180,360)-180;
end

function plotComparison(T,simRms,theoryRms,simPeak,theoryPeak,fileName)
f=figure('Visible','off','Color','w','Position',[60 40 1350 790]);
tl=tiledlayout(f,2,3,'TileSpacing','compact','Padding','compact');
groups={'电压差','频率差','相角差'};xNames={'DeltaU_pu','Deltaf_Hz','DeltaPhi_deg'};
xLabels={'\DeltaU / pu','\Deltaf / Hz','\Delta\phi_{close} / deg'};
for k=1:3
    idx=T.Category==groups{k};x=T.(xNames{k})(idx);
    nexttile(tl);plot(x,simRms(idx),'-o','LineWidth',1.6);hold on;
    plot(x,theoryRms(idx),'--s','LineWidth',1.4);grid on;
    xlabel(xLabels{k});ylabel('首周波正序基波电流 RMS / A');title([char(groups{k}) '：首周波RMS']);
    legend('PSB','含X_d''''的动态理论','Location','best');
    nexttile(tl,k+3);plot(x,simPeak(idx),'-o','LineWidth',1.6);hold on;
    plot(x,theoryPeak(idx),'--s','LineWidth',1.4);grid on;
    xlabel(xLabels{k});ylabel('首周波最大瞬时电流 / A');title([char(groups{k}) '：含直流分量峰值']);
    legend('PSB','RL微分方程理论','Location','best');
end
title(tl,'统一合闸时刻、A相合闸点、X_d''''与指标口径后的理论—仿真比较','FontWeight','bold');
exportgraphics(f,fileName,'Resolution',180);close(f);
end

function writeMarkdown(fileName,sourceFile,Req,Leq,tau,XdppPu,Xdpp,Rs,Rline,Lline, ...
    mapePure,mapeCorrected,rmsePure,rmseCorrected,groups,mapeRmsByGroup,mapePeakByGroup,A)
fid=fopen(fileName,'w','n','UTF-8');if fid<0,error('无法写入比较说明。');end
cleanup=onCleanup(@()fclose(fid));
fprintf(fid,'# 单机PSB：增强理论与首周波RMS同口径比较\n\n');
fprintf(fid,'数据源：`%s`。\n\n',sourceFile);
fprintf(fid,'## 已统一的比较条件\n\n');
fprintf(fid,'1. 每个工况直接读取同一个 `t_close`；\n');
fprintf(fid,'2. 从PSB合闸前波形重新提取实际 `Delta U、Delta f、Delta phi`；\n');
fprintf(fid,'3. 理论电压源使用实测A相绝对合闸点；\n');
fprintf(fid,'4. 等值阻抗加入同步机 `Xd''''=%.4f pu=%.4f ohm` 和 `Rs=%.4f ohm`；\n',XdppPu,Xdpp,Rs);
fprintf(fid,'5. 用微分方程 `L di/dt+R i=Delta u(t)` 求解，保留指数直流分量；\n');
fprintf(fid,'6. 理论和PSB统一提取合闸后20 ms首周波正序基波RMS。\n\n');
fprintf(fid,'参数：`Rline=%.4f ohm`、`Lline=%.6f H`、`Req=%.4f ohm`、`Leq=%.6f H`、`tau=%.4f s`。\n\n',Rline,Lline,Req,Leq,tau);
fprintf(fid,'## 统计结果\n\n');
fprintf(fid,'- 纯增强理论（不使用PSB基准残差）：非理想工况MAPE **%.2f%%**，RMSE **%.2f A**。\n',mapePure,rmsePure);
fprintf(fid,'- 用理想同期PSB首周波相量校正基准残差后：MAPE **%.2f%%**，RMSE **%.2f A**。\n',mapeCorrected,rmseCorrected);
fprintf(fid,'- “基准校正理论”使用了理想PSB结果，只能称为工程校正模型；报告中必须与纯理论分开标注。\n\n');
fprintf(fid,'| 工况组 | 首周波正序RMS MAPE | 含直流分量瞬时峰值 MAPE |\n|---|---:|---:|\n');
for g=1:numel(groups)
    fprintf(fid,'| %s | %.2f%% | %.2f%% |\n',groups(g),mapeRmsByGroup(g),mapePeakByGroup(g));
end
fprintf(fid,'\n瞬时峰值列用于检验A相合闸点和RL直流衰减模型；首周波正序RMS列用于与保护/稳态相量口径统一，两者不能混用。\n\n');
fprintf(fid,'## 代表性工况\n\n');
fprintf(fid,'| 工况 | PSB首周波RMS/A | 纯增强理论/A | RMS误差 | PSB瞬时峰值/A | 理论瞬时峰值/A | 峰值误差 | A相合闸点 |\n');
fprintf(fid,'|---|---:|---:|---:|---:|---:|---:|---:|\n');
ids=["U01","U05","F01","F07","P01","P06","P07"];
for k=1:numel(ids)
    r=A(A.CaseID==ids(k),:);
    fprintf(fid,'| %s | %.2f | %.2f | %+.1f%% | %.2f | %.2f | %+.1f%% | %.2f° |\n', ...
        r.Case,r.PSB_first_cycle_I1_RMS_A,r.Theory_Xdpp_RL_I1_RMS_A,r.PureTheoryError_pct, ...
        r.PSB_first_cycle_instant_peak_A,r.Theory_RL_instant_peak_A,r.PeakError_pct,r.Grid_A_close_point_deg);
end
fprintf(fid,'\n## 解释边界\n\n');
fprintf(fid,'增强理论已经统一时间、相角、合闸点、阻抗和RMS口径，但仍把同步机简化为次暂态电势后的定常RL支路，未完整包含凸极效应、磁链衰减、饱和、转矩反馈和转速变化。因此不能要求所有工况完全重合。\n');
end
