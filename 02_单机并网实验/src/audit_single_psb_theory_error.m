function audit = audit_single_psb_theory_error(resultDir)
%AUDIT_SINGLE_PSB_THEORY_ERROR 审核修正后19组PSB结果与一阶理论的误差。
% 理论模型采用断路器合闸瞬间的电压相量差除以线路R-L阻抗。
% 该模型只适合给出初始电磁冲击的量级和趋势，不包含同步机次暂态过程。

if nargin<1 || strlength(string(resultDir))==0
    projectRoot=fileparts(fileparts(mfilename('fullpath')));
    batchRoot=fullfile(projectRoot,'results','live_batches');
    dirs=dir(fullfile(batchRoot,'20*'));
    dirs=dirs([dirs.isdir]);
    if isempty(dirs),error('PSB:AuditNoResult','未找到实时批量结果。');end
    [~,idx]=max([dirs.datenum]);
    resultDir=fullfile(batchRoot,dirs(idx).name);
end
resultDir=char(resultDir);
sourceFile=fullfile(resultDir,'PSB_19工况完整结果.mat');
if ~isfile(sourceFile),error('PSB:AuditNoMat','未找到：%s',sourceFile);end
S=load(sourceFile,'results','metrics');
T=S.metrics;results=S.results;

%% 一阶线路阻抗理论
Vll=10.5e3;f0=50;Rline=0.08;Lline=6e-3;
Zline=abs(Rline+1j*2*pi*f0*Lline);
du=T.DeltaU_pu;phi=deg2rad(T.DeltaPhi_deg);
deltaVll=Vll.*sqrt((1+du).^2+1-2*(1+du).*cos(phi));
ItheoryPeak=sqrt(2).*(deltaVll/sqrt(3))/Zline;
Isim=T.I_peak_A;
errorA=Isim-ItheoryPeak;
errorPct=nan(height(T),1);
valid=ItheoryPeak>1;
errorPct(valid)=100*errorA(valid)./ItheoryPeak(valid);

%% 合闸前设定量核验与稳态量提取
Upre=zeros(height(T),1);Fpre=zeros(height(T),1);PhiClose=zeros(height(T),1);
Qsteady=zeros(height(T),1);Psteady=zeros(height(T),1);
for k=1:height(T)
    d=results(k).data;tc=d.closeTime;
    iu=d.t>=max(0,tc-0.04)&d.t<tc-0.005;
    ifreq=d.t>=max(0,tc-0.02)&d.t<tc-0.003;
    iphi=d.t>=max(0,tc-0.002)&d.t<tc;
    iss=d.t>=max(tc,d.t(end)-0.05);
    Upre(k)=median(d.urms(iu),'omitnan');
    Fpre(k)=median(d.fgen(ifreq),'omitnan');
    PhiClose(k)=median(d.phi(iphi),'omitnan');
    Qsteady(k)=mean(d.q(iss),'omitnan');
    Psteady(k)=mean(d.p(iss),'omitnan');
end
Utarget=10.5*(1+du);Ftarget=50+T.Deltaf_Hz;PhiTarget=T.DeltaPhi_deg;
UerrorPct=100*(Upre-Utarget)./Utarget;
FerrorHz=Fpre-Ftarget;
PhiErrorDeg=wrap180(PhiClose-PhiTarget);

applicability=repmat("适用：合闸瞬时相量差近似",height(T),1);
applicability(T.Category=="频率差")="不适合用静态相量峰值公式；应比较频率/转速响应";
applicability(ItheoryPeak<=1 & T.Category~="频率差")="理论基准为零，只报告绝对残差";

auditTable=table(T.CaseID,T.Category,T.Case,du,T.Deltaf_Hz,T.DeltaPhi_deg, ...
    Utarget,Upre,UerrorPct,Ftarget,Fpre,FerrorHz,PhiTarget,PhiClose,PhiErrorDeg, ...
    ItheoryPeak,Isim,errorA,errorPct,Psteady,Qsteady,applicability, ...
    'VariableNames',{'CaseID','Category','Case','DeltaU_pu','Deltaf_Hz','DeltaPhi_deg', ...
    'Utarget_kV','Upre_kV','Uerror_pct','Ftarget_Hz','Fpre_Hz','Ferror_Hz', ...
    'PhiTarget_deg','PhiClose_deg','PhiError_deg','Itheory_line_peak_A','Isim_peak_A', ...
    'Error_A','Error_pct','Psteady_pu','Qsteady_pu','TheoryApplicability'});

%% 分类统计：理论趋势与绝对峰值误差分开评价
iv=T.Category=="电压差";ia=T.Category=="相角差";ifr=T.Category=="频率差";
ivNonzero=iv&ItheoryPeak>1;iaNonzero=ia&ItheoryPeak>1;
mapeVoltage=mean(abs(errorPct(ivNonzero)),'omitnan');
mapeAngle=mean(abs(errorPct(iaNonzero)),'omitnan');
r2Angle=fitR2(2*sind(abs(T.DeltaPhi_deg(ia))/2),Isim(ia));
r2VoltageQ=fitR2(du(iv),Qsteady(iv));
r2FrequencySpeed=fitR2(abs(T.Deltaf_Hz(ifr)),T.DeltaOmegaMax_pu(ifr));

csvFile=fullfile(resultDir,'单机PSB_理论与仿真误差审核.csv');
pngFile=fullfile(resultDir,'单机PSB_理论与仿真误差审核.png');
mdFile=fullfile(resultDir,'单机PSB_理论与仿真误差审核.md');
writetable(auditTable,csvFile,'Encoding','UTF-8');
plotAudit(T,auditTable,Qsteady,pngFile);
writeAuditMarkdown(mdFile,sourceFile,Zline,mapeVoltage,mapeAngle,r2Angle, ...
    r2VoltageQ,r2FrequencySpeed,max(abs(UerrorPct(~ifr))),max(abs(UerrorPct(ifr))),max(abs(FerrorHz)), ...
    max(abs(PhiErrorDeg)),Isim(T.CaseID=="U03"),auditTable);

audit=struct('table',auditTable,'csvFile',csvFile,'pngFile',pngFile,'mdFile',mdFile, ...
    'mapeVoltage_pct',mapeVoltage,'mapeAngle_pct',mapeAngle,'r2Angle',r2Angle, ...
    'r2VoltageQ',r2VoltageQ,'r2FrequencySpeed',r2FrequencySpeed);
end

function r2=fitR2(x,y)
x=x(:);y=y(:);p=polyfit(x,y,1);yh=polyval(p,x);
ssr=sum((y-yh).^2);sst=sum((y-mean(y)).^2);
r2=1-ssr/max(sst,eps);
end

function y=wrap180(x)
y=mod(x+180,360)-180;
end

function plotAudit(T,A,Qsteady,fileName)
f=figure('Visible','off','Color','w','Position',[80 80 1320 430]);
tl=tiledlayout(f,1,3,'TileSpacing','compact','Padding','compact');
iv=T.Category=="电压差";ia=T.Category=="相角差";ifr=T.Category=="频率差";
nexttile(tl);plot(T.DeltaU_pu(iv),A.Isim_peak_A(iv),'-o','LineWidth',1.5);hold on;
plot(T.DeltaU_pu(iv),A.Itheory_line_peak_A(iv),'--s','LineWidth',1.4);grid on;
xlabel('\DeltaU / pu');ylabel('I_{peak} / A');title('电压差：峰值电流');legend('PSB','线路R-L理论','Location','best');
nexttile(tl);plot(T.DeltaPhi_deg(ia),A.Isim_peak_A(ia),'-o','LineWidth',1.5);hold on;
plot(T.DeltaPhi_deg(ia),A.Itheory_line_peak_A(ia),'--s','LineWidth',1.4);grid on;
xlabel('\Delta\phi / deg');ylabel('I_{peak} / A');title('相角差：峰值电流');legend('PSB','线路R-L理论','Location','best');
nexttile(tl);yyaxis left;plot(T.Deltaf_Hz(ifr),A.Fpre_Hz(ifr)-50,'-o','LineWidth',1.5);ylabel('实测频差 / Hz');
yyaxis right;plot(T.Deltaf_Hz(ifr),T.DeltaOmegaMax_pu(ifr),'-s','LineWidth',1.5);ylabel('最大转速偏差 / pu');
grid on;xlabel('设定\Deltaf / Hz');title('频率差：设定复现与转速响应');
title(tl,'单机—无穷大系统：一阶理论与真实PSB结果误差审核','FontWeight','bold');
exportgraphics(f,fileName,'Resolution',180);close(f);
end

function writeAuditMarkdown(fileName,sourceFile,Zline,mapeV,mapeA,r2A,r2Q,r2F,maxUControlled,maxUFreq,maxF,maxP,I0,A)
fid=fopen(fileName,'w','n','UTF-8');
if fid<0,error('PSB:AuditWrite','无法写入审核文档。');end
cleanup=onCleanup(@()fclose(fid)); %#ok<NASGU>
fprintf(fid,'# 单机—无穷大系统：理论计算与PSB仿真误差审核\n\n');
fprintf(fid,'审核数据：`%s`。\n\n',sourceFile);
fprintf(fid,'## 结论\n\n');
fprintf(fid,'- 如果仍使用“断路器两侧电压相量差 / 线路R-L阻抗”的最简单公式比较**绝对峰值**，误差确实较大：电压非零工况MAPE为 **%.1f%%**，相角非零工况MAPE为 **%.1f%%**。\n',mapeV,mapeA);
fprintf(fid,'- 电压差和相角差两类工况的合闸前电压设定误差不超过 **%.4f%%**；频率工况因转速改变感应电势，出现最高 **%.4f%%** 的电压交叉耦合。最大频率误差约 **%.4f Hz**，最大合闸相角误差约 **%.3f°**。\n',maxUControlled,maxUFreq,maxF,maxP);
fprintf(fid,'- 理论趋势仍然成立：相角指标 `2sin(|Delta phi|/2)` 与PSB冲击电流的线性拟合 `R^2=%.4f`；电压差与稳态无功拟合 `R^2=%.4f`；`|Delta f|` 与最大转速偏差拟合 `R^2=%.4f`。\n',r2A,r2Q,r2F);
fprintf(fid,'- 理想同期的理论相量压差为0，因此不能计算百分误差；PSB仍有 **%.2f A** 峰值，应作为模型残余暂态/运行点偏差报告绝对值。\n\n',I0);
fprintf(fid,'## 使用的理论公式\n\n');
fprintf(fid,'线路阻抗 `|Z|=sqrt(R^2+(2*pi*f*L)^2)=%.6f ohm`，其中 `R=0.08 ohm`、`L=6 mH`、`f=50 Hz`。\n\n',Zline);
fprintf(fid,'`I_peak = sqrt(2) * |E-U| / (sqrt(3)*|Z|)`。该式把发电机端等效为刚性正弦电压源，只保留外部线路R-L。\n\n');
fprintf(fid,'## 误差为什么会较大\n\n');
fprintf(fid,'1. **等值阻抗不完整**：简单公式只使用并网线路阻抗，没有计入同步机次暂态电抗、定子电阻和阻尼绕组。\n');
fprintf(fid,'2. **理论源是刚性电压源，PSB同步机不是**：合闸后端电压、磁链、电磁转矩和转速同时变化，电压差不会按理论假设保持不变。\n');
fprintf(fid,'3. **峰值含非周期分量**：仿真的最大瞬时相电流受合闸时刻、直流偏置和三相暂态影响；相量公式给出的只是对称正弦分量量级。\n');
fprintf(fid,'4. **理想工况仍有残余运行点电流**：励磁设定、损耗和同步机内部状态并非严格的零功率潮流解，所以理论0 A与仿真%.2f A不能用百分误差表达。\n',I0);
fprintf(fid,'5. **频差工况不能用静态相量公式评价**：频差在合闸瞬间可令相角为0，此时静态公式仍给0 A；随后出现的功率/转速振荡必须用摆动方程或完整动态模型比较。\n');
fprintf(fid,'6. **正负工况不完全对称**：定子电阻、损耗、励磁运行点、磁链初值和电磁转矩方向会造成正负电压差、正负相角差的峰值不对称。\n\n');
fprintf(fid,'7. **频率与电压存在物理耦合**：保持励磁电压不变时，转速变化会改变空载感应电势；当前 `Delta f=±0.5 Hz` 工况约伴随 `Delta U=±1%%`。若要求严格的单变量频差试验，需要同步补偿励磁参考值。\n\n');
fprintf(fid,'## 代表性绝对峰值比较\n\n');
fprintf(fid,'| 工况 | 线路R-L理论/A | PSB/A | 相对误差 |\n|---|---:|---:|---:|\n');
ids=["U01","U05","P01","P02","P06","P07"];
for k=1:numel(ids)
    row=A(A.CaseID==ids(k),:);
    fprintf(fid,'| %s | %.2f | %.2f | %+.1f%% |\n',row.Case,row.Itheory_line_peak_A,row.Isim_peak_A,row.Error_pct);
end
fprintf(fid,'\n## 报告使用建议\n\n');
fprintf(fid,'- 不再使用旧 `psb_theory_vs_simulation.csv` 中的百分误差，尤其不能引用理论值为0时产生的巨大伪误差。\n');
fprintf(fid,'- 报告应写成“理论趋势得到验证，但一阶公式对瞬时峰值只提供量级估计”，同时给出本审核表中的MAPE和R²。\n');
fprintf(fid,'- 若必须进一步降低数值误差，应建立包含同步机次暂态电抗和直流偏置系数的等值模型，并统一比较对象为首周波交流对称分量RMS，而不是最大瞬时值。\n');
end
