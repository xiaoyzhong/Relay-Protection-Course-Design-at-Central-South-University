function fig = grid_sync_bench_demo()
%GRID_SYNC_BENCH_DEMO 发电机并网试验台交互演示。
% 支持教学近似、真实MAT结果回放和实时Simulink/PSB仿真三种数据源。
% 实时模式直接调用现有单机—无穷大系统模型，不重建或替换电气拓扑。

%% 颜色与基本参数
c.bg       = [0.935 0.948 0.958];
c.panel    = [1.000 1.000 1.000];
c.panel2   = [0.970 0.980 0.988];
c.grid     = [0.68 0.74 0.79];
c.text     = [0.06 0.13 0.18];
c.muted    = [0.38 0.47 0.54];
c.scopeText= [0.82 0.88 0.92];
c.ink      = [0.06 0.13 0.18];
c.inkMuted = [0.34 0.43 0.49];
c.blue     = [0.06 0.43 0.74];
c.cyan     = [0.00 0.57 0.66];
c.green    = [0.12 0.64 0.35];
c.yellow   = [0.93 0.62 0.08];
c.red      = [0.82 0.16 0.15];
c.orange   = [0.92 0.40 0.10];

nominalVoltage_kV = 10.5;
gridFrequency_Hz = 50;
frameStep = 0.04;
sampleStep = 5e-4;
scopeWindow = 3.0;
teachingElectricalWindow = 0.20; % 50 Hz下显示约10个周波，避免波形挤成色块
teachingTrendWindow = 3.0;        % 频率、功率和机械量保留慢动态观察窗口
simulationEnd = 8.0;

demoRoot = fileparts(mfilename('fullpath'));
projectRoot = fileparts(demoRoot);
singleBatchRoot = fullfile(projectRoot,'02_单机并网实验','results','live_batches');
singleResultFile = locateLatestBatchFile(singleBatchRoot);
activeResultDir = fileparts(singleResultFile);
batchMetricsFile = fullfile(activeResultDir,'PSB_19工况指标汇总.csv');
enhancedComparisonFile = fullfile(activeResultDir,'单机PSB_增强理论首周波RMS比较.csv');
singleSourceDir = fullfile(projectRoot,'02_单机并网实验','src');
singleModelFile = fullfile(projectRoot,'02_单机并网实验','models','psb_generator_sync_demo.slx');
ieee9ResultFile = fullfile(projectRoot,'03_IEEE9节点深化工程','results','2026-09-12', ...
    '02_同期与控制','ieee9_controlled_case_results.mat');

state = initialState();
replayData = struct();
liveResult = struct();
singleCache = [];
ieeeCache = [];
theoryData = table();
batchData = table();
batchStopRequested = false;
eventRecords = table([],string.empty(0,1),string.empty(0,1), ...
    'VariableNames',{'Time_s','Event','Source'});

%% 主窗口
fig = uifigure('Name','发电机并网物理过程试验台 Demo', ...
    'Position',[20 25 1540 900],'Color',c.bg,'CloseRequestFcn',@closeApp);
root = uigridlayout(fig,[3 1]);
root.RowHeight = {62,'1x',250};
root.Padding = [10 10 10 10];
root.RowSpacing = 8;

header = uipanel(root,'BackgroundColor',[1 1 1]);
hg = uigridlayout(header,[1 5]);
hg.ColumnWidth = {'1x',150,155,145,165};
hg.Padding = [18 7 12 7];
uilabel(hg,'Text','同步发电机并网物理过程试验台', ...
    'FontSize',23,'FontWeight','bold','FontColor',c.ink);
modeBadge = uilabel(hg,'Text','DEMO · 物理近似', ...
    'HorizontalAlignment','center','FontWeight','bold', ...
    'FontColor',c.yellow,'BackgroundColor',[0.13 0.15 0.15]);
statusLamp = uilamp(hg,'Color',c.muted);
statusText = uilabel(hg,'Text','系统待机','FontSize',15,'FontWeight','bold', ...
    'FontColor',c.ink);
clockText = uilabel(hg,'Text','t = 0.00 s','FontSize',16,'FontWeight','bold', ...
    'HorizontalAlignment','center','FontColor',[0.00 0.48 0.72]);

%% 中部：物理流程与示波器
content = uigridlayout(root,[1 2]);
content.ColumnWidth = {'44x','56x'};
content.Padding = [0 0 0 0];
content.ColumnSpacing = 8;

left = uigridlayout(content,[2 1]);
left.RowHeight = {'1x',285};
left.Padding = [0 0 0 0];
left.RowSpacing = 8;

processPanel = uipanel(left,'Title','一次系统与物理过程', ...
    'FontWeight','bold','ForegroundColor',c.text,'BackgroundColor',c.panel);
processGrid = uigridlayout(processPanel,[1 2]);
processGrid.ColumnWidth = {'3x','2x'};
processGrid.Padding = [4 4 4 4];
axProcess = uiaxes(processGrid,'Color',c.panel,'XColor','none','YColor','none');
axProcess.Toolbar.Visible = 'off';
axProcess.Interactions = [];

syncVisualGrid = uigridlayout(processGrid,[2 1]);
syncVisualGrid.RowHeight = {'1x','1x'};
syncVisualGrid.Padding = [2 2 2 2];
axSynchroscope = uiaxes(syncVisualGrid,'Color',[0.965 0.975 0.982], ...
    'XColor','none','YColor','none');
axSynchroscope.Toolbar.Visible='off'; axSynchroscope.Interactions=[];
axPhasor = uiaxes(syncVisualGrid,'Color',[0.965 0.975 0.982], ...
    'XColor','none','YColor','none');
axPhasor.Toolbar.Visible='off'; axPhasor.Interactions=[];

instrumentPanel = uipanel(left,'Title','实时仪表', ...
    'FontWeight','bold','ForegroundColor',c.text,'BackgroundColor',c.panel);
ig = uigridlayout(instrumentPanel,[2 5]);
ig.ColumnWidth = {'1x','1x','1x','1x','1x'};
ig.RowHeight = {'1x','1x'};
ig.Padding = [5 4 5 4];
ig.ColumnSpacing = 5;
[voltageGauge,voltageValue] = makeGauge(ig,'发电机线电压','kV',[0 14],0:2:14,c.blue);
[currentGauge,currentValue] = makeGauge(ig,'周波电流 RMS','A',[0 2500],0:500:2500,c.orange);
[frequencyGauge,frequencyValue] = makeGauge(ig,'发电机频率','Hz',[48 52],48:1:52,c.green);
[phaseGauge,phaseValue] = makeGauge(ig,'同期相角差','deg',[-180 180],-180:90:180,c.yellow);
[powerPValue,powerPSource] = makeDigital(ig,'有功功率 P','pu',c.blue);
[powerQValue,powerQSource] = makeDigital(ig,'无功功率 Q','pu',c.cyan);
[torqueValue,torqueSource] = makeDigital(ig,'电磁转矩 Te','pu',c.orange);
[speedValue,speedSource] = makeDigital(ig,'转速 ω','pu',c.green);
[deltaValue,deltaSource] = makeDigital(ig,'转子功角 δ','deg',c.yellow);

scopePanel = uipanel(content,'Title','数字示波器', ...
    'FontWeight','bold','ForegroundColor',c.text,'BackgroundColor',c.panel);
scopeTabs = uitabgroup(scopePanel);
electricTab = uitab(scopeTabs,'Title','电气量 U / I / f');
mechanicalTab = uitab(scopeTabs,'Title','功率与机械量');
theoryTab = uitab(scopeTabs,'Title','理论—仿真对比');
batchTab = uitab(scopeTabs,'Title','19工况结果');
sg = uigridlayout(electricTab,[3 1]);
sg.RowHeight = {'1x','1x','1x'};
sg.Padding = [8 8 8 8]; sg.RowSpacing = 7;
axVoltage = makeScope(sg,'CH1  断路器两侧 A 相电压','电压 / kV',c);
axCurrent = makeScope(sg,'CH2  三相并网电流','电流 / A',c);
axFrequency = makeScope(sg,'CH3  发电机与电网频率','频率 / Hz',c);

mg = uigridlayout(mechanicalTab,[3 1]);
mg.RowHeight = {'1x','1x','1x'}; mg.Padding=[8 8 8 8]; mg.RowSpacing=7;
axPower = makeScope(mg,'CH4  有功与无功功率','功率 / pu',c);
axMotion = makeScope(mg,'CH5  转速与功角（功角按100缩放）','ω / pu，δ/100',c);
axTorque = makeScope(mg,'CH6  电磁转矩','Te / pu',c);

hold(axVoltage,'on');
hUgen = plot(axVoltage,nan,nan,'Color',c.yellow,'LineWidth',1.35);
hUgrid = plot(axVoltage,nan,nan,'--','Color',c.blue,'LineWidth',1.30);
legend(axVoltage,[hUgen hUgrid],{'发电机侧','电网侧'}, ...
    'TextColor',c.scopeText,'Color',[0.020 0.035 0.048],'Location','northeast','Box','off');

hold(axCurrent,'on');
hIa = plot(axCurrent,nan,nan,'Color',c.yellow,'LineWidth',1.25);
hIb = plot(axCurrent,nan,nan,'Color',c.green,'LineWidth',1.25);
hIc = plot(axCurrent,nan,nan,'Color',c.blue,'LineWidth',1.25);
legend(axCurrent,[hIa hIb hIc],{'I_a','I_b','I_c'}, ...
    'TextColor',c.scopeText,'Color',[0.020 0.035 0.048],'Location','northeast','Box','off');

hold(axFrequency,'on');
hFgen = plot(axFrequency,nan,nan,'Color',c.green,'LineWidth',1.25);
hFgrid = plot(axFrequency,nan,nan,'--','Color',c.blue,'LineWidth',1.0);
legend(axFrequency,[hFgen hFgrid],{'f_G','f_{grid}'}, ...
    'TextColor',c.scopeText,'Color',[0.020 0.035 0.048],'Location','northeast','Box','off');

hold(axPower,'on');
hP = plot(axPower,nan,nan,'Color',c.blue,'LineWidth',1.1);
hQ = plot(axPower,nan,nan,'Color',c.cyan,'LineWidth',1.1);
legend(axPower,[hP hQ],{'P','Q'},'TextColor',c.scopeText,'Color',[0.020 0.035 0.048],'Location','northeast','Box','off');

hold(axMotion,'on');
hOmega = plot(axMotion,nan,nan,'Color',c.green,'LineWidth',1.1);
hDelta = plot(axMotion,nan,nan,'Color',c.yellow,'LineWidth',1.0);
legend(axMotion,[hOmega hDelta],{'\omega / pu','\delta/100'}, ...
    'TextColor',c.scopeText,'Color',[0.020 0.035 0.048],'Location','northeast','Box','off');

hold(axTorque,'on');
hTe = plot(axTorque,nan,nan,'Color',c.orange,'LineWidth',1.1);

% 合闸时刻标线不进入图例；教学模式手动合闸后会立即出现。
scopeAxes=[axVoltage axCurrent axFrequency axPower axMotion axTorque];
hCloseMarker=gobjects(size(scopeAxes));
for kk=1:numel(scopeAxes)
    hCloseMarker(kk)=plot(scopeAxes(kk),[nan nan],[0 1],':', ...
        'Color',c.red,'LineWidth',1.15,'HandleVisibility','off');
end

% 理论—仿真对比页：RMS和瞬时峰值分别展示，避免指标口径混用。
tg = uigridlayout(theoryTab,[3 1]);
tg.RowHeight = {38,'1x',165};tg.Padding=[8 8 8 8];tg.RowSpacing=7;
theoryControl = uigridlayout(tg,[1 5]);
theoryControl.ColumnWidth={75,120,105,'1x',120};theoryControl.Padding=[0 0 0 0];
uilabel(theoryControl,'Text','工况分组','FontWeight','bold','FontColor',c.ink);
theoryGroup = uidropdown(theoryControl,'Items',{'电压差','频率差','相角差'}, ...
    'Value','电压差','ValueChangedFcn',@refreshTheoryComparison);
uibutton(theoryControl,'Text','刷新比较','FontWeight','bold','ButtonPushedFcn',@refreshTheoryComparison);
theoryStatus = uilabel(theoryControl,'Text','准备读取增强理论比较结果', ...
    'FontColor',c.inkMuted,'HorizontalAlignment','center');
uibutton(theoryControl,'Text','打开结果目录','ButtonPushedFcn',@openActiveResultFolder);
theoryPlots = uigridlayout(tg,[1 2]);theoryPlots.ColumnWidth={'1x','1x'};theoryPlots.Padding=[0 0 0 0];
axTheoryRms = makeAnalysisAxes(theoryPlots,'首周波正序基波 RMS','电流 / A');
axTheoryPeak = makeAnalysisAxes(theoryPlots,'首周波最大瞬时电流','电流 / A');
theoryTable = uitable(tg,'ColumnEditable',false,'RowName',[], ...
    'ColumnName',{'工况','PSB RMS/A','理论 RMS/A','RMS误差/%','PSB峰值/A','理论峰值/A','峰值误差/%'});

% 标准工况结果页：用于答辩时快速查看19组趋势和关键指标。
bg = uigridlayout(batchTab,[3 1]);
bg.RowHeight={38,'1x',165};bg.Padding=[8 8 8 8];bg.RowSpacing=7;
batchControl=uigridlayout(bg,[1 5]);
batchControl.ColumnWidth={75,120,105,'1x',120};batchControl.Padding=[0 0 0 0];
uilabel(batchControl,'Text','工况分组','FontWeight','bold','FontColor',c.ink);
batchGroup=uidropdown(batchControl,'Items',{'电压差','频率差','相角差'}, ...
    'Value','电压差','ValueChangedFcn',@refreshBatchResults);
uibutton(batchControl,'Text','刷新结果','FontWeight','bold','ButtonPushedFcn',@refreshBatchResults);
batchStatus=uilabel(batchControl,'Text','准备读取当前有效19工况', ...
    'FontColor',c.inkMuted,'HorizontalAlignment','center');
uibutton(batchControl,'Text','打开结果目录','ButtonPushedFcn',@openActiveResultFolder);
batchPlots=uigridlayout(bg,[1 2]);batchPlots.ColumnWidth={'1x','1x'};batchPlots.Padding=[0 0 0 0];
axBatchCurrent=makeAnalysisAxes(batchPlots,'并网冲击电流','I_{peak} / A');
axBatchPower=makeAnalysisAxes(batchPlots,'有功、无功峰值','峰值 / pu');
batchTable=uitable(bg,'ColumnEditable',false,'RowName',[], ...
    'ColumnName',{'工况','ΔU/pu','Δf/Hz','Δφ/deg','Ipeak/A','Ppeak/pu','Qpeak/pu','Δωmax/pu'});

syncGraphics = drawSynchroscope();
phasorGraphics = drawPhasorDiagram();

%% 底部控制区
bottom = uigridlayout(root,[1 3]);
bottom.ColumnWidth = {530,450,'1x'};
bottom.Padding = [0 0 0 0];
bottom.ColumnSpacing = 8;

settingPanel = uipanel(bottom,'Title','数据源与工况设置', ...
    'FontWeight','bold','ForegroundColor',c.text,'BackgroundColor',c.panel);
setGrid = uigridlayout(settingPanel,[4 5]);
setGrid.RowHeight = {25,32,25,32};
setGrid.ColumnWidth = {140,'1x','1x','1x','1x'};
setGrid.Padding = [10 5 10 8];
modeCaption=uilabel(setGrid,'Text','数据模式','FontWeight','bold','HorizontalAlignment','center','FontColor',c.ink);
modeCaption.Layout.Row=1;modeCaption.Layout.Column=1;
sourceCaption=uilabel(setGrid,'Text','历史回放工况','FontWeight','bold','HorizontalAlignment','center','FontColor',c.ink);
sourceCaption.Layout.Row=1;sourceCaption.Layout.Column=[2 5];
dataMode = uidropdown(setGrid,'Items',{'教学近似','真实结果回放','实时Simulink仿真'},'Value','教学近似', ...
    'Tag','DataMode','ValueChangedFcn',@dataModeChanged);
dataMode.Layout.Row=2;dataMode.Layout.Column=1;
replaySource = uidropdown(setGrid,'Items',{ ...
    '单机PSB｜ΔU=-10%','单机PSB｜ΔU=-5%','单机PSB｜理想同期','单机PSB｜ΔU=+5%','单机PSB｜ΔU=+10%', ...
    '单机PSB｜Δf=-0.5Hz','单机PSB｜Δf=-0.2Hz','单机PSB｜Δf=-0.1Hz','单机PSB｜Δf=0', ...
    '单机PSB｜Δf=+0.1Hz','单机PSB｜Δf=+0.2Hz','单机PSB｜Δf=+0.5Hz', ...
    '单机PSB｜Δφ=-20°','单机PSB｜Δφ=-10°','单机PSB｜Δφ=0°','单机PSB｜Δφ=+5°', ...
    '单机PSB｜Δφ=+10°','单机PSB｜Δφ=+20°','单机PSB｜Δφ=+30°', ...
    'IEEE9｜理想同期','IEEE9｜相角+20°'}, ...
    'Value','单机PSB｜理想同期','Enable','off','Tag','ReplaySource','ValueChangedFcn',@replaySourceChanged);
replaySource.Layout.Row=2;replaySource.Layout.Column=[2 5];
makeCaption(setGrid,'试验工况',1,3);
makeCaption(setGrid,'ΔU / pu',2,3);
makeCaption(setGrid,'Δf / Hz',3,3);
makeCaption(setGrid,'Δφ合闸 / deg',4,3);
makeCaption(setGrid,'t合闸 / s',5,3);
preset = uidropdown(setGrid,'Items',{'理想同期', ...
    '电压偏低 -10%','电压偏低 -5%','电压偏高 +5%','电压偏高 +10%', ...
    '频率偏低 -0.5 Hz','频率偏低 -0.2 Hz','频率偏低 -0.1 Hz', ...
    '频率偏高 +0.1 Hz','频率偏高 +0.2 Hz','频率偏高 +0.5 Hz', ...
    '相角滞后 -20°','相角滞后 -10°','相角超前 +5°','相角超前 +10°', ...
    '相角超前 +20°','相角超前 +30°','综合失配','自定义'}, ...
    'Value','理想同期','Tag','Preset','ValueChangedFcn',@presetChanged);
preset.Layout.Row=4; preset.Layout.Column=1;
duField = uieditfield(setGrid,'numeric','Value',0,'Limits',[-0.25 0.25], ...
    'ValueDisplayFormat','%.3f','Tag','DeltaU','ValueChangedFcn',@parameterChanged);
duField.Layout.Row=4; duField.Layout.Column=2;
dfField = uieditfield(setGrid,'numeric','Value',0,'Limits',[-2 2], ...
    'ValueDisplayFormat','%.3f','Tag','DeltaF','ValueChangedFcn',@parameterChanged);
dfField.Layout.Row=4; dfField.Layout.Column=3;
dpField = uieditfield(setGrid,'numeric','Value',0,'Limits',[-180 180], ...
    'ValueDisplayFormat','%.1f','Tag','DeltaPhi','ValueChangedFcn',@parameterChanged);
dpField.Layout.Row=4; dpField.Layout.Column=4;
tCloseField = uieditfield(setGrid,'numeric','Value',0.20,'Limits',[0.05 1.50], ...
    'ValueDisplayFormat','%.3f','Enable','off','Tag','CloseTime');
tCloseField.Layout.Row=4;tCloseField.Layout.Column=5;

operationPanel = uipanel(bottom,'Title','试验操作', ...
    'FontWeight','bold','ForegroundColor',c.text,'BackgroundColor',c.panel);
opg = uigridlayout(operationPanel,[4 4]);
opg.RowHeight = {30,36,32,36};
opg.ColumnWidth = {'1x','1x','1x','1x'};
opg.Padding = [8 8 8 8];
protectionCheck = uicheckbox(opg,'Text','同期保护投入','Value',true, ...
    'FontWeight','bold','FontColor',c.ink,'ValueChangedFcn',@updateIndicators);
protectionCheck.Layout.Row=1; protectionCheck.Layout.Column=[1 2];
autoHint = uilabel(opg,'Text','不满足条件时闭锁合闸', ...
    'FontColor',c.inkMuted,'HorizontalAlignment','center');
autoHint.Layout.Row=1; autoHint.Layout.Column=[3 4];
startButton = makeButton(opg,'启动发电机',c.blue,@startRun,1);
closeButton = makeButton(opg,'合闸',c.green,@closeBreaker,2);
openButton = makeButton(opg,'分闸 / 急停',c.red,@emergencyStop,3);
resetButton = makeButton(opg,'复位',c.muted,@resetRun,4);
startButton.Tag='StartButton';closeButton.Tag='CloseButton';
openButton.Tag='StopButton';resetButton.Tag='ResetButton';
batchButton = uibutton(opg,'Text','运行19组标准工况','FontWeight','bold', ...
    'Enable','off','Tag','BatchButton','ButtonPushedFcn',@runBatchStudy);
batchButton.Layout.Row=4;batchButton.Layout.Column=[1 2];
openModelButton = uibutton(opg,'Text','打开PSB模型','FontWeight','bold', ...
    'Tag','OpenModelButton','ButtonPushedFcn',@openPsbModel);
openModelButton.Layout.Row=4;openModelButton.Layout.Column=3;
exportResultButton = uibutton(opg,'Text','导出当前数据','FontWeight','bold', ...
    'Enable','off','Tag','ExportResultButton','ButtonPushedFcn',@exportCurrentResult);
exportResultButton.Layout.Row=4;exportResultButton.Layout.Column=4;
pauseButton=uibutton(opg,'Text','暂停回放','Enable','off','ButtonPushedFcn',@pauseReplay);
pauseButton.Layout.Row=3;pauseButton.Layout.Column=1;
playbackSpeed=uidropdown(opg,'Items',{'0.25×','0.5×','1×','2×'},'Value','0.5×', ...
    'Tooltip','真实结果与PSB结果的回放速度');
playbackSpeed.Layout.Row=3;playbackSpeed.Layout.Column=2;
locateCloseButton=uibutton(opg,'Text','定位合闸首周波','Enable','off','ButtonPushedFcn',@locateCloseCycle);
locateCloseButton.Layout.Row=3;locateCloseButton.Layout.Column=3;
openResultButton=uibutton(opg,'Text','打开结果目录','ButtonPushedFcn',@openActiveResultFolder);
openResultButton.Layout.Row=3;openResultButton.Layout.Column=4;

statusPanel = uipanel(bottom,'Title','同期检查与事件记录', ...
    'FontWeight','bold','ForegroundColor',c.text,'BackgroundColor',c.panel);
stg = uigridlayout(statusPanel,[3 1]);
stg.RowHeight = {48,'1x',30};
stg.Padding = [8 6 8 8];
lampGrid = uigridlayout(stg,[1 8]);
lampGrid.ColumnWidth = {24,'1x',24,'1x',24,'1x',24,'1.2x'};
lampGrid.Padding = [0 0 0 0];
uLamp = uilamp(lampGrid,'Color',c.muted); addLampText(lampGrid,'压差');
fLamp = uilamp(lampGrid,'Color',c.muted); addLampText(lampGrid,'频差');
pLamp = uilamp(lampGrid,'Color',c.muted); addLampText(lampGrid,'相角');
permitLamp = uilamp(lampGrid,'Color',c.muted);
permitLabel = uilabel(lampGrid,'Text','等待检查','FontWeight','bold','FontColor',c.text);
permitLabel.FontColor=c.ink;
eventTable = uitable(stg,'ColumnName',{'时间/s','事件','数据源'}, ...
    'ColumnWidth',{70,'1x',105},'ColumnEditable',false,'RowName',[]);
eventButtons=uigridlayout(stg,[1 2]);eventButtons.ColumnWidth={'1x','1x'};eventButtons.Padding=[0 0 0 0];
uibutton(eventButtons,'Text','导出事件CSV','ButtonPushedFcn',@exportEvents);
uibutton(eventButtons,'Text','清空事件','ButtonPushedFcn',@clearEvents);

%% 一次系统图元与定时器
diagram = drawProcessDiagram();
simTimer = timer('ExecutionMode','fixedSpacing','Period',frameStep, ...
    'BusyMode','drop','TimerFcn',@timerTick,'ErrorFcn',@timerError);
setappdata(fig,'GridSyncBenchTimer',simTimer);

setDigitalSources('教学近似','教学近似','教学近似','频率换算','相角近似');
resetVisuals();
updateIndicators();
appendEvent('试验台已就绪。');
loadAnalysisData();
refreshTheoryComparison();
refreshBatchResults();

%% 嵌套函数：UI构造
    function [g,valueLabel] = makeGauge(parent,titleText,unitText,limits,ticks,accent)
        p = uipanel(parent,'BackgroundColor',c.panel2);
        pg = uigridlayout(p,[3 1]);
        pg.RowHeight = {22,'1x',25};
        pg.Padding = [4 3 4 2];
        uilabel(pg,'Text',titleText,'HorizontalAlignment','center', ...
            'FontWeight','bold','FontColor',c.ink);
        g = uigauge(pg,'semicircular','Limits',limits,'MajorTicks',ticks,'Value',0);
        valueLabel = uilabel(pg,'Text',sprintf('0.00 %s',unitText), ...
            'HorizontalAlignment','center','FontWeight','bold','FontSize',13, ...
            'FontColor',accent);
    end

    function [valueLabel,sourceLabel] = makeDigital(parent,titleText,unitText,accent)
        p=uipanel(parent,'BackgroundColor',c.panel2);
        pg=uigridlayout(p,[3 1]);pg.RowHeight={22,'1x',18};pg.Padding=[4 3 4 2];
        uilabel(pg,'Text',titleText,'HorizontalAlignment','center','FontWeight','bold','FontColor',c.ink);
        valueLabel=uilabel(pg,'Text',sprintf('-- %s',unitText),'HorizontalAlignment','center', ...
            'FontWeight','bold','FontSize',18,'FontColor',accent);
        sourceLabel=uilabel(pg,'Text','未记录','HorizontalAlignment','center','FontSize',9,'FontColor',c.inkMuted);
    end

    function ax = makeScope(parent,titleText,yText,colors)
        ax = uiaxes(parent,'Color',[0.020 0.035 0.048], ...
            'XColor',colors.muted,'YColor',colors.muted,'GridColor',colors.grid, ...
            'MinorGridColor',[0.18 0.23 0.27],'FontSize',10);
        ax.Toolbar.Visible = 'off';
        grid(ax,'on');
        ax.XMinorGrid = 'on';
        title(ax,titleText,'Color',colors.scopeText,'FontSize',12,'FontWeight','bold');
        xlabel(ax,'时间 / s','Color',colors.scopeText);
        ylabel(ax,yText,'Color',colors.scopeText);
    end

    function ax = makeAnalysisAxes(parent,titleText,yText)
        ax=uiaxes(parent,'Color',[1 1 1],'XColor',c.inkMuted,'YColor',c.inkMuted, ...
            'GridColor',c.grid,'FontSize',10);
        ax.Toolbar.Visible='off';grid(ax,'on');
        title(ax,titleText,'Color',c.ink,'FontSize',12,'FontWeight','bold');
        xlabel(ax,'工况参数','Color',c.inkMuted);ylabel(ax,yText,'Color',c.inkMuted);
    end

    function makeCaption(parent,textValue,column,row)
        if nargin<4,row=1;end
        label = uilabel(parent,'Text',textValue,'FontWeight','bold', ...
            'HorizontalAlignment','center','FontColor',c.ink);
        label.Layout.Row=row; label.Layout.Column=column;
    end

    function b = makeButton(parent,textValue,colorValue,callback,column)
        b = uibutton(parent,'Text',textValue,'FontWeight','bold','FontSize',13, ...
            'BackgroundColor',colorValue,'FontColor',[0.04 0.07 0.09], ...
            'ButtonPushedFcn',callback);
        b.Layout.Row=2; b.Layout.Column=column;
    end

    function addLampText(parent,textValue)
        uilabel(parent,'Text',textValue,'FontColor',c.ink,'FontWeight','bold');
    end

%% 嵌套函数：物理流程图
    function d = drawProcessDiagram()
        ax = axProcess;
        cla(ax); ax.Color=[0.965 0.975 0.982]; hold(ax,'on'); axis(ax,[0 100 0 50]); axis(ax,'manual');
        ax.Visible='off';
        rectangle(ax,'Position',[5 13 20 24],'Curvature',[1 1], ...
            'EdgeColor',c.blue,'LineWidth',2.5,'FaceColor',[0.055 0.10 0.14]);
        text(ax,15,42,'同步发电机 G','HorizontalAlignment','center', ...
            'Color',c.ink,'FontWeight','bold','FontSize',12);
        text(ax,15,8,'励磁 + 原动机','HorizontalAlignment','center', ...
            'Color',c.inkMuted,'FontSize',10);
        d.rotor = gobjects(3,1);
        for kk=1:3
            d.rotor(kk)=plot(ax,[15 23],[25 25],'-','Color',c.yellow,'LineWidth',2.2);
        end
        d.rotorHub=scatter(ax,15,25,48,c.yellow,'filled');
        plot(ax,[25 34],[25 25],'-','Color',c.ink,'LineWidth',2.0);
        % 变压器双绕组
        th=linspace(-pi/2,pi/2,100);
        plot(ax,36+2.3*cos(th),25+6*sin(th),'-','Color',c.cyan,'LineWidth',2.0);
        plot(ax,41+2.3*cos(pi-th),25+6*sin(pi-th),'-','Color',c.cyan,'LineWidth',2.0);
        text(ax,38.5,38,'升压变压器 T','HorizontalAlignment','center', ...
            'Color',c.ink,'FontWeight','bold','FontSize',11);
        plot(ax,[43 48],[25 25],'-','Color',c.ink,'LineWidth',2.0);
        scatter(ax,[49 56],[25 25],35,c.ink,'filled');
        d.breakerBlade=plot(ax,[49 56],[25 32],'-','Color',c.red,'LineWidth',3.2);
        text(ax,52.5,38,'并网断路器 CB','HorizontalAlignment','center', ...
            'Color',c.ink,'FontWeight','bold','FontSize',11);
        plot(ax,[56 78],[25 25],'-','Color',c.ink,'LineWidth',2.0);
        plot(ax,[78 78],[10 40],'-','Color',c.blue,'LineWidth',5.0);
        text(ax,78,44,'公共母线','HorizontalAlignment','center', ...
            'Color',c.ink,'FontWeight','bold','FontSize',11);
        plot(ax,[78 87],[25 25],'-','Color',c.ink,'LineWidth',2.0);
        rectangle(ax,'Position',[87 16 10 18],'Curvature',[1 1], ...
            'EdgeColor',c.blue,'LineWidth',2.2,'FaceColor',[0.055 0.10 0.14]);
        sx=linspace(89,95,100);
        plot(ax,sx,25+4*sin(2*pi*(sx-89)/6),'-','Color',c.blue,'LineWidth',1.8);
        text(ax,92,39,'50 Hz 电网','HorizontalAlignment','center', ...
            'Color',c.ink,'FontWeight','bold','FontSize',11);
        d.flow=scatter(ax,[60 66 72],[25 25 25],55,c.green,'filled');
        d.flow.Visible='off';
        d.stateText=text(ax,52,7,'断路器：分闸','HorizontalAlignment','center', ...
            'Color',c.red,'FontWeight','bold','FontSize',12);
        d.syncText=text(ax,52,3,'等待发电机启动','HorizontalAlignment','center', ...
            'Color',c.inkMuted,'FontSize',10);
    end

    function g=drawSynchroscope()
        ax=axSynchroscope;cla(ax);hold(ax,'on');axis(ax,[-1.25 1.25 -1.25 1.25]);axis(ax,'equal');ax.Visible='off';
        th=linspace(0,2*pi,240);plot(ax,cos(th),sin(th),'Color',c.ink,'LineWidth',1.6);
        for kk=0:11
            a=pi/2-kk*pi/6;plot(ax,[.86*cos(a) cos(a)],[.86*sin(a) sin(a)],'Color',c.inkMuted,'LineWidth',1);
        end
        greenTheta=linspace(deg2rad(85),deg2rad(95),30);
        plot(ax,1.06*cos(greenTheta),1.06*sin(greenTheta),'Color',c.green,'LineWidth',5);
        text(ax,0,1.16,'同期表','HorizontalAlignment','center','Color',c.ink,'FontWeight','bold');
        text(ax,-.90,-1.10,'慢','HorizontalAlignment','center','Color',c.inkMuted);
        text(ax,.90,-1.10,'快','HorizontalAlignment','center','Color',c.inkMuted);
        g.pointer=plot(ax,[0 0],[0 .78],'-','Color',c.yellow,'LineWidth',3);
        g.hub=scatter(ax,0,0,48,c.yellow,'filled');
        g.label=text(ax,0,-.78,'Δφ=0.0°','HorizontalAlignment','center','Color',c.ink,'FontWeight','bold');
    end

    function g=drawPhasorDiagram()
        ax=axPhasor;cla(ax);hold(ax,'on');axis(ax,[-1.45 1.45 -1.25 1.25]);axis(ax,'equal');ax.Visible='off';
        plot(ax,[-1.25 1.25],[0 0],':','Color',[.70 .75 .78]);plot(ax,[0 0],[-1.05 1.05],':','Color',[.70 .75 .78]);
        text(ax,0,1.13,'断路器两侧电压相量','HorizontalAlignment','center','Color',c.ink,'FontWeight','bold');
        g.grid=plot(ax,[0 1],[0 0],'-','Color',c.blue,'LineWidth',3);
        g.gen=plot(ax,[0 1],[0 0],'-','Color',c.yellow,'LineWidth',3);
        g.diff=plot(ax,[1 1],[0 0],'--','Color',c.red,'LineWidth',2);
        g.gridLabel=text(ax,1.04,0,'U_s','Color',c.blue,'FontWeight','bold');
        g.genLabel=text(ax,1.04,0,'E_G','Color',c.yellow,'FontWeight','bold');
        g.diffLabel=text(ax,0,-.95,'|ΔU|=0.000 pu','HorizontalAlignment','center','Color',c.red,'FontWeight','bold');
    end

    function updateSyncVisuals()
        a=deg2rad(90-state.currentPhi);
        set(syncGraphics.pointer,'XData',[0 .78*cos(a)],'YData',[0 .78*sin(a)]);
        syncGraphics.label.String=sprintf('Δφ=%+.1f°',state.currentPhi);
        ratio=max(.05,state.currentVoltage/state.voltageBase);
        eg=[ratio*cosd(state.currentPhi),ratio*sind(state.currentPhi)];us=[1 0];
        set(phasorGraphics.grid,'XData',[0 us(1)],'YData',[0 us(2)]);
        set(phasorGraphics.gen,'XData',[0 eg(1)],'YData',[0 eg(2)]);
        set(phasorGraphics.diff,'XData',[us(1) eg(1)],'YData',[us(2) eg(2)]);
        phasorGraphics.gridLabel.Position=[us(1)+.04 us(2) 0];
        phasorGraphics.genLabel.Position=[eg(1)+.04 eg(2) 0];
        phasorGraphics.diffLabel.String=sprintf('|ΔU|=%.3f pu',norm(eg-us));
    end

%% 嵌套函数：控制操作
    function dataModeChanged(~,~)
        if state.running, emergencyStop(); end
        if strcmp(dataMode.Value,'真实结果回放')
            replaySource.Enable='on';preset.Enable='off';duField.Enable='off';dfField.Enable='off';dpField.Enable='off';
            tCloseField.Enable='off';protectionCheck.Enable='off';closeButton.Enable='off';
            batchButton.Enable='off';exportResultButton.Enable='on';startButton.Text='启动回放';
            pauseButton.Enable='on';locateCloseButton.Enable='on';
            autoHint.Text='断路器由原始时间轴控制';
            modeBadge.Text='REAL · MAT回放';modeBadge.FontColor=c.green;
            loadSelectedReplay();
            appendEvent(['切换真实结果回放：' replaySource.Value]);
        elseif strcmp(dataMode.Value,'实时Simulink仿真')
            replayData=struct();liveResult=struct();
            replaySource.Enable='off';preset.Enable='on';duField.Enable='on';dfField.Enable='on';dpField.Enable='on';
            tCloseField.Enable='on';protectionCheck.Enable='off';closeButton.Enable='off';
            batchButton.Enable='on';exportResultButton.Enable='off';startButton.Text='运行Simulink';
            pauseButton.Enable='off';locateCloseButton.Enable='off';
            autoHint.Text='断路器按设定时刻自动合闸';
            modeBadge.Text='SIM · PSB实算';modeBadge.FontColor=c.cyan;
            voltageGauge.Limits=[0 14];voltageGauge.MajorTicks=0:2:14;
            setDigitalSources('同步机测量','同步机测量','同步机测量','同步机测量','同步机测量');
            appendEvent('切换实时Simulink仿真：参数将直接写入现有PSB模型。');
        else
            replayData=struct();liveResult=struct();
            replaySource.Enable='off';preset.Enable='on';duField.Enable='on';dfField.Enable='on';dpField.Enable='on';
            tCloseField.Enable='off';protectionCheck.Enable='on';closeButton.Enable='on';
            batchButton.Enable='off';exportResultButton.Enable='off';startButton.Text='启动发电机';
            pauseButton.Enable='off';locateCloseButton.Enable='off';
            autoHint.Text='不满足条件时闭锁合闸';
            modeBadge.Text='DEMO · 物理近似';modeBadge.FontColor=c.yellow;
            voltageGauge.Limits=[0 14];voltageGauge.MajorTicks=0:2:14;
            setDigitalSources('教学近似','教学近似','教学近似','频率换算','相角近似');
        end
        resetRun();
    end

    function replaySourceChanged(~,~)
        if strcmp(dataMode.Value,'真实结果回放')
            if state.running, emergencyStop();end
            loadSelectedReplay();resetRun();appendEvent(['载入真实仿真结果：' replaySource.Value]);
        end
    end

    function loadSelectedReplay()
        try
            items=replaySource.Items;idx=find(strcmp(items,replaySource.Value),1);
            if idx<=19
                replayData=loadSingleReplay(idx);
                voltageGauge.Limits=[0 14];voltageGauge.MajorTicks=0:2:14;
                duField.Value=replayData.meta.du;dfField.Value=replayData.meta.df;dpField.Value=replayData.meta.phi;
                tCloseField.Value=max(tCloseField.Limits(1),min(tCloseField.Limits(2),replayData.closeTime));
                setDigitalSources('同步机测量','同步机测量','同步机测量','同步机测量','同步机测量');
            else
                replayData=loadIEEE9Replay(idx-19);
                voltageGauge.Limits=[0 300];voltageGauge.MajorTicks=0:50:300;
                duField.Value=replayData.meta.du;dfField.Value=replayData.meta.df;dpField.Value=replayData.meta.phi;
                tCloseField.Value=max(tCloseField.Limits(1),min(tCloseField.Limits(2),replayData.closeTime));
                setDigitalSources('机器测量','机器测量','机器测量','机器测量','机器测量');
            end
            appendEvent(sprintf('真实数据已载入：%s，%d个采样点。',replaySource.Value,numel(replayData.t)));
        catch ME
            replayData=struct();
            uialert(fig,getReport(ME,'basic','hyperlinks','off'),'真实结果载入失败');
            appendEvent(['真实数据载入失败：' ME.message]);
        end
    end

    function d=loadSingleReplay(index)
        if isempty(singleCache)
            if ~exist(singleResultFile,'file'),error('未找到单机PSB结果：%s',singleResultFile);end
            singleCache=load(singleResultFile,'results','cases');
            if ~isfield(singleCache.results,'data')
                legacyTime=load(singleResultFile,'tClose');
                singleCache.tClose=legacyTime.tClose;
            end
        end
        r=singleCache.results(index);
        if isfield(r,'data')
            d=r.data;
            d.irms=slidingThreePhaseRms(d.t,[d.ia d.ib d.ic],gridFrequency_Hz);
            d.meta.type='单机PSB增强批次';d.meta.voltageBase=10.5;
            d.meta.sourceFile=singleResultFile;
        else
            I=r.Iabc;t=I.Time(:);iabc=real(I.Data);
            vg=interp1(r.Vgen.Time,real(r.Vgen.Data),t,'linear','extrap');
            vs=interp1(r.Vgrid.Time,real(r.Vgrid.Data),t,'linear','extrap');
            [fgen,phi]=abcFrequencyAndPhase(t,vg,vs);
            urms=sqrt(sum(vg.^2,2)/3)*sqrt(3)/1000;
            irms=slidingThreePhaseRms(t,iabc,gridFrequency_Hz);
            [p,q]=instantPowerPU(t,vg,iabc,10e6);
            d=struct('t',t-t(1),'ugen',vg(:,1)/1000,'ugrid',vs(:,1)/1000, ...
                'ia',iabc(:,1),'ib',iabc(:,2),'ic',iabc(:,3),'fgen',fgen,'irms',irms, ...
                'urms',urms,'phi',phi,'p',p,'q',q,'te',nan(size(t)),'omega',fgen/50, ...
                'delta',phi,'closeTime',singleCache.tClose-t(1), ...
                'meta',struct('du',r.caseInfo.Vf-1,'df',r.caseInfo.df,'phi',r.caseInfo.angle, ...
                'type','单机PSB旧批次','voltageBase',10.5,'sourceFile',singleResultFile));
        end
    end

    function d=loadIEEE9Replay(index)
        if isempty(ieeeCache)
            if ~exist(ieee9ResultFile,'file'),error('未找到IEEE9结果：%s',ieee9ResultFile);end
            ieeeCache=load(ieee9ResultFile,'selected');
        end
        fn=fieldnames(ieeeCache.selected);out=ieeeCache.selected.(fn{index});
        I=out.get('G1_I');V=out.get('G1_VI');m=out.get('G1_m');t=I.Time(:);
        ip=interp1(I.Time,I.Data,t,'linear','extrap');vp=interp1(V.Time,V.Data,t,'linear','extrap');
        phaseRef=[0 -2*pi/3 2*pi/3];
        vabc=zeros(numel(t),3);iabc=zeros(numel(t),3);
        for cc=1:3
            vabc(:,cc)=sqrt(2)*abs(vp(:,cc)).*cos(2*pi*50*t+angle(vp(:,cc)));
            iabc(:,cc)=sqrt(2)*abs(ip(:,cc)).*cos(2*pi*50*t+angle(ip(:,cc))+phaseRef(cc)*0);
        end
        pe=m.Output_active_power___Peo__pu_;qe=m.Output_reactive_power__Qeo__pu_;
        te=m.Mechanical.Electromagnetic_torque__Te__pu_;wm=m.Mechanical.Rotor_speed__wm___pu_;delta=m.Load_angle___delta___deg_;
        p=interp1(pe.Time,pe.Data,t,'linear','extrap');q=interp1(qe.Time,qe.Data,t,'linear','extrap');
        tev=interp1(te.Time,te.Data,t,'linear','extrap');omega=interp1(wm.Time,wm.Data,t,'linear','extrap');
        deltav=interp1(delta.Time,delta.Data,t,'linear','extrap');
        if index==1,phi0=0;else,phi0=20;end
        phi=phi0+zeros(size(t));closeMask=t>=1;
        if any(closeMask)
            firstClose=find(closeMask,1);
            phi(closeMask)=wrapTo180Local(phi0+deltav(closeMask)-deltav(firstClose));
        end
        urms=mean(abs(vp),2)*sqrt(3/2)/1000;
        irms=mean(abs(ip),2);
        gridPk=median(abs(vp(t<min(0.9,max(t)),1)))*sqrt(2)/1000;
        if isempty(gridPk)||~isfinite(gridPk),gridPk=230/sqrt(3)*sqrt(2);end
        ugrid=gridPk*cos(2*pi*50*t);
        d=struct('t',t-t(1),'ugen',vabc(:,1)/1000,'ugrid',ugrid, ...
            'ia',iabc(:,1),'ib',iabc(:,2),'ic',iabc(:,3),'fgen',50*omega, ...
            'irms',irms,'urms',urms,'phi',phi,'p',p,'q',q,'te',tev, ...
            'omega',omega,'delta',deltav,'closeTime',1-t(1), ...
            'meta',struct('du',0,'df',0,'phi',phi0,'type','IEEE9相量','voltageBase',230));
    end

    function [freq,phi]=abcFrequencyAndPhase(t,vg,vs)
        ag=2/3*(vg(:,1)-.5*vg(:,2)-.5*vg(:,3));bg=2/3*(sqrt(3)/2*(vg(:,2)-vg(:,3)));
        as=2/3*(vs(:,1)-.5*vs(:,2)-.5*vs(:,3));bs=2/3*(sqrt(3)/2*(vs(:,2)-vs(:,3)));
        tg=unwrap(atan2(bg,ag));ts=unwrap(atan2(bs,as));
        freq=abs(gradient(tg,t))/(2*pi);freq=smoothdata(freq,'movmedian',max(5,round(.005/median(diff(t)))));
        freq=min(max(freq,45),55);phi=wrapTo180Local(rad2deg(tg-ts));
    end

    function [p,q]=instantPowerPU(t,v,i,sbase)
        va=2/3*(v(:,1)-.5*v(:,2)-.5*v(:,3));vb=2/3*(sqrt(3)/2*(v(:,2)-v(:,3)));
        iaa=2/3*(i(:,1)-.5*i(:,2)-.5*i(:,3));ibb=2/3*(sqrt(3)/2*(i(:,2)-i(:,3)));
        p=1.5*(va.*iaa+vb.*ibb)/sbase;q=1.5*(vb.*iaa-va.*ibb)/sbase;
        n=max(5,round(.02/median(diff(t))));p=smoothdata(p,'movmean',n);q=smoothdata(q,'movmean',n);
    end

    function irms=slidingThreePhaseRms(t,iabc,fbase)
        if numel(t)<2
            irms=sqrt(mean(iabc.^2,2));return;
        end
        n=max(3,round((1/fbase)/median(diff(t))));
        meanSquare=movmean(iabc.^2,[n-1 0],1,'Endpoints','shrink');
        irms=sqrt(mean(meanSquare,2));
    end

    function setDigitalSources(a,b,d,e,f)
        powerPSource.Text=a;powerQSource.Text=b;torqueSource.Text=d;speedSource.Text=e;deltaSource.Text=f;
    end

    function loadAnalysisData()
        theoryData=table();batchData=table();
        if isfile(enhancedComparisonFile)
            theoryData=readtable(enhancedComparisonFile,'VariableNamingRule','preserve');
        end
        if isfile(batchMetricsFile)
            batchData=readtable(batchMetricsFile,'VariableNamingRule','preserve');
        end
    end

    function refreshTheoryComparison(varargin)
        cla(axTheoryRms);cla(axTheoryPeak);
        if isempty(theoryData)||height(theoryData)==0
            theoryStatus.Text='尚未找到增强理论比较CSV，可先运行19组标准工况';
            theoryTable.Data={};return;
        end
        group=string(theoryGroup.Value);idx=string(theoryData.Category)==group;
        [x,xLabel]=analysisX(theoryData,idx,group);
        simR=theoryData.PSB_first_cycle_I1_RMS_A(idx);
        theoryR=theoryData.Theory_Xdpp_RL_I1_RMS_A(idx);
        simP=theoryData.PSB_first_cycle_instant_peak_A(idx);
        theoryP=theoryData.Theory_RL_instant_peak_A(idx);
        plot(axTheoryRms,x,simR,'-o','Color',c.blue,'LineWidth',1.6,'MarkerFaceColor',c.blue);hold(axTheoryRms,'on');
        plot(axTheoryRms,x,theoryR,'--s','Color',c.orange,'LineWidth',1.5);grid(axTheoryRms,'on');
        xlabel(axTheoryRms,xLabel);legend(axTheoryRms,{'PSB','含 X_d'''' 的RL理论'},'Location','best');
        plot(axTheoryPeak,x,simP,'-o','Color',c.blue,'LineWidth',1.6,'MarkerFaceColor',c.blue);hold(axTheoryPeak,'on');
        plot(axTheoryPeak,x,theoryP,'--s','Color',c.orange,'LineWidth',1.5);grid(axTheoryPeak,'on');
        xlabel(axTheoryPeak,xLabel);legend(axTheoryPeak,{'PSB','含直流衰减理论'},'Location','best');
        rmsErr=theoryData.PureTheoryError_pct(idx);peakErr=theoryData.PeakError_pct(idx);
        tableValues=[cellstr(string(theoryData.Case(idx))) num2cell([simR theoryR rmsErr simP theoryP peakErr])];
        theoryTable.Data=tableValues;
        theoryStatus.Text=sprintf('%s：RMS MAPE %.2f%%，峰值 MAPE %.2f%%',group, ...
            mean(abs(rmsErr),'omitnan'),mean(abs(peakErr),'omitnan'));
    end

    function refreshBatchResults(varargin)
        cla(axBatchCurrent);cla(axBatchPower);
        if isempty(batchData)||height(batchData)==0
            batchStatus.Text='尚未找到19工况指标CSV';batchTable.Data={};return;
        end
        group=string(batchGroup.Value);idx=string(batchData.Category)==group;
        [x,xLabel]=analysisX(batchData,idx,group);
        plot(axBatchCurrent,x,batchData.I_peak_A(idx),'-o','Color',c.orange, ...
            'LineWidth',1.7,'MarkerFaceColor',c.orange);grid(axBatchCurrent,'on');xlabel(axBatchCurrent,xLabel);
        plot(axBatchPower,x,batchData.P_peak_pu(idx),'-o','Color',c.blue,'LineWidth',1.5);hold(axBatchPower,'on');
        plot(axBatchPower,x,batchData.Q_peak_pu(idx),'-s','Color',c.cyan,'LineWidth',1.5);grid(axBatchPower,'on');
        xlabel(axBatchPower,xLabel);legend(axBatchPower,{'P_{peak}','Q_{peak}'},'Location','best');
        vals=[batchData.DeltaU_pu(idx) batchData.Deltaf_Hz(idx) batchData.DeltaPhi_deg(idx) ...
            batchData.I_peak_A(idx) batchData.P_peak_pu(idx) batchData.Q_peak_pu(idx) batchData.DeltaOmegaMax_pu(idx)];
        batchTable.Data=[cellstr(string(batchData.Case(idx))) num2cell(vals)];
        batchStatus.Text=sprintf('%s：%d组，最大冲击 %.1f A',group,sum(idx),max(batchData.I_peak_A(idx)));
    end

    function [x,label]=analysisX(T,idx,group)
        switch group
            case "电压差"
                if ismember('DeltaU_pu',T.Properties.VariableNames),x=T.DeltaU_pu(idx);else,x=T.DeltaU_set_pu(idx);end
                label='\DeltaU / pu';
            case "频率差"
                if ismember('Deltaf_Hz',T.Properties.VariableNames),x=T.Deltaf_Hz(idx);else,x=T.Deltaf_set_Hz(idx);end
                label='\Deltaf / Hz';
            otherwise
                if ismember('DeltaPhi_deg',T.Properties.VariableNames),x=T.DeltaPhi_deg(idx);else,x=T.DeltaPhi_set_deg(idx);end
                label='\Delta\phi_{close} / deg';
        end
    end

    function presetChanged(~,~)
        switch preset.Value
            case '理想同期',              values=[0 0 0];
            case '电压偏低 -10%',         values=[-0.10 0 0];
            case '电压偏低 -5%',          values=[-0.05 0 0];
            case '电压偏高 +5%',          values=[0.05 0 0];
            case '电压偏高 +10%',         values=[0.10 0 0];
            case '频率偏低 -0.5 Hz',      values=[0 -0.5 0];
            case '频率偏低 -0.2 Hz',      values=[0 -0.2 0];
            case '频率偏低 -0.1 Hz',      values=[0 -0.1 0];
            case '频率偏高 +0.1 Hz',      values=[0 0.1 0];
            case '频率偏高 +0.2 Hz',      values=[0 0.2 0];
            case '频率偏高 +0.5 Hz',      values=[0 0.5 0];
            case '相角滞后 -20°',         values=[0 0 -20];
            case '相角滞后 -10°',         values=[0 0 -10];
            case '相角超前 +5°',          values=[0 0 5];
            case '相角超前 +10°',         values=[0 0 10];
            case '相角超前 +20°',         values=[0 0 20];
            case '相角超前 +30°',         values=[0 0 30];
            case '综合失配',              values=[0.08 0.25 15];
            otherwise,                   values=[duField.Value dfField.Value dpField.Value];
        end
        duField.Value=values(1); dfField.Value=values(2); dpField.Value=values(3);
        if ~state.running, state.currentPhi=dpField.Value; end
        updateIndicators();
        appendEvent(sprintf('工况切换：%s',preset.Value));
    end

    function parameterChanged(~,~)
        preset.Value='自定义';
        if ~state.running, state.currentPhi=dpField.Value; end
        updateIndicators();
    end

    function startRun(~,~)
        if state.running, return; end
        if strcmp(dataMode.Value,'实时Simulink仿真')
            runLiveSimulation();
            return;
        end
        if state.time>=state.endTime, resetStateOnly(); resetVisuals(); end
        state.running=true;
        startButton.Enable='off';
        pauseButton.Enable='on';
        if strcmp(state.mode,'replay')
            setStatus('真实仿真结果回放中',c.cyan);appendEvent(['开始回放：' replaySource.Value]);
        else
            setStatus('发电机升速运行',c.cyan);appendEvent('发电机启动，等待同期检查。');
        end
        if strcmp(simTimer.Running,'off'), start(simTimer); end
    end

    function runLiveSimulation()
        startButton.Enable='off';batchButton.Enable='off';exportResultButton.Enable='off';
        setStatus('正在调用Simulink/PSB求解器',c.cyan);
        appendEvent(sprintf('提交PSB工况：ΔU=%+.3f pu，Δf=%+.3f Hz，Δφ=%+.1f°，t合闸=%.3f s。', ...
            duField.Value,dfField.Value,dpField.Value,tCloseField.Value));
        dlg=uiprogressdlg(fig,'Title','实时PSB仿真','Message','正在编译并求解单机—无穷大系统……', ...
            'Indeterminate','on','Cancelable','off');
        drawnow;
        try
            addpath(singleSourceDir);
            liveResult=run_single_psb_case(duField.Value,dfField.Value,dpField.Value,tCloseField.Value, ...
                'StopTime',max(0.50,tCloseField.Value+0.30),'SaveResult',true,'CaseName',preset.Value);
            replayData=liveResult.data;
            replayData.irms=slidingThreePhaseRms(replayData.t, ...
                [replayData.ia replayData.ib replayData.ic],gridFrequency_Hz);
            close(dlg);
            resetStateOnly();resetVisuals();
            setDigitalSources('同步机测量','同步机测量','同步机测量','同步机测量','同步机测量');
            exportResultButton.Enable='on';batchButton.Enable='on';
            pauseButton.Enable='on';locateCloseButton.Enable='on';
            state.running=true;startButton.Enable='off';
            setStatus('PSB实算完成 · 正在播放本次结果',c.green);
            appendEvent(sprintf('PSB实算完成：Ipeak=%.1f A，Ppeak=%.3f pu，Qpeak=%.3f pu。', ...
                liveResult.metrics.I_peak_A,liveResult.metrics.P_peak_pu,liveResult.metrics.Q_peak_pu));
            if strlength(string(liveResult.savedMatFile))>0
                appendEvent(['本次结果已归档：' liveResult.savedMatFile]);
            end
            if strcmp(simTimer.Running,'off'),start(simTimer);end
        catch ME
            try close(dlg);catch,end
            startButton.Enable='on';batchButton.Enable='on';
            setStatus('PSB仿真失败',c.red);
            appendEvent(['PSB仿真失败：' ME.message]);
            uialert(fig,getReport(ME,'extended','hyperlinks','off'),'实时Simulink仿真失败');
        end
    end

    function runBatchStudy(~,~)
        if state.running,emergencyStop();end
        batchStopRequested=false;
        startButton.Enable='off';batchButton.Enable='off';exportResultButton.Enable='off';
        dlg=uiprogressdlg(fig,'Title','19组PSB标准工况','Message','准备批量仿真……', ...
            'Value',0,'Cancelable','on');
        setStatus('PSB批量仿真运行中',c.cyan);
        appendEvent('开始运行电压5组、频率7组、相角7组，共19组真实PSB工况。');
        drawnow;
        try
            addpath(singleSourceDir);
            summary=run_single_psb_batch('CloseTime',tCloseField.Value, ...
                'StopTime',max(0.50,tCloseField.Value+0.30), ...
                'ProgressFcn',@updateBatchProgress,'StopFcn',@stopBatchRequested);
            if summary.canceled
                close(dlg);startButton.Enable='on';batchButton.Enable='on';
                setStatus(sprintf('批量仿真已停止 · 已完成 %d/%d',summary.completedCases,summary.totalCases),c.yellow);
                appendEvent(['部分结果已保存：' summary.outputDir]);
                uialert(fig,sprintf('已在当前工况结束后停止。\n完成 %d/%d 组，部分结果已保存到：\n%s', ...
                    summary.completedCases,summary.totalCases,summary.outputDir),'批量仿真已停止','Icon','warning');
                return;
            end
            dlg.Message='正在生成理论—仿真同口径比较……';drawnow;
            compare_psb_enhanced_theory(summary.outputDir);
            activeResultDir=summary.outputDir;
            singleResultFile=summary.matFile;
            batchMetricsFile=summary.csvFile;
            enhancedComparisonFile=fullfile(activeResultDir,'单机PSB_增强理论首周波RMS比较.csv');
            singleCache=[];
            loadAnalysisData();refreshTheoryComparison();refreshBatchResults();
            close(dlg);
            startButton.Enable='on';batchButton.Enable='on';
            setStatus('19组PSB工况全部完成',c.green);
            appendEvent(['批量结果已归档：' summary.outputDir]);
            uialert(fig,sprintf('19组真实PSB工况已完成。\n\n结果目录：\n%s',summary.outputDir), ...
                '批量仿真完成','Icon','success');
            clear summary;
        catch ME
            try close(dlg);catch,end
            startButton.Enable='on';batchButton.Enable='on';
            setStatus('批量仿真失败',c.red);
            appendEvent(['批量仿真失败：' ME.message]);
            uialert(fig,getReport(ME,'extended','hyperlinks','off'),'批量仿真失败');
        end

        function updateBatchProgress(k,n,caseInfo)
            if ~isvalid(dlg),return;end
            if dlg.CancelRequested
                batchStopRequested=true;
                dlg.Message=sprintf('已请求停止，将在当前工况结束后保存结果（%d/%d）',k,n);
                drawnow limitrate;return;
            end
            dlg.Value=min(1,max(0,k/max(n,1)));
            dlg.Message=sprintf('已完成 %d/%d，当前：%s',k,n,caseInfo.name);
            drawnow limitrate;
        end

        function tf=stopBatchRequested()
            tf=batchStopRequested;
        end
    end

    function openPsbModel(~,~)
        try
            load_system(singleModelFile);open_system('psb_generator_sync_demo');
            appendEvent('已打开单机—无穷大系统PSB模型。');
        catch ME
            uialert(fig,ME.message,'模型打开失败');
        end
    end

    function exportCurrentResult(~,~)
        if isempty(fieldnames(replayData))
            uialert(fig,'当前没有可导出的仿真数据。','无可用数据');return;
        end
        d=replayData;
        T=table(d.t,d.ugen,d.ugrid,d.ia,d.ib,d.ic,d.fgen,d.irms,d.urms,d.phi, ...
            d.p,d.q,d.te,d.omega,d.delta,'VariableNames', ...
            {'Time_s','UgenA_kV','UgridA_kV','Ia_A','Ib_A','Ic_A','Frequency_Hz', ...
            'I_RMS_A','U_LL_RMS_kV','DeltaPhi_deg','P_pu','Q_pu','Te_pu','Omega_pu','Delta_deg'});
        stamp=char(datetime('now','Format','yyyyMMdd_HHmmss'));
        defaultName=['PSB当前工况_' stamp '.csv'];
        [file,path]=uiputfile('*.csv','导出当前仿真数据',fullfile(demoRoot,defaultName));
        if isequal(file,0),return;end
        writetable(T,fullfile(path,file),'Encoding','UTF-8');
        appendEvent(['当前波形数据已导出：' fullfile(path,file)]);
    end

    function pauseReplay(~,~)
        if strcmp(simTimer.Running,'on'),stop(simTimer);end
        if ~state.running
            setStatus('当前没有正在播放的结果',c.orange);return;
        end
        state.running=false;startButton.Enable='on';pauseButton.Enable='off';
        if strcmp(dataMode.Value,'教学近似')
            startButton.Text='继续运行';setStatus('教学演示已暂停',c.yellow);
        else
            startButton.Text='继续回放';setStatus('结果回放已暂停',c.yellow);
        end
        appendEvent(sprintf('在 t=%.3f s 暂停。',state.time));
    end

    function locateCloseCycle(~,~)
        if isempty(fieldnames(replayData))
            uialert(fig,'请先载入或运行一个PSB工况。','没有可定位的数据');return;
        end
        if strcmp(simTimer.Running,'on'),stop(simTimer);end
        state.running=false;pauseButton.Enable='off';startButton.Enable='on';
        seekReplay(min(replayData.t(end),replayData.closeTime+1/gridFrequency_Hz));
        setStatus('已定位合闸后首周波',c.blue);
        appendEvent(sprintf('定位到合闸后首周波末端：t=%.3f s。',state.time));
    end

    function seekReplay(targetTime)
        resetStateOnly();
        ix=replayData.t<=targetTime;
        if ~any(ix),[~,k]=min(abs(replayData.t-targetTime));ix(k)=true;end
        fields={'t','ugen','ugrid','ia','ib','ic','fgen','irms','urms','phi','p','q','te','omega','delta'};
        for kk=1:numel(fields)
            name=fields{kk};state.(name)=replayData.(name)(ix,:);
        end
        state.time=state.t(end);state.currentPhi=lastFinite(state.phi,state.currentPhi);
        state.currentFrequency=lastFinite(state.fgen,state.currentFrequency);
        state.currentVoltage=lastFinite(state.urms,state.currentVoltage);
        state.currentCurrent=lastFinite(state.irms,state.currentCurrent);
        state.currentP=lastFinite(state.p,nan);state.currentQ=lastFinite(state.q,nan);
        state.currentTe=lastFinite(state.te,nan);state.currentOmega=lastFinite(state.omega,nan);
        state.currentDelta=lastFinite(state.delta,nan);state.breakerClosed=state.time>=state.closeTime;
        refreshPlots();updateMeters();updateProcessDiagram();updateIndicators();
    end

    function openActiveResultFolder(~,~)
        if ~isfolder(activeResultDir)
            uialert(fig,'当前有效结果目录不存在。','无法打开结果目录');return;
        end
        winopen(activeResultDir);
        appendEvent(['打开结果目录：' activeResultDir]);
    end

    function closeBreaker(~,~)
        if strcmp(state.mode,'replay')
            appendEvent('真实回放模式中，断路器状态由原始仿真数据时间轴控制。');
            return;
        end
        if ~state.running
            appendEvent('合闸失败：发电机尚未启动。');
            setStatus('请先启动发电机',c.orange);
            return;
        end
        if state.breakerClosed
            appendEvent('断路器已经处于合闸状态。');
            return;
        end
        [allowed,uok,fok,pok]=syncPermission();
        if protectionCheck.Value && ~allowed
            appendEvent(sprintf('同期保护闭锁：压差=%d，频差=%d，相角=%d。',uok,fok,pok));
            setStatus('同期条件不满足，合闸闭锁',c.orange);
            return;
        end
        state.breakerClosed=true;
        state.closeTime=state.time;
        state.closePhi=state.currentPhi;
        mismatch=sqrt((1+duField.Value)^2+1-2*(1+duField.Value)*cosd(state.closePhi));
        state.impactCurrent=min(2400,60+1450*mismatch+500*abs(dfField.Value));
        if allowed
            appendEvent(sprintf('同期合闸成功：预计冲击 %.0f A RMS。',state.impactCurrent));
        else
            appendEvent(sprintf('强制非同期合闸：预计冲击 %.0f A RMS。',state.impactCurrent));
        end
        setStatus('断路器已合闸 · 并网暂态',c.green);
        updateProcessDiagram();
    end

    function emergencyStop(varargin)
        if strcmp(simTimer.Running,'on'), stop(simTimer); end
        state.running=false;
        state.breakerClosed=false;
        startButton.Enable='on';
        pauseButton.Enable='off';
        setStatus('试验已急停 · 断路器分闸',c.red);
        appendEvent('执行急停：断路器分闸，仿真暂停。');
        updateProcessDiagram();
        updateIndicators();
    end

    function resetRun(varargin)
        if strcmp(simTimer.Running,'on'), stop(simTimer); end
        resetStateOnly();
        resetVisuals();
        updateIndicators();
        pauseButton.Enable='off';
        if strcmp(dataMode.Value,'真实结果回放')
            startButton.Text='启动回放';
        elseif strcmp(dataMode.Value,'实时Simulink仿真')
            startButton.Text='运行Simulink';
        else
            startButton.Text='启动发电机';
        end
        appendEvent('试验数据已复位。');
    end

%% 嵌套函数：仿真与显示
    function timerTick(~,~)
        if ~isvalid(fig), return; end
        try
            advanceSimulation();
            refreshPlots();
            updateMeters();
            updateProcessDiagram();
            updateIndicators();
            if state.time>=state.endTime
                stop(simTimer); state.running=false; startButton.Enable='on';pauseButton.Enable='off';
                if strcmp(dataMode.Value,'实时Simulink仿真')
                    batchButton.Enable='on';exportResultButton.Enable='on';
                    setStatus('PSB实算结果播放完成',c.green);
                    appendEvent(sprintf('%.2f s PSB实算结果播放完成。',state.endTime));
                else
                    setStatus('试验播放完成',c.green);
                    appendEvent(sprintf('%.2f s 试验过程播放完成。',state.endTime));
                end
            end
            drawnow limitrate nocallbacks;
        catch ME
            if strcmp(simTimer.Running,'on'), stop(simTimer); end
            state.running=false; startButton.Enable='on';pauseButton.Enable='off';
            setStatus('运行异常',c.red);
            appendEvent(['运行异常：' ME.message]);
        end
    end

    function advanceSimulation()
        if strcmp(state.mode,'replay')
            advanceReplay();
            return;
        end
        t0=state.time;
        t1=min(simulationEnd,t0+frameStep);
        tt=(t0+sampleStep:sampleStep:t1)';
        if isempty(tt), state.time=t1; return; end

        du=duField.Value; df=dfField.Value; phi0=dpField.Value;
        if state.breakerClosed
            tau=max(0,tt-state.closeTime);
            phi=state.closePhi.*exp(-tau/0.75).*cos(2*pi*1.15*tau);
            fgen=gridFrequency_Hz + df.*exp(-tau/0.85).*cos(2*pi*0.70*tau);
            urms=nominalVoltage_kV.*(1+du.*exp(-tau/0.55).*cos(2*pi*1.05*tau));
            isteady=35+280*abs(du)+60*abs(df);
            irms=isteady+state.impactCurrent.*exp(-tau/0.24).*(0.72+0.28*cos(2*pi*2.0*tau));
            ia=sqrt(2).*irms.*sin(2*pi*gridFrequency_Hz.*tt-deg2rad(68)) ...
                +0.45*state.impactCurrent.*exp(-tau/0.075);
            ib=sqrt(2).*irms.*sin(2*pi*gridFrequency_Hz.*tt-2*pi/3-deg2rad(68));
            ic=sqrt(2).*irms.*sin(2*pi*gridFrequency_Hz.*tt+2*pi/3-deg2rad(68));
        else
            phi=wrapTo180Local(phi0+360*df.*tt);
            fgen=gridFrequency_Hz+df+zeros(size(tt));
            urms=nominalVoltage_kV*(1+du)+zeros(size(tt));
            irms=zeros(size(tt)); ia=irms; ib=irms; ic=irms;
        end
        ugridPk=nominalVoltage_kV/sqrt(3)*sqrt(2);
        ugenPk=urms/sqrt(3)*sqrt(2);
        ugrid=ugridPk.*sin(2*pi*gridFrequency_Hz.*tt);
        ugen=ugenPk.*sin(2*pi*gridFrequency_Hz.*tt+deg2rad(phi));

        state.t=[state.t;tt];
        state.ugen=[state.ugen;ugen]; state.ugrid=[state.ugrid;ugrid];
        state.ia=[state.ia;ia]; state.ib=[state.ib;ib]; state.ic=[state.ic;ic];
        state.fgen=[state.fgen;fgen]; state.irms=[state.irms;irms];
        state.urms=[state.urms;urms]; state.phi=[state.phi;phi];
        p=0.65*(1-exp(-max(0,tt-state.closeTime)/.45));
        q=2.8*du.*exp(-max(0,tt-state.closeTime)/.65);
        te=p;omega=fgen/gridFrequency_Hz;delta=phi;
        if ~state.breakerClosed,p(:)=0;q(:)=0;te(:)=0;end
        state.p=[state.p;p];state.q=[state.q;q];state.te=[state.te;te];state.omega=[state.omega;omega];state.delta=[state.delta;delta];
        state.time=t1;
        state.currentPhi=phi(end); state.currentFrequency=fgen(end);
        state.currentVoltage=urms(end); state.currentCurrent=irms(end);
        state.currentP=p(end);state.currentQ=q(end);state.currentTe=te(end);state.currentOmega=omega(end);state.currentDelta=delta(end);
        state.visualTheta=state.visualTheta+2*pi*(0.42+0.04*(fgen(end)-50))*frameStep;
    end

    function advanceReplay()
        t0=state.time;t1=min(state.endTime,t0+frameStep*playbackRate());
        ix=replayData.t>t0 & replayData.t<=t1;
        if ~any(ix)
            [~,nearest]=min(abs(replayData.t-t1));ix(nearest)=true;
        end
        fields={'t','ugen','ugrid','ia','ib','ic','fgen','irms','urms','phi','p','q','te','omega','delta'};
        for kk=1:numel(fields)
            name=fields{kk};values=replayData.(name);state.(name)=[state.(name);values(ix,:)];
        end
        state.time=t1;state.currentPhi=lastFinite(replayData.phi(ix),state.currentPhi);
        state.currentFrequency=lastFinite(replayData.fgen(ix),state.currentFrequency);
        state.currentVoltage=lastFinite(replayData.urms(ix),state.currentVoltage);
        state.currentCurrent=lastFinite(replayData.irms(ix),state.currentCurrent);
        state.currentP=lastFinite(replayData.p(ix),nan);state.currentQ=lastFinite(replayData.q(ix),nan);
        state.currentTe=lastFinite(replayData.te(ix),nan);state.currentOmega=lastFinite(replayData.omega(ix),nan);
        state.currentDelta=lastFinite(replayData.delta(ix),nan);
        state.breakerClosed=state.time>=state.closeTime;
        if state.breakerClosed && ~state.closeLogged
            state.closeLogged=true;appendEvent(sprintf('原始仿真断路器在 %.3f s 合闸。',state.closeTime));
        end
        state.visualTheta=state.visualTheta+2*pi*.42*frameStep;
    end

    function value=lastFinite(x,fallback)
        x=x(isfinite(x));if isempty(x),value=fallback;else,value=x(end);end
    end

    function rate=playbackRate()
        switch playbackSpeed.Value
            case '0.25×',rate=.25;
            case '0.5×', rate=.5;
            case '2×',   rate=2;
            otherwise,  rate=1;
        end
    end

    function refreshPlots()
        set(hUgen,'XData',state.t,'YData',state.ugen);
        set(hUgrid,'XData',state.t,'YData',state.ugrid);
        set(hIa,'XData',state.t,'YData',state.ia);
        set(hIb,'XData',state.t,'YData',state.ib);
        set(hIc,'XData',state.t,'YData',state.ic);
        set(hFgen,'XData',state.t,'YData',state.fgen);
        set(hFgrid,'XData',state.t,'YData',gridFrequency_Hz+zeros(size(state.t)));
        set(hP,'XData',state.t,'YData',state.p);set(hQ,'XData',state.t,'YData',state.q);
        set(hOmega,'XData',state.t,'YData',state.omega);
        % 为便于同轴观察，功角按100缩放；仪表仍显示真实角度。
        set(hDelta,'XData',state.t,'YData',state.delta/100);
        set(hTe,'XData',state.t,'YData',state.te);
        if strcmp(state.mode,'approx')
            electricalWindow=min(teachingElectricalWindow,max(.10,state.endTime));
            trendWindow=min(teachingTrendWindow,max(.10,state.endTime));
        else
            electricalWindow=min(scopeWindow,max(.10,state.endTime));
            trendWindow=electricalWindow;
        end
        electricalXmin=max(0,state.time-electricalWindow);
        electricalXmax=max(electricalWindow,state.time);
        trendXmin=max(0,state.time-trendWindow);
        trendXmax=max(trendWindow,state.time);
        xlim(axVoltage,[electricalXmin electricalXmax]);
        xlim(axCurrent,[electricalXmin electricalXmax]);
        xlim(axFrequency,[trendXmin trendXmax]);
        xlim(axPower,[trendXmin trendXmax]);
        xlim(axMotion,[trendXmin trendXmax]);
        xlim(axTorque,[trendXmin trendXmax]);
        voltageLimit=max(11,ceil(max(abs([state.ugen;state.ugrid]),[],'omitnan')/10)*10);
        if ~isfinite(voltageLimit),voltageLimit=11;end
        ylim(axVoltage,[-voltageLimit voltageLimit]);
        if strcmp(state.mode,'approx')
            recent=state.t>=electricalXmin;
            currentPeak=max(abs([state.ia(recent);state.ib(recent);state.ic(recent)]),[],'omitnan');
            if isempty(currentPeak)||~isfinite(currentPeak),currentPeak=0;end
            currentLimit=max(100,ceil(1.10*currentPeak/100)*100);
        else
            currentLimit=max(500,ceil(max(abs([state.ia;state.ib;state.ic]))/500)*500);
        end
        ylim(axCurrent,[-currentLimit currentLimit]);
        recentTrend=state.t>=trendXmin;
        freqMin=min(state.fgen(recentTrend),[],'omitnan');freqMax=max(state.fgen(recentTrend),[],'omitnan');
        if isempty(freqMin)||~isfinite(freqMin),freqMin=48;freqMax=52;end
        if strcmp(state.mode,'approx')
            freqPad=max(.05,.15*(freqMax-freqMin));
            ylim(axFrequency,[min(49.75,freqMin-freqPad) max(50.25,freqMax+freqPad)]);
        else
            ylim(axFrequency,[min(48,freqMin-.2) max(52,freqMax+.2)]);
        end
        setAxisFromData(axPower,[state.p;state.q],[-1 1]);
        setAxisFromData(axMotion,[state.omega;state.delta/100],[-.5 1.5]);
        setAxisFromData(axTorque,state.te,[-1 1]);
        refreshCloseMarkers();
    end

    function refreshCloseMarkers()
        for markerIndex=1:numel(hCloseMarker)
            yl=ylim(scopeAxes(markerIndex));
            if isfinite(state.closeTime)
                set(hCloseMarker(markerIndex),'XData',[state.closeTime state.closeTime],'YData',yl);
            else
                set(hCloseMarker(markerIndex),'XData',[nan nan],'YData',yl);
            end
        end
    end

    function setAxisFromData(ax,data,fallback)
        data=data(isfinite(data));if isempty(data),ylim(ax,fallback);return;end
        lo=min(data);hi=max(data);span=max(.1,hi-lo);ylim(ax,[lo-.15*span hi+.15*span]);
    end

    function updateMeters()
        voltageGauge.Value=min(max(state.currentVoltage,voltageGauge.Limits(1)),voltageGauge.Limits(2));
        currentGauge.Value=min(max(state.currentCurrent,currentGauge.Limits(1)),currentGauge.Limits(2));
        frequencyGauge.Value=min(max(state.currentFrequency,frequencyGauge.Limits(1)),frequencyGauge.Limits(2));
        phaseGauge.Value=min(max(state.currentPhi,phaseGauge.Limits(1)),phaseGauge.Limits(2));
        voltageValue.Text=sprintf('%.2f kV',state.currentVoltage);
        currentValue.Text=sprintf('%.0f A',state.currentCurrent);
        frequencyValue.Text=sprintf('%.3f Hz',state.currentFrequency);
        phaseValue.Text=sprintf('%+.1f deg',state.currentPhi);
        setDigitalValue(powerPValue,state.currentP,'pu');setDigitalValue(powerQValue,state.currentQ,'pu');
        setDigitalValue(torqueValue,state.currentTe,'pu');setDigitalValue(speedValue,state.currentOmega,'pu');
        setDigitalValue(deltaValue,state.currentDelta,'deg');
        clockText.Text=sprintf('t = %.2f s',state.time);
        updateSyncVisuals();
    end

    function setDigitalValue(label,value,unit)
        if isfinite(value),label.Text=sprintf('%+.3f %s',value,unit);else,label.Text=['-- ' unit];end
    end

    function updateProcessDiagram()
        for kk=1:3
            a=state.visualTheta+(kk-1)*2*pi/3;
            set(diagram.rotor(kk),'XData',[15 15+8*cos(a)],'YData',[25 25+8*sin(a)]);
        end
        if state.breakerClosed
            set(diagram.breakerBlade,'XData',[49 56],'YData',[25 25],'Color',c.green);
            diagram.stateText.String='断路器：合闸'; diagram.stateText.Color=c.green;
            diagram.flow.Visible='on';
            diagram.flow.XData=56+mod([0 7 14]+state.time*12,22);
            diagram.syncText.String=sprintf('电能传输中  |  I = %.0f A  |  Δφ = %+.1f°', ...
                state.currentCurrent,state.currentPhi);
            diagram.syncText.Color=c.cyan;
        else
            set(diagram.breakerBlade,'XData',[49 56],'YData',[25 32],'Color',c.red);
            diagram.stateText.String='断路器：分闸'; diagram.stateText.Color=c.red;
            diagram.flow.Visible='off';
            if state.running
                diagram.syncText.String=sprintf('待同期  |  ΔU = %+.3f pu  Δf = %+.3f Hz  Δφ = %+.1f°', ...
                    duField.Value,state.currentFrequency-gridFrequency_Hz,state.currentPhi);
                diagram.syncText.Color=c.yellow;
            else
                diagram.syncText.String='等待发电机启动'; diagram.syncText.Color=c.inkMuted;
            end
        end
    end

    function updateIndicators(varargin)
        [allowed,uok,fok,pok]=syncPermission();
        setLampColor(uLamp,uok); setLampColor(fLamp,fok); setLampColor(pLamp,pok);
        if allowed
            permitLamp.Color=c.green; permitLabel.Text='允许合闸'; permitLabel.FontColor=c.green;
        elseif protectionCheck.Value
            permitLamp.Color=c.red; permitLabel.Text='合闸闭锁'; permitLabel.FontColor=c.red;
        else
            permitLamp.Color=c.orange; permitLabel.Text='保护退出'; permitLabel.FontColor=c.orange;
        end
    end

    function [allowed,uok,fok,pok]=syncPermission()
        if state.running
            phiNow=state.currentPhi; fNow=state.currentFrequency;
        else
            phiNow=dpField.Value; fNow=gridFrequency_Hz+dfField.Value;
        end
        uok=abs(duField.Value)<0.05;
        fok=abs(fNow-gridFrequency_Hz)<0.1;
        pok=abs(phiNow)<5;
        allowed=uok&&fok&&pok;
    end

    function setLampColor(lampHandle,ok)
        if ok, lampHandle.Color=c.green; else, lampHandle.Color=c.red; end
    end

%% 嵌套函数：状态管理
    function s=initialState()
        s=struct('running',false,'breakerClosed',false,'time',0,'closeTime',nan, ...
            'closePhi',0,'impactCurrent',0,'currentPhi',0,'currentFrequency',50, ...
            'currentVoltage',0,'currentCurrent',0,'currentP',nan,'currentQ',nan, ...
            'currentTe',nan,'currentOmega',nan,'currentDelta',nan, ...
            'visualTheta',0,'mode','approx','endTime',simulationEnd, ...
            'voltageBase',nominalVoltage_kV,'closeLogged',false, ...
            't',[],'ugen',[],'ugrid',[],'ia',[],'ib',[],'ic',[], ...
            'fgen',[],'irms',[],'urms',[],'phi',[],'p',[],'q',[], ...
            'te',[],'omega',[],'delta',[]);
    end

    function resetStateOnly()
        state=initialState();
        if any(strcmp(dataMode.Value,{'真实结果回放','实时Simulink仿真'})) && ~isempty(fieldnames(replayData))
            state.mode='replay';state.endTime=replayData.t(end);state.closeTime=replayData.closeTime;
            state.voltageBase=replayData.meta.voltageBase;
            state.currentPhi=replayData.phi(1);state.currentFrequency=replayData.fgen(1);
            state.currentVoltage=replayData.urms(1);state.currentCurrent=replayData.irms(1);
            state.currentP=replayData.p(1);state.currentQ=replayData.q(1);state.currentTe=replayData.te(1);
            state.currentOmega=replayData.omega(1);state.currentDelta=replayData.delta(1);
        else
            state.mode='approx';state.endTime=simulationEnd;state.voltageBase=nominalVoltage_kV;
            state.currentPhi=dpField.Value;
            state.currentFrequency=gridFrequency_Hz+dfField.Value;
            state.currentVoltage=nominalVoltage_kV*(1+duField.Value);
            state.currentOmega=state.currentFrequency/gridFrequency_Hz;
            state.currentDelta=state.currentPhi;
        end
        startButton.Enable='on';
    end

    function resetVisuals()
        set(hUgen,'XData',nan,'YData',nan); set(hUgrid,'XData',nan,'YData',nan);
        set(hIa,'XData',nan,'YData',nan); set(hIb,'XData',nan,'YData',nan); set(hIc,'XData',nan,'YData',nan);
        set(hFgen,'XData',nan,'YData',nan); set(hFgrid,'XData',nan,'YData',nan);
        set(hP,'XData',nan,'YData',nan);set(hQ,'XData',nan,'YData',nan);
        set(hOmega,'XData',nan,'YData',nan);set(hDelta,'XData',nan,'YData',nan);
        set(hTe,'XData',nan,'YData',nan);
        if strcmp(state.mode,'approx')
            electricalWindow=teachingElectricalWindow;trendWindow=teachingTrendWindow;
            initialCurrentLimit=100;initialFrequencyLimits=[49.75 50.25];
        else
            electricalWindow=scopeWindow;trendWindow=scopeWindow;
            initialCurrentLimit=500;initialFrequencyLimits=[48 52];
        end
        xlim(axVoltage,[0 electricalWindow]); ylim(axVoltage,[-11 11]);
        xlim(axCurrent,[0 electricalWindow]); ylim(axCurrent,[-initialCurrentLimit initialCurrentLimit]);
        xlim(axFrequency,[0 trendWindow]); ylim(axFrequency,initialFrequencyLimits);
        xlim(axPower,[0 trendWindow]);ylim(axPower,[-1.5 1.5]);
        xlim(axMotion,[0 trendWindow]);ylim(axMotion,[-20 20]);
        xlim(axTorque,[0 trendWindow]);ylim(axTorque,[-1.5 1.5]);
        refreshCloseMarkers();
        voltageGauge.Value=0; currentGauge.Value=0; frequencyGauge.Value=50; phaseGauge.Value=0;
        voltageValue.Text='0.00 kV'; currentValue.Text='0 A'; frequencyValue.Text='50.000 Hz'; phaseValue.Text='0.0 deg';
        powerPValue.Text='-- pu';powerQValue.Text='-- pu';torqueValue.Text='-- pu';speedValue.Text='-- pu';deltaValue.Text='-- deg';
        clockText.Text='t = 0.00 s';
        setStatus('系统待机',c.muted);
        updateProcessDiagram();
        updateSyncVisuals();
    end

    function setStatus(message,colorValue)
        statusText.Text=message; statusText.FontColor=c.ink; statusLamp.Color=colorValue;
    end

    function appendEvent(message)
        source=string(dataMode.Value);
        newRow=table(state.time,string(message),source,'VariableNames',eventRecords.Properties.VariableNames);
        eventRecords=[eventRecords;newRow];
        first=max(1,height(eventRecords)-7);eventTable.Data=eventRecords(first:end,:);
        if height(eventRecords)>0,scroll(eventTable,'bottom');end
    end

    function exportEvents(~,~)
        if isempty(eventRecords)||height(eventRecords)==0
            uialert(fig,'当前没有可导出的事件。','事件记录为空');return;
        end
        stamp=char(datetime('now','Format','yyyyMMdd_HHmmss'));
        defaultName=['并网试验事件_' stamp '.csv'];
        [file,path]=uiputfile('*.csv','导出事件时间轴',fullfile(demoRoot,defaultName));
        if isequal(file,0),return;end
        writetable(eventRecords,fullfile(path,file),'Encoding','UTF-8');
        appendEvent(['事件时间轴已导出：' fullfile(path,file)]);
    end

    function clearEvents(~,~)
        eventRecords=eventRecords([],:);eventTable.Data=eventRecords;
    end

    function timerError(~,event)
        if isvalid(fig)
            setStatus('定时器异常',c.red);
            appendEvent(['定时器异常：' event.Data.Message]);
        end
    end

    function closeApp(~,~)
        try
            if strcmp(simTimer.Running,'on'), stop(simTimer); end
            delete(simTimer);
        catch
        end
        delete(fig);
    end

    function fileName=locateLatestBatchFile(rootDir)
        fileName='';
        if isfolder(rootDir)
            listing=dir(rootDir);
            listing=listing([listing.isdir]);
            names={listing.name};
            keep=~ismember(names,{'.','..'}) & ~startsWith(names,'archive_');
            listing=listing(keep);
            [~,order]=sort([listing.datenum],'descend');listing=listing(order);
            for ii=1:numel(listing)
                candidate=fullfile(listing(ii).folder,listing(ii).name,'PSB_19工况完整结果.mat');
                if isfile(candidate),fileName=candidate;break;end
            end
        end
        if isempty(fileName)
            legacy=fullfile(projectRoot,'02_单机并网实验','results','psb_generator_sync_results.mat');
            if isfile(legacy),fileName=legacy;else,error('未找到可回放的单机PSB批次结果。');end
        end
    end

    function y=wrapTo180Local(x)
        y=mod(x+180,360)-180;
    end
end
