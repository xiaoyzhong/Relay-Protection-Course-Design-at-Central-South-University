%% 题目八：基于 Specialized Power Systems（原 PSB）的发电机并网仿真
% 所有电气元件均来自 powerlib。运行后生成 psb_generator_sync_demo.slx。
clear; clc; close all;

projectRoot=fileparts(fileparts(mfilename('fullpath')));
modelDir=fullfile(projectRoot,'models'); resultDir=fullfile(projectRoot,'results');
if ~exist(modelDir,'dir'),mkdir(modelDir);end
if ~exist(resultDir,'dir'),mkdir(resultDir);end
previousFolder=pwd; folderCleanup=onCleanup(@()cd(previousFolder)); %#ok<NASGU>
cd(modelDir);
mdl = 'psb_generator_sync_demo';
Ts = 5e-5; tEnd = 0.50; tClose = 0.20;
build_psb_model(mdl,Ts,tEnd,tClose);

% PSB同步机内部转子角与三相电源的相角零点定义不同。
% 先在断路器断开时测量两侧基波，自动校准“完全同期”的幅值和相角参考。
set_param([mdl '/同步发电机'],'InitialConditions','[0 0 0 0 0 0 0 0 1]');
set_param([mdl '/励磁电压Vf'],'Value','1');
cal = sim(mdl,'StopTime','0.19','ReturnWorkspaceOutputs','on');
cvG = cal.get('Vgen_psb'); cvE = cal.get('Vgrid_psb');
CG = fundamental(cvG.Time,cvG.Data(:,1),50,0.14,0.19);
CE = fundamental(cvE.Time,cvE.Data(:,1),50,0.14,0.19);
phaseCorrection = rad2deg(angle(CG/CE));
voltageCorrection = abs(CG/CE);
set_param([mdl '/无穷大电网'],'PhaseAngle',num2str(phaseCorrection,12));
set_param([mdl '/无穷大电网'],'Voltage',num2str(10.5e3*voltageCorrection,12));
fprintf('PSB合闸前自动同期标定：电网相角 %.3f deg，电压 %.2f V\n', ...
    phaseCorrection,10.5e3*voltageCorrection);

% InitialConditions = [转速偏差 相角 ia ib ic pha phb phc Vf]
cases = [ ...
 struct('name','完全匹配','Vf',1.00,'df',0.0,'angle',0); ...
 struct('name','电压偏高+10%','Vf',1.10,'df',0.0,'angle',0); ...
 struct('name','电压偏低-10%','Vf',0.90,'df',0.0,'angle',0); ...
 struct('name','频率偏高+0.5Hz','Vf',1.00,'df',0.5,'angle',0); ...
 struct('name','频率偏低-0.5Hz','Vf',1.00,'df',-0.5,'angle',0); ...
 struct('name','初相位滞后20deg','Vf',1.00,'df',0.0,'angle',20); ...
 struct('name','初相位超前20deg','Vf',1.00,'df',0.0,'angle',-20)];

results = struct([]);
for k=1:numel(cases)
    slip = cases(k).df/50;
    ic = sprintf('[%.12g %.12g 0 0 0 0 0 0 %.12g]', ...
        slip,cases(k).angle,cases(k).Vf);
    set_param([mdl '/同步发电机'],'InitialConditions',ic);
    set_param([mdl '/励磁电压Vf'],'Value',num2str(cases(k).Vf));
    simOut = sim(mdl,'StopTime',num2str(tEnd),'ReturnWorkspaceOutputs','on');
    results(k).caseInfo = cases(k); %#ok<SAGROW>
    results(k).Iabc = simOut.get('Iabc_psb');
    results(k).Vgen = simOut.get('Vgen_psb');
    results(k).Vgrid = simOut.get('Vgrid_psb');
    post = results(k).Iabc.Time >= tClose;
    cur = results(k).Iabc.Data(post,:);
    results(k).peakCurrent_A = max(abs(cur),[],'all');
    deltaMax = deg2rad(abs(cases(k).angle)) + 2*pi*abs(cases(k).df)*(tEnd-tClose);
    vb = 10.5e3*voltageCorrection;
    ea = vb*cases(k).Vf;
    deltaVph = sqrt(ea^2+vb^2-2*ea*vb*cos(deltaMax))/sqrt(3);
    Zline = hypot(0.08,2*pi*50*6e-3);
    results(k).theoryPeak_A = sqrt(2)*deltaVph/Zline;
    results(k).relativeError_pct = 100*(results(k).peakCurrent_A-results(k).theoryPeak_A)/max(results(k).theoryPeak_A,1e-9);
    fprintf('%d) %-26s PSB并网峰值电流 = %.1f A\n', ...
        k,cases(k).name,results(k).peakCurrent_A);
end
save('psb_generator_sync_results.mat','cases','results','Ts','tEnd','tClose');
plot_psb_results(results,tClose,tEnd);
write_comparison(results);
save_system(mdl,[mdl '.slx']);
fprintf('\nPSB模型与结果已生成：%s.slx、psb_generator_sync_results.png\n',mdl);

% 将数据和图片集中到results，模型只保留在models。
resultFiles={'psb_generator_sync_results.mat','psb_generator_sync_results.png', ...
             'psb_theory_vs_simulation.csv','psb_theory_vs_simulation.png'};
for fileIndex=1:numel(resultFiles)
    sourceFile=fullfile(modelDir,resultFiles{fileIndex});
    if exist(sourceFile,'file'),movefile(sourceFile,fullfile(resultDir,resultFiles{fileIndex}),'f');end
end

function build_psb_model(mdl,Ts,tEnd,tClose)
if bdIsLoaded(mdl), close_system(mdl,0); end
if exist([mdl '.slx'],'file'), delete([mdl '.slx']); end
new_system(mdl); open_system(mdl);
set_param(mdl,'SolverType','Variable-step','Solver','ode23tb', ...
    'MaxStep',num2str(Ts),'StopTime',num2str(tEnd));

% PSB 核心模块
add_block('powerlib/powergui',[mdl '/powergui'], ...
    'SimulationMode','Continuous','DisableRonSwitches','off', ...
    'DisableSnubberDevices','off', ...
    'Position',[45 35 145 70]);
add_block('powerlib/Machines/Synchronous Machine pu Standard',[mdl '/同步发电机'], ...
    'NominalParameters','[10e6 10.5e3 50]', ...
    'SetSaturation','off','MechanicalLoad','Mechanical power Pm', ...
    'InitialConditions','[0 0 0 0 0 0 0 0 1]', ...
    'Position',[70 185 205 305]);
add_block('simulink/Sources/Constant',[mdl '/机械功率Pm'], ...
    'Value','0','Position',[25 175 55 205]);
add_block('simulink/Sources/Constant',[mdl '/励磁电压Vf'], ...
    'Value','1','Position',[25 235 55 265]);

add_block('powerlib/Measurements/Three-Phase V-I Measurement',[mdl '/发电机端VI测量'], ...
    'VoltageMeasurement','phase-to-ground','CurrentMeasurement','yes', ...
    'Position',[260 190 320 300]);
add_block('powerlib/Elements/Three-Phase Series RLC Branch',[mdl '/并网线路RL'], ...
    'BranchType','RL','Resistance','0.08','Inductance','6e-3', ...
    'Position',[370 195 455 295]);
add_block('powerlib/Elements/Three-Phase Parallel RLC Branch',[mdl '/数值阻尼支路'], ...
    'BranchType','R','Resistance','1e6','Position',[370 90 455 155]);
add_block('powerlib/Elements/Three-Phase Breaker',[mdl '/并网断路器'], ...
    'InitialState','open','SwitchTimes',sprintf('[%.12g]',tClose), ...
    'External','off','BreakerResistance','0.001', ...
    'SnubberResistance','1e6','SnubberCapacitance','inf', ...
    'Position',[510 190 585 300]);
add_block('powerlib/Measurements/Three-Phase V-I Measurement',[mdl '/电网端VI测量'], ...
    'VoltageMeasurement','phase-to-ground','CurrentMeasurement','yes', ...
    'Position',[635 190 695 300]);
add_block('powerlib/Electrical Sources/Three-Phase Source',[mdl '/无穷大电网'], ...
    'InternalConnection','Yg','Voltage','10.5e3','PhaseAngle','0', ...
    'Frequency','50','NonIdealSource','off','Position',[755 190 870 300]);

% Simulink测量输出
add_block('simulink/Sinks/Scope',[mdl '/三相并网电流Scope'], ...
    'Position',[370 350 495 395]);
add_block('simulink/Sinks/Scope',[mdl '/两侧三相电压Scope'], ...
    'NumInputPorts','2','Position',[635 350 760 410]);
add_block('simulink/Sinks/To Workspace',[mdl '/Iabc输出'], ...
    'VariableName','Iabc_psb','SaveFormat','Timeseries','Position',[370 430 495 465]);
add_block('simulink/Sinks/To Workspace',[mdl '/Vgen输出'], ...
    'VariableName','Vgen_psb','SaveFormat','Timeseries','Position',[635 440 760 475]);
add_block('simulink/Sinks/To Workspace',[mdl '/Vgrid输出'], ...
    'VariableName','Vgrid_psb','SaveFormat','Timeseries','Position',[790 440 915 475]);

% 物理三相端口连线（端口句柄连接，避免中文模型中的端口编号歧义）
M=get_param([mdl '/同步发电机'],'PortHandles');
VG=get_param([mdl '/发电机端VI测量'],'PortHandles');
RL=get_param([mdl '/并网线路RL'],'PortHandles');
DR=get_param([mdl '/数值阻尼支路'],'PortHandles');
BR=get_param([mdl '/并网断路器'],'PortHandles');
VE=get_param([mdl '/电网端VI测量'],'PortHandles');
GS=get_param([mdl '/无穷大电网'],'PortHandles');
for q=1:3
    add_line(mdl,M.RConn(q),VG.LConn(q));
    add_line(mdl,VG.RConn(q),RL.LConn(q));
    add_line(mdl,RL.RConn(q),BR.LConn(q));
    add_line(mdl,VG.RConn(q),DR.LConn(q));
    add_line(mdl,DR.RConn(q),BR.LConn(q));
    add_line(mdl,BR.RConn(q),VE.LConn(q));
    add_line(mdl,VE.RConn(q),GS.RConn(q));
end
add_line(mdl,'机械功率Pm/1','同步发电机/1');
add_line(mdl,'励磁电压Vf/1','同步发电机/2');
add_line(mdl,'发电机端VI测量/2','三相并网电流Scope/1','autorouting','on');
add_line(mdl,'发电机端VI测量/2','Iabc输出/1','autorouting','on');
add_line(mdl,'发电机端VI测量/1','两侧三相电压Scope/1','autorouting','on');
add_line(mdl,'发电机端VI测量/1','Vgen输出/1','autorouting','on');
add_line(mdl,'电网端VI测量/1','两侧三相电压Scope/2','autorouting','on');
add_line(mdl,'电网端VI测量/1','Vgrid输出/1','autorouting','on');

Simulink.Annotation(mdl,sprintf([ ...
    '题目八：基于 Specialized Power Systems（PSB）的同步发电机并网模型\n' ...
    '10 MVA / 10.5 kV / 50 Hz，同步机—VI测量—线路RL—三相断路器—无穷大电网\n' ...
    '断路器 %.2f s 合闸；双击 Scope 查看真实PSB电气量'],tClose));
save_system(mdl,[mdl '.slx']);
end

function plot_psb_results(r,tClose,tEnd)
f=figure('Color','w','Position',[80 50 1200 800]);
for k=1:min(numel(r),4)
    subplot(2,2,k);
    plot(r(k).Iabc.Time,r(k).Iabc.Data,'LineWidth',0.75); grid on; hold on;
    xline(tClose,'k--','合闸','LabelVerticalAlignment','bottom');
    xlim([max(0,tClose-0.04) tEnd]); xlabel('时间 / s'); ylabel('并网电流 / A');
    title(sprintf('%s：I_{peak}=%.1f A',r(k).caseInfo.name,r(k).peakCurrent_A));
    legend('i_a','i_b','i_c','Location','best');
end
sgtitle('PSB同步发电机并网：不同同期条件下的三相电流');
exportgraphics(f,'psb_generator_sync_results.png','Resolution',180);
end

function C = fundamental(t,x,f,t1,t2)
idx=t>=t1 & t<=t2;
tt=t(idx); xx=x(idx); w=2*pi*f;
% 非等步长 ode23tb 数据用梯形积分求基波复系数
C=2/(tt(end)-tt(1))*trapz(tt,xx.*exp(-1j*w*tt));
end

function write_comparison(r)
simPeak=[r.peakCurrent_A]'; theory=[r.theoryPeak_A]'; err=[r.relativeError_pct]';
caseName=string(arrayfun(@(x)x.caseInfo.name,r,'UniformOutput',false))';
T=table(caseName,simPeak,theory,err,'VariableNames', ...
    {'工况','PSB峰值电流_A','理论近似峰值_A','相对误差_pct'});
writetable(T,'psb_theory_vs_simulation.csv','Encoding','UTF-8');
disp(T);
f=figure('Color','w','Position',[100 100 1100 520]);
bar([simPeak theory]); grid on; set(gca,'XTick',1:numel(r),'XTickLabel',caseName);
xlabel('并网条件'); ylabel('峰值电流 / A');
legend('PSB仿真','理论近似','Location','northwest');
title('理论计算与 PSB 仿真结果比较'); xtickangle(25);
exportgraphics(f,'psb_theory_vs_simulation.png','Resolution',180);
end
