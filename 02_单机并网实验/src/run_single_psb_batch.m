function summary = run_single_psb_batch(varargin)
%RUN_SINGLE_PSB_BATCH 批量执行课程要求的19组单机PSB并网工况。
% 输出按时间戳归档完整MAT、指标CSV和汇总图，不覆盖历史结果。

projectRoot = fileparts(fileparts(mfilename('fullpath')));
p=inputParser;
addParameter(p,'CloseTime',0.20,@(x)isnumeric(x)&&isscalar(x)&&x>0);
addParameter(p,'StopTime',0.50,@(x)isnumeric(x)&&isscalar(x)&&x>0);
addParameter(p,'OutputRoot',fullfile(projectRoot,'results','live_batches'),@(x)ischar(x)||isstring(x));
addParameter(p,'ProgressFcn',[],@(x)isempty(x)||isa(x,'function_handle'));
addParameter(p,'StopFcn',[],@(x)isempty(x)||isa(x,'function_handle'));
parse(p,varargin{:}); opt=p.Results;
if opt.StopTime<=opt.CloseTime
    error('PSB:InvalidTime','StopTime必须晚于CloseTime。');
end

cases=buildCases();
stamp=char(datetime('now','Format','yyyyMMdd_HHmmss'));
outputDir=fullfile(char(opt.OutputRoot),stamp);
if ~exist(outputDir,'dir'),mkdir(outputDir);end

results=struct([]);
rows=cell(numel(cases),1);
completed=0;canceled=false;
for k=1:numel(cases)
    if ~isempty(opt.ProgressFcn),opt.ProgressFcn(k-1,numel(cases),cases(k));end
    if ~isempty(opt.StopFcn)&&opt.StopFcn()
        canceled=true;break;
    end
    oneResult=run_single_psb_case(cases(k).du,cases(k).df,cases(k).phi,opt.CloseTime, ...
        'StopTime',opt.StopTime,'SaveResult',false,'CaseName',cases(k).name);
    if k==1,results=oneResult;else,results(k,1)=oneResult;end
    m=oneResult.metrics;
    rows{k}=table(string(cases(k).id),string(cases(k).category),string(cases(k).name), ...
        m.DeltaU_pu,m.Deltaf_Hz,m.DeltaPhi_deg,m.tClose_s,m.I_peak_A,m.I_rms_peak_A, ...
        m.P_peak_pu,m.Q_peak_pu,m.Te_peak_pu,m.DeltaOmegaMax_pu,m.SettlingTime_s,m.SimulationWallTime_s, ...
        'VariableNames',{'CaseID','Category','Case','DeltaU_pu','Deltaf_Hz','DeltaPhi_deg','tClose_s', ...
        'I_peak_A','I_rms_peak_A','P_peak_pu','Q_peak_pu','Te_peak_pu','DeltaOmegaMax_pu', ...
        'SettlingTime_s','SimulationWallTime_s'});
    completed=k;
end
if completed==0
    error('PSB:BatchCanceledBeforeStart','批量仿真在首个工况开始前停止。');
end
cases=cases(1:completed);results=results(1:completed);metrics=vertcat(rows{1:completed});
if ~isempty(opt.ProgressFcn),opt.ProgressFcn(completed,numel(rows),cases(end));end

if canceled
    matFile=fullfile(outputDir,'PSB_部分工况结果.mat');
    csvFile=fullfile(outputDir,'PSB_部分工况指标.csv');
    plotFile=fullfile(outputDir,'PSB_部分工况趋势.png');
else
    matFile=fullfile(outputDir,'PSB_19工况完整结果.mat');
    csvFile=fullfile(outputDir,'PSB_19工况指标汇总.csv');
    plotFile=fullfile(outputDir,'PSB_19工况趋势汇总.png');
end
save(matFile,'cases','results','metrics','-v7.3');
writetable(metrics,csvFile,'Encoding','UTF-8');
plotSummary(metrics,plotFile);

summary=struct('outputDir',outputDir,'matFile',matFile,'csvFile',csvFile, ...
    'plotFile',plotFile,'metrics',metrics,'results',results, ...
    'completedCases',completed,'totalCases',numel(rows),'canceled',canceled);
end

function cases=buildCases()
cases=struct('id',{},'category',{},'name',{},'du',{},'df',{},'phi',{});
u=[-0.10 -0.05 0 0.05 0.10];
f=[-0.5 -0.2 -0.1 0 0.1 0.2 0.5];
ph=[-20 -10 0 5 10 20 30];
for k=1:numel(u)
    cases(end+1)=makeCase(sprintf('U%02d',k),'电压差',sprintf('ΔU=%+.0f%%',100*u(k)),u(k),0,0); %#ok<AGROW>
end
for k=1:numel(f)
    cases(end+1)=makeCase(sprintf('F%02d',k),'频率差',sprintf('Δf=%+.1f Hz',f(k)),0,f(k),0); %#ok<AGROW>
end
for k=1:numel(ph)
    cases(end+1)=makeCase(sprintf('P%02d',k),'相角差',sprintf('Δφ=%+.0f°',ph(k)),0,0,ph(k)); %#ok<AGROW>
end
end

function c=makeCase(id,category,name,du,df,phi)
c=struct('id',id,'category',category,'name',name,'du',du,'df',df,'phi',phi);
end

function plotSummary(T,fileName)
f=figure('Visible','off','Color','w','Position',[80 80 1320 760]);
tl=tiledlayout(f,2,3,'TileSpacing','compact','Padding','compact');
groups={'电压差','频率差','相角差'};
xNames={'DeltaU_pu','Deltaf_Hz','DeltaPhi_deg'};
xLabels={'ΔU / pu','Δf / Hz','Δφ / deg'};
for k=1:3
    idx=T.Category==groups{k};x=T.(xNames{k})(idx);
    nexttile(tl,k);plot(x,T.I_peak_A(idx),'-o','LineWidth',1.5);grid on;
    xlabel(xLabels{k});ylabel('I_{peak} / A');title([groups{k} '—冲击电流']);
    nexttile(tl,k+3);plot(x,T.P_peak_pu(idx),'-o','LineWidth',1.4);hold on;
    plot(x,T.Q_peak_pu(idx),'-s','LineWidth',1.4);grid on;
    xlabel(xLabels{k});ylabel('峰值 / pu');legend('P_{peak}','Q_{peak}','Location','best');
    title([groups{k} '—功率响应']);
end
title(tl,'单机—无穷大系统：19组真实PSB并网工况','FontWeight','bold');
exportgraphics(f,fileName,'Resolution',180);close(f);
end
