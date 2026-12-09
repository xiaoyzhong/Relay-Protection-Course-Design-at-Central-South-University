function summary=run_theory_simulation_comparison()
% 发电机并网课程设计：理论分析与仿真结果统一对比。
% 理论模型均为课程设计级近似，并在结果表中明确区分解析值与仿真值。
root=ieee9_project_root(); courseRoot=fileparts(root);
outDir=ieee9_results_dir('04_理论与仿真对比');

%% 1. 单机PSB：相量压差/等值阻抗与仿真峰值比较
singleFile=fullfile(courseRoot,'02_单机并网实验','results','psb_generator_sync_results.mat');
assert(exist(singleFile,'file')==2,'缺少单机PSB结果：%s',singleFile);
S=load(singleFile,'cases','results','tClose');
Sbase=10e6; VbaseLL=10.5e3; f=50;
Zbase=VbaseLL^2/Sbase; Rs=0.037875*Zbase; Xdpp=0.23*Zbase;
Rline=0.08; Xline=2*pi*f*6e-3;
Zline=Rline+1i*Xline; Zextended=(Rline+Rs)+1i*(Xline+Xdpp);
n=numel(S.results); rows=cell(n,1);
for k=1:n
    r=S.results(k); vg=phasor_before(r.Vgen,S.tClose,f); vs=phasor_before(r.Vgrid,S.tClose,f);
    dV=abs(vg-vs); iLine=dV/abs(Zline); iExtended=dV/abs(Zextended);
    if iExtended<10, rel=NaN; else, rel=100*(r.peakCurrent_A-iExtended)/iExtended; end
    rows{k}=struct('Case',string(r.caseInfo.name),'DeltaU_pu',r.caseInfo.Vf-1, ...
      'DeltaF_Hz',r.caseInfo.df,'DeltaPhi_deg',r.caseInfo.angle, ...
      'MeasuredVoltagePhasorDifference_Vpeak',dV,'TheoryLineOnly_Ipeak_A',iLine, ...
      'TheoryWithXdpp_Ipeak_A',iExtended,'PSB_Ipeak_A',r.peakCurrent_A, ...
      'ExtendedTheoryError_pct',rel);
end
Tsingle=struct2table(vertcat(rows{:}));
writetable(Tsingle,fullfile(outDir,'single_machine_theory_vs_psb.csv'),'Encoding','UTF-8');

%% 2. IEEE9：三条基本规律与仿真趋势拟合
metricFile=fullfile(ieee9_results_dir('02_同期与控制'),'ieee9_controlled_case_metrics.csv');
T=readtable(metricFile,'TextType','string');
ideal=T(T.Group=="Voltage" & abs(T.Delta_U_pu)<1e-12,:);
I0=ideal.I_peak_A(1);

Tp=T(T.Group=="Phase",:); xphi=2*sind(abs(Tp.Delta_phi_deg)/2);
[Kphi,predPhi,R2phi]=fit_with_intercept(xphi,Tp.I_peak_A,I0);
phaseTheory=table(Tp.Delta_phi_deg,Tp.I_peak_A,predPhi,xphi, ...
 'VariableNames',{'Delta_phi_deg','Simulation_Ipeak_A','TheoryTrend_Ipeak_A','TwoSinHalfDelta'});
writetable(phaseTheory,fullfile(outDir,'ieee9_phase_theory_vs_simulation.csv'));

Tf=T(T.Group=="Frequency",:); xf=abs(Tf.Delta_f_Hz);
[Kf,predF,R2f]=fit_with_intercept(xf,Tf.omega_dev_max_pu,0);
freqTheory=table(Tf.Delta_f_Hz,Tf.omega_dev_max_pu,predF,360*Tf.Delta_f_Hz, ...
 'VariableNames',{'Delta_f_Hz','SimulationOmegaDeviation_pu','LinearTheoryTrend_pu','OneSecondAngleDrift_deg'});
writetable(freqTheory,fullfile(outDir,'ieee9_frequency_theory_vs_simulation.csv'));

[voltageTheory,Ku,R2u]=signed_voltage_reactive_study();
writetable(voltageTheory,fullfile(outDir,'ieee9_voltage_theory_vs_simulation.csv'));

%% 3. 暂态稳定：故障持续时间与最大功角差
stabilityFile=fullfile(ieee9_results_dir('03_暂态稳定性'),'ieee9_bus5_fault_stability.csv');
Tstab=readtable(stabilityFile,'TextType','string');
writetable(Tstab,fullfile(outDir,'stability_theory_interpretation.csv'));
stableDur=Tstab.FaultDuration_s(Tstab.Stable~=0); unstableDur=Tstab.FaultDuration_s(Tstab.Stable==0);
if isempty(stableDur),cctLower=NaN;else,cctLower=max(stableDur);end
if isempty(unstableDur),cctUpper=NaN;else,cctUpper=min(unstableDur);end

%% 4. 绘图
plot_single(Tsingle,outDir); plot_ieee9(voltageTheory,Tf,predF,Tp,predPhi,Tstab,outDir);

summary=table(Kphi,R2phi,Kf,R2f,Ku,R2u,cctLower,cctUpper, ...
 'VariableNames',{'PhaseTrendGain_A','PhaseTrend_R2','FrequencyTrendGain','FrequencyTrend_R2', ...
 'VoltageQTrendGain','VoltageQTrend_R2','CCT_Lower_s','CCT_Upper_s'});
writetable(summary,fullfile(outDir,'theory_simulation_summary.csv'));
save(fullfile(outDir,'theory_simulation_comparison.mat'),'Tsingle','phaseTheory','freqTheory','voltageTheory','Tstab','summary');
write_report(outDir,Zbase,Zline,Zextended,summary,Tsingle);
disp(summary);
end

function C=phasor_before(ts,tc,f)
% 在合闸前最后一个基波周期内计算峰值复相量。
t=ts.Time(:); x=ts.Data(:,1); t1=tc-1/f; ix=t>=t1 & t<tc;
tt=t(ix); xx=x(ix); C=2/(tt(end)-tt(1))*trapz(tt,xx.*exp(-1i*2*pi*f*tt));
end

function [K,pred,R2]=fit_with_intercept(x,y,b)
x=x(:);y=y(:);K=max(0,(x'*(y-b))/max(x'*x,eps));pred=b+K*x;
R2=1-sum((y-pred).^2)/max(sum((y-mean(y)).^2),eps);
end

function [Tv,K,R2]=signed_voltage_reactive_study()
% 重新运行5个电压工况，提取并网后有符号稳态Q，避免绝对峰值丢失方向。
mdl='IEEE9_SynchronousGridConnection_Phasor';load_system(ieee9_model_file(mdl));p=ieee9_parameters();
ic0=str2num(get_param([mdl '/G1'],'InitialConditions')); %#ok<ST2NM>
vf0=str2double(get_param([mdl '/G1_Vf'],'Value'));du=[-0.10 -0.05 0 0.05 0.10]';q=zeros(size(du));
ic=ic0;ic(1)=0;ic(2)=ic0(2)+40;set_param([mdl '/G1'],'InitialConditions',mat2str(ic,8));set_param([mdl '/Wref_G1'],'Value','1');
for k=1:numel(du)
 set_param([mdl '/G1_Vf'],'Value',num2str(vf0*1.118*(1+du(k)),12));
 out=sim(mdl,'StopTime','1.2','ReturnWorkspaceOutputs','on');m=out.get('G1_m');qs=m.Output_reactive_power__Qeo__pu_;
 q(k)=mean(qs.Data(qs.Time>=1.10 & qs.Time<=1.20));
end
coef=polyfit(du,q,1);K=coef(1);pred=polyval(coef,du);R2=1-sum((q-pred).^2)/sum((q-mean(q)).^2);
Tv=table(du,q,pred,'VariableNames',{'Delta_U_pu','SimulationSignedQsteady_pu','LinearTheoryTrendQ_pu'});
set_param([mdl '/G1'],'InitialConditions',mat2str(ic0,8));set_param([mdl '/G1_Vf'],'Value',num2str(vf0,12));close_system(mdl,0);
end

function plot_single(T,outDir)
f=figure('Color','w','Position',[80 80 1100 620]);x=1:height(T);
bar(x,[T.TheoryLineOnly_Ipeak_A T.TheoryWithXdpp_Ipeak_A T.PSB_Ipeak_A]);grid on;
set(gca,'XTick',x,'XTickLabel',T.Case,'XTickLabelRotation',20);ylabel('Peak current / A');
legend('线路阻抗理论','计及X_d''''理论','PSB仿真','Location','northwest');
title('单机并网冲击电流：解析近似与PSB仿真');
exportgraphics(f,fullfile(outDir,'single_machine_theory_vs_psb.png'),'Resolution',180);close(f);
end

function plot_ieee9(Tv,Tf,pF,Tp,pP,Ts,outDir)
f=figure('Color','w','Position',[70 50 1200 780]);
subplot(2,2,1);plot(Tv.Delta_U_pu,Tv.SimulationSignedQsteady_pu,'ko','MarkerFaceColor','w');hold on;plot(Tv.Delta_U_pu,Tv.LinearTheoryTrendQ_pu,'k--');grid on;xlabel('Delta U / pu');ylabel('Signed steady Q / pu');legend('Simulation','Linear theory trend');title('Voltage mismatch and reactive power');
subplot(2,2,2);plot(Tf.Delta_f_Hz,Tf.omega_dev_max_pu,'ko');hold on;plot(Tf.Delta_f_Hz,pF,'k--');grid on;xlabel('Delta f / Hz');ylabel('Max speed deviation / pu');legend('Simulation','|Delta f| trend');title('Frequency mismatch and speed');
subplot(2,2,3);plot(Tp.Delta_phi_deg,Tp.I_peak_A,'ko');hold on;plot(Tp.Delta_phi_deg,pP,'k--');grid on;xlabel('Delta phi / deg');ylabel('I peak / A');legend('Simulation','2sin(|Delta phi|/2) trend');title('Phase mismatch and closing current');
subplot(2,2,4);plot(Ts.FaultDuration_s,Ts.MaxRotorAngleSpread_deg,'ks-','LineWidth',1.2);yline(180,'k--','Loss-of-synchronism criterion');grid on;xlabel('Fault duration / s');ylabel('Maximum rotor-angle spread / deg');title('Fault duration and transient stability');
sgtitle('IEEE 9-bus: basic theory and simulation comparison');
exportgraphics(f,fullfile(outDir,'ieee9_basic_theory_vs_simulation.png'),'Resolution',180);close(f);
end

function write_report(outDir,Zb,Zl,Ze,S,T)
file=fullfile(outDir,'理论与仿真比较结论.md');fid=fopen(file,'w','n','UTF-8');c=onCleanup(@()fclose(fid)); %#ok<NASGU>
fprintf(fid,'# 理论与仿真比较结论\n\n');
fprintf(fid,'## 单机并网等值\n\n系统基准阻抗为 %.4f Ω；线路等值阻抗幅值为 %.4f Ω；计及同步机次暂态电抗后的扩展等值阻抗幅值为 %.4f Ω。\n\n',Zb,abs(Zl),abs(Ze));
fprintf(fid,'解析关系为 `i(0+)≈|E-U|/|Zeq|`。线路阻抗模型通常高估电流；加入 `Xd''''` 后量级更接近PSB，但仍不能描述直流分量、阻尼绕组、断路器离散合闸时刻和控制动态。\n\n');
fprintf(fid,'完全匹配工况仍有 %.2f A峰值，因此该值应解释为模型初始化和机器内部暂态残差，不能用“理论值为0”计算百分误差。\n\n',T.PSB_Ipeak_A(1));
fprintf(fid,'## IEEE9基本规律\n\n- 相角差理论：压差幅值与 `2sin(|Delta phi|/2)` 成正比，趋势拟合R²=%.3f。\n',S.PhaseTrend_R2);
fprintf(fid,'- 频率差理论：每秒相角漂移为 `360 Delta f` 度，最大速度偏差与 `|Delta f|` 的趋势拟合R²=%.3f。\n',S.FrequencyTrend_R2);
fprintf(fid,'- 电压差理论：小扰动下无功交换近似与电压差成正比；受潮流方向和励磁非线性影响，当前绝对峰值趋势拟合R²=%.3f。\n',S.VoltageQTrend_R2);
fprintf(fid,'- 暂态稳定：故障期间电磁功率下降、转子加速，清除越晚功角分离越严重。当前CCT位于%.3f—%.3f s。\n\n',S.CCT_Lower_s,S.CCT_Upper_s);
fprintf(fid,'## 使用边界\n\n理论曲线用于解释趋势和数量级，PSB/相量仿真用于体现机器、网络与控制的综合动态。两者不应被描述为必须完全重合。\n');
end
