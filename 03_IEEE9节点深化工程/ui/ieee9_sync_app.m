function fig = ieee9_sync_app()
% IEEE 9节点同步发电机并网高级课程设计平台。
% UI只负责参数、调用、显示和结果管理；仿真算法统一使用src目录函数。

root = ieee9_project_root();
projectRoot = fileparts(root);
resultRoot = fullfile(root,'results','2026-09-12');
reportDir = fullfile(projectRoot,'07_课程设计报告_LaTeX');
reportPdf = fullfile(reportDir,'课程设计报告.pdf');
pictureDir = fullfile(reportDir,'pictures');

fig = uifigure('Name','电力系统保护与控制课程设计——发电机并网仿真工作台', ...
    'Position',[35 30 1450 880],'Color',[0.955 0.965 0.980]);
main = uigridlayout(fig,[3 1]);
main.RowHeight = {70,'1x',170};
main.Padding = [12 10 12 10];
main.RowSpacing = 8;

%% 顶部标题与全局状态
header = uipanel(main,'BackgroundColor',[0.88 0.93 0.98],'BorderType','line');
hg = uigridlayout(header,[1 5]);
hg.ColumnWidth = {'1x',150,150,120,105}; hg.Padding = [16 7 12 7];
uilabel(hg,'Text','电力系统保护与控制课程设计｜同步发电机并网仿真工作台', ...
    'FontSize',22,'FontWeight','bold','FontColor',[0.08 0.20 0.34]);
globalLamp = uilamp(hg,'Color',[0.20 0.80 0.35]);
globalStatus = uilabel(hg,'Text','系统就绪','FontWeight','bold','FontColor',[0.08 0.20 0.34]);
uibutton(hg,'Text','打开报告','Icon','', 'ButtonPushedFcn',@(~,~)openPath(reportPdf));
uibutton(hg,'Text','结果目录','ButtonPushedFcn',@(~,~)openPath(resultRoot));

tabs = uitabgroup(main);
tabHome = uitab(tabs,'Title','项目总览');
tabSingle = uitab(tabs,'Title','单机并网');
tabIEEE9 = uitab(tabs,'Title','IEEE9并网');
tabAuto = uitab(tabs,'Title','自动同期');
tabControl = uitab(tabs,'Title','AVR与调速');
tabStability = uitab(tabs,'Title','暂态稳定性');
tabResults = uitab(tabs,'Title','结果与报告');

%% 全局日志
logPanel = uipanel(main,'Title','运行日志与状态','FontWeight','bold');
logGrid = uigridlayout(logPanel,[1 2]);
logGrid.ColumnWidth = {'1x',120}; logGrid.Padding = [6 5 6 5];
logBox = uitextarea(logGrid,'Editable','off','FontName','Consolas', ...
    'Value',{'界面已启动。所有仿真均调用工程src目录中的已验证函数。'});
logButtons = uigridlayout(logGrid,[4 1]); logButtons.RowHeight = {'1x','1x','1x','1x'};
uibutton(logButtons,'Text','检查环境','ButtonPushedFcn',@checkEnvironment);
uibutton(logButtons,'Text','清空日志','ButtonPushedFcn',@(~,~)set(logBox,'Value',{}));
uibutton(logButtons,'Text','刷新结果','ButtonPushedFcn',@(~,~)refreshAll());
uibutton(logButtons,'Text','打开工程','ButtonPushedFcn',@(~,~)openPath(root));

allRunButtons = gobjects(0);

%% 1 项目总览
homeGrid = uigridlayout(tabHome,[2 3]);
homeGrid.RowHeight = {190,'1x'}; homeGrid.ColumnWidth = {330,'1x',330};
homeGrid.Padding = [12 12 12 12];

overview = uipanel(homeGrid,'Title','工程状态','FontWeight','bold');
overview.Layout.Row = 1; overview.Layout.Column = 1;
og = uigridlayout(overview,[6 2]); og.ColumnWidth={155,'1x'};
addStatusRow(og,1,'SPS / powerlib',~isempty(which('powerlib')));
addStatusRow(og,2,'IEEE9模型',exist(fullfile(root,'models','IEEE9_SynchronousGridConnection_Phasor.slx'),'file')~=0);
addStatusRow(og,3,'单机PSB模型',exist(fullfile(projectRoot,'02_单机并网实验','models','psb_generator_sync_demo.slx'),'file')~=0);
addStatusRow(og,4,'理论比较结果',exist(fullfile(resultRoot,'04_理论与仿真对比','theory_simulation_summary.csv'),'file')==2);
addStatusRow(og,5,'课程设计报告',exist(reportPdf,'file')==2);
addStatusRow(og,6,'MATLAB版本',true,version('-release'));

homeImagePanel = uipanel(homeGrid,'Title','IEEE 9节点一次系统图','FontWeight','bold');
homeImagePanel.Layout.Row = [1 2]; homeImagePanel.Layout.Column = 2;
hi = uigridlayout(homeImagePanel,[1 1]);
topologyPng = fullfile(root,'diagrams','IEEE_9_Bus_System_Single_Line_Diagram.png');
if exist(topologyPng,'file')
    uiimage(hi,'ImageSource',topologyPng,'ScaleMethod','fit');
else
    uilabel(hi,'Text','一次系统图未找到','HorizontalAlignment','center');
end

quick = uipanel(homeGrid,'Title','答辩快速入口','FontWeight','bold');
quick.Layout.Row = 1; quick.Layout.Column = 3;
qg = uigridlayout(quick,[5 1]);
addRunButton(qg,'理想同期（ΔU=0, Δf=0, Δφ=0）',@(~,~)applyPresetAndRun('理想同期'));
addRunButton(qg,'典型非同期（Δφ=20°）',@(~,~)applyPresetAndRun('相角+20°'));
addRunButton(qg,'自动同期允许/闭锁演示',@(~,~)runTask('自动同期演示',@run_ieee9_auto_sync_demo));
addRunButton(qg,'Bus 5故障稳定性',@(~,~)runTask('Bus5三相故障稳定性',@run_ieee9_fault_stability));
uibutton(qg,'Text','打开Simulink主模型','ButtonPushedFcn',@(~,~)openModel('IEEE9_SynchronousGridConnection_Phasor'));

workflow = uipanel(homeGrid,'Title','推荐演示流程','FontWeight','bold');
workflow.Layout.Row = 2; workflow.Layout.Column = 1;
wg = uigridlayout(workflow,[1 1]);
uitextarea(wg,'Editable','off','Value',{ ...
    '1. 检查环境和模型状态'; ...
    '2. 展示一次系统图与Simulink模型'; ...
    '3. 运行理想同期作为基准'; ...
    '4. 运行20°相角差比较冲击'; ...
    '5. 展示自动同期许可/闭锁'; ...
    '6. 展示AVR、调速与暂态稳定性'; ...
    '7. 打开理论比较和课程报告'});

summaryPanel = uipanel(homeGrid,'Title','已验证成果','FontWeight','bold');
summaryPanel.Layout.Row = 2; summaryPanel.Layout.Column = 3;
sg = uigridlayout(summaryPanel,[1 1]);
uitextarea(sg,'Editable','off','Value',{ ...
    '• 单机PSB：7组典型同期工况'; ...
    '• IEEE9：17组电压/频率/相角工况'; ...
    '• 自动同期：允许与三类闭锁测试'; ...
    '• AVR：6组参数扫描'; ...
    '• Bus5故障：CCT位于0.15～0.20 s'; ...
    '• 理论趋势：R²=0.896/0.936/0.996'});

%% 2 单机并网
singleGrid = uigridlayout(tabSingle,[2 3]);
singleGrid.RowHeight={210,'1x'}; singleGrid.ColumnWidth={300,'1x',350};
singleGrid.Padding=[12 12 12 12];
singleCtrl = uipanel(singleGrid,'Title','单机—无穷大系统','FontWeight','bold');
singleCtrl.Layout.Row=1;singleCtrl.Layout.Column=1;
scg=uigridlayout(singleCtrl,[6 1]);
uilabel(scg,'Text','真实SPS/PSB电磁暂态模型','FontWeight','bold');
uilabel(scg,'Text','同步机—线路RL—断路器—无穷大电网');
addRunButton(scg,'运行7组单机PSB工况',@runSingleMachineBatch);
uibutton(scg,'Text','打开单机模型','ButtonPushedFcn',@(~,~)openSingleModel());
uibutton(scg,'Text','打开单机结果','ButtonPushedFcn',@(~,~)openPath(fullfile(projectRoot,'02_单机并网实验','results')));
uibutton(scg,'Text','显示最新结果图','ButtonPushedFcn',@(~,~)showImage(singleImage,fullfile(projectRoot,'02_单机并网实验','results','psb_generator_sync_results.png')));

singleImagePanel=uipanel(singleGrid,'Title','单机PSB结果','FontWeight','bold');
singleImagePanel.Layout.Row=[1 2];singleImagePanel.Layout.Column=2;
sig=uigridlayout(singleImagePanel,[1 1]);
singleImage=uiimage(sig,'ScaleMethod','fit');
showImage(singleImage,fullfile(projectRoot,'02_单机并网实验','results','psb_generator_sync_results.png'));

singleMetricsPanel=uipanel(singleGrid,'Title','典型峰值电流','FontWeight','bold');
singleMetricsPanel.Layout.Row=[1 2];singleMetricsPanel.Layout.Column=3;
smg=uigridlayout(singleMetricsPanel,[2 1]);smg.RowHeight={'1x',80};
singleTable=uitable(smg,'ColumnEditable',false);
singleNote=uitextarea(smg,'Editable','off','Value',{'理论近似用于解释趋势；PSB结果包含同步机内部暂态、直流分量和离散合闸影响。'});
loadSingleMetrics();

%% 3 IEEE9并网
ieeeGrid=uigridlayout(tabIEEE9,[2 3]);
ieeeGrid.RowHeight={230,'1x'};ieeeGrid.ColumnWidth={320,'1x',370};ieeeGrid.Padding=[12 12 12 12];
paramPanel=uipanel(ieeeGrid,'Title','G1同期参数','FontWeight','bold');paramPanel.Layout.Row=1;paramPanel.Layout.Column=1;
pg=uigridlayout(paramPanel,[7 2]);pg.ColumnWidth={145,'1x'};
uilabel(pg,'Text','预设工况');preset=uidropdown(pg,'Items',{'理想同期','电压+10%','电压-10%','频率+0.5Hz','频率-0.5Hz','相角+20°','相角-20°'},'Value','理想同期','ValueChangedFcn',@presetChanged);
uilabel(pg,'Text','ΔU / pu');du=uieditfield(pg,'numeric','Value',0,'Limits',[-0.2 0.2],'ValueChangedFcn',@updateSyncIndicators);
uilabel(pg,'Text','Δf / Hz');df=uieditfield(pg,'numeric','Value',0,'Limits',[-1 1],'ValueChangedFcn',@updateSyncIndicators);
uilabel(pg,'Text','Δφ / deg');dp=uieditfield(pg,'numeric','Value',0,'Limits',[-180 180],'ValueChangedFcn',@updateSyncIndicators);
uilabel(pg,'Text','合闸时刻 / s');tc=uieditfield(pg,'numeric','Value',1,'Limits',[0.1 10]);
runOne=addRunButton(pg,'运行单次IEEE9同期',@runSingleCase);runOne.Layout.Column=[1 2];
openMain=uibutton(pg,'Text','打开主模型','ButtonPushedFcn',@(~,~)openModel('IEEE9_SynchronousGridConnection_Phasor'));openMain.Layout.Column=[1 2];

wavePanel=uipanel(ieeeGrid,'Title','单次工况波形','FontWeight','bold');wavePanel.Layout.Row=[1 2];wavePanel.Layout.Column=2;
waveGrid=uigridlayout(wavePanel,[2 2]);
axI=uiaxes(waveGrid);title(axI,'G1三相电流');grid(axI,'on');
axPQ=uiaxes(waveGrid);title(axPQ,'G1有功/无功');grid(axPQ,'on');
axW=uiaxes(waveGrid);title(axW,'G1转速');grid(axW,'on');
axD=uiaxes(waveGrid);title(axD,'G1功角');grid(axD,'on');

metricPanel=uipanel(ieeeGrid,'Title','当前工况指标','FontWeight','bold');metricPanel.Layout.Row=1;metricPanel.Layout.Column=3;
mg=uigridlayout(metricPanel,[2 1]);mg.RowHeight={'1x',45};
metricTable=uitable(mg,'ColumnName',{'指标','数值','单位'},'Data',cell(7,3));
caseStatus=uilabel(mg,'Text','等待运行','HorizontalAlignment','center','FontWeight','bold','BackgroundColor',[.90 .93 .96]);

batchPanel=uipanel(ieeeGrid,'Title','批量研究与校准','FontWeight','bold');batchPanel.Layout.Row=2;batchPanel.Layout.Column=3;
bpg=uigridlayout(batchPanel,[5 1]);
addRunButton(bpg,'运行全部17组同期工况',@(~,~)runTask('同期条件批处理',@run_ieee9_controlled_cases));
addRunButton(bpg,'同期相角校准',@(~,~)runTask('同期相角校准',@calibrate_ieee9_closing_angle));
addRunButton(bpg,'理论与仿真比较',@(~,~)runTask('理论与仿真比较',@run_theory_simulation_comparison));
uibutton(bpg,'Text','查看批量汇总图','ButtonPushedFcn',@(~,~)openPath(fullfile(resultRoot,'02_同期与控制','ieee9_controlled_case_summary.png')));
uibutton(bpg,'Text','打开同期结果目录','ButtonPushedFcn',@(~,~)openPath(fullfile(resultRoot,'02_同期与控制')));

%% 4 自动同期
autoGrid=uigridlayout(tabAuto,[2 3]);autoGrid.RowHeight={250,'1x'};autoGrid.ColumnWidth={'1x','1x','1x'};autoGrid.Padding=[18 18 18 18];
autoParam=uipanel(autoGrid,'Title','断路器两侧偏差','FontWeight','bold');autoParam.Layout.Row=1;autoParam.Layout.Column=1;
apg=uigridlayout(autoParam,[5 2]);
uilabel(apg,'Text','运行模式');syncMode=uiswitch(apg,'slider','Items',{'手动','自动'},'Value','自动');
uilabel(apg,'Text','ΔU / pu');autoDU=uieditfield(apg,'numeric','Value',0,'Limits',[-.2 .2],'ValueChangedFcn',@updateAutoLamps);
uilabel(apg,'Text','Δf / Hz');autoDF=uieditfield(apg,'numeric','Value',0,'Limits',[-1 1],'ValueChangedFcn',@updateAutoLamps);
uilabel(apg,'Text','Δφ / deg');autoDP=uieditfield(apg,'numeric','Value',0,'Limits',[-180 180],'ValueChangedFcn',@updateAutoLamps);
copyParamButton=uibutton(apg,'Text','载入IEEE9参数','ButtonPushedFcn',@copyIEEEParams);
copyParamButton.Layout.Column=[1 2];

conditionPanel=uipanel(autoGrid,'Title','同期条件判定','FontWeight','bold');conditionPanel.Layout.Row=1;conditionPanel.Layout.Column=2;
cpg=uigridlayout(conditionPanel,[4 3]);cpg.ColumnWidth={120,70,'1x'};
uilabel(cpg,'Text','电压条件');uLamp=uilamp(cpg);uState=uilabel(cpg,'Text','|ΔU| < 0.05 pu');
uilabel(cpg,'Text','频率条件');fLamp=uilamp(cpg);fState=uilabel(cpg,'Text','|Δf| < 0.10 Hz');
uilabel(cpg,'Text','相角条件');pLamp=uilamp(cpg);pState=uilabel(cpg,'Text','|Δφ| < 5°');
uilabel(cpg,'Text','合闸许可');permitLamp=uilamp(cpg);permitText=uilabel(cpg,'Text','');

autoAction=uipanel(autoGrid,'Title','自动同期操作','FontWeight','bold');autoAction.Layout.Row=1;autoAction.Layout.Column=3;
aag=uigridlayout(autoAction,[5 1]);
addRunButton(aag,'运行自动同期允许/闭锁测试',@(~,~)runTask('自动同期演示',@run_ieee9_auto_sync_demo));
uibutton(aag,'Text','打开自动同期模型','ButtonPushedFcn',@(~,~)openModel('IEEE9_AutoSynchronizing_Phasor'));
uibutton(aag,'Text','查看测试结果表','ButtonPushedFcn',@(~,~)loadAutoTable());
uibutton(aag,'Text','允许条件预设','ButtonPushedFcn',@(~,~)setAutoValues(0.03,0.05,3));
uibutton(aag,'Text','闭锁条件预设','ButtonPushedFcn',@(~,~)setAutoValues(0.08,0.2,10));

logicPanel=uipanel(autoGrid,'Title','逻辑与测试结果','FontWeight','bold');logicPanel.Layout.Row=2;logicPanel.Layout.Column=[1 3];
lag=uigridlayout(logicPanel,[1 2]);lag.ColumnWidth={360,'1x'};
logicText=uitextarea(lag,'Editable','off','FontName','Consolas','Value',{ ...
    'Voltage_OK = abs(DeltaU) < 0.05'; ...
    'Frequency_OK = abs(DeltaF) < 0.10'; ...
    'Phase_OK = abs(DeltaPhi) < 5'; ...
    'Permit = Voltage_OK AND Frequency_OK'; ...
    '         AND Phase_OK AND t>=t_close'; ...
    ''; ...
    '说明：当前偏差量由MATLAB工况变量输入。'});
autoTable=uitable(lag,'ColumnEditable',false);
loadAutoTable(); updateAutoLamps();

%% 5 AVR与调速
ctrlGrid=uigridlayout(tabControl,[2 3]);ctrlGrid.RowHeight={220,'1x'};ctrlGrid.ColumnWidth={310,'1x',380};ctrlGrid.Padding=[12 12 12 12];
ctrlAction=uipanel(ctrlGrid,'Title','控制实验','FontWeight','bold');ctrlAction.Layout.Row=1;ctrlAction.Layout.Column=1;
cag=uigridlayout(ctrlAction,[6 1]);
addRunButton(cag,'运行AVR与调速器实验',@(~,~)runTask('AVR和调速器实验',@run_ieee9_avr_governor_demo));
addRunButton(cag,'运行AVR参数优化',@(~,~)runTask('AVR参数优化',@optimize_ieee9_avr));
uibutton(cag,'Text','打开控制模型','ButtonPushedFcn',@(~,~)openModel('IEEE9_Controlled_AVR_Governor_Phasor'));
uibutton(cag,'Text','加载指标','ButtonPushedFcn',@(~,~)loadControlTables());
uilabel(cag,'Text','当前扫描：Ka={0.2,0.5,1.0}','HorizontalAlignment','center');
uilabel(cag,'Text','Ta={0.05,0.10}s','HorizontalAlignment','center');

ctrlImagePanel=uipanel(ctrlGrid,'Title','三机电压与转速响应','FontWeight','bold');ctrlImagePanel.Layout.Row=[1 2];ctrlImagePanel.Layout.Column=2;
cig=uigridlayout(ctrlImagePanel,[1 1]);ctrlImage=uiimage(cig,'ScaleMethod','fit');
showImage(ctrlImage,fullfile(resultRoot,'02_同期与控制','ieee9_avr_governor_response.png'));

ctrlTablePanel=uipanel(ctrlGrid,'Title','控制指标与优化结果','FontWeight','bold');ctrlTablePanel.Layout.Row=[1 2];ctrlTablePanel.Layout.Column=3;
ctg=uigridlayout(ctrlTablePanel,[2 1]);
controlTable=uitable(ctg,'ColumnEditable',false);
optimizationTable=uitable(ctg,'ColumnEditable',false);
loadControlTables();

%% 6 暂态稳定性
stabGrid=uigridlayout(tabStability,[2 3]);stabGrid.RowHeight={220,'1x'};stabGrid.ColumnWidth={310,'1x',380};stabGrid.Padding=[12 12 12 12];
stabAction=uipanel(stabGrid,'Title','Bus 5三相故障','FontWeight','bold');stabAction.Layout.Row=1;stabAction.Layout.Column=1;
sag=uigridlayout(stabAction,[6 1]);
uilabel(sag,'Text','故障发生：0.50 s','FontWeight','bold','HorizontalAlignment','center');
uilabel(sag,'Text','清除时刻：0.55/0.60/0.65/0.70 s','HorizontalAlignment','center');
addRunButton(sag,'运行故障稳定性批处理',@(~,~)runTask('Bus5三相故障稳定性',@run_ieee9_fault_stability));
uibutton(sag,'Text','打开故障模型','ButtonPushedFcn',@(~,~)openModel('IEEE9_TransientStability_Phasor'));
uibutton(sag,'Text','加载稳定性结果','ButtonPushedFcn',@(~,~)loadStability());
stabVerdict=uilabel(sag,'Text','CCT：0.15～0.20 s','FontSize',16,'FontWeight','bold','HorizontalAlignment','center','FontColor',[0.75 0.20 0.10]);

stabImagePanel=uipanel(stabGrid,'Title','典型故障响应','FontWeight','bold');stabImagePanel.Layout.Row=[1 2];stabImagePanel.Layout.Column=2;
stig=uigridlayout(stabImagePanel,[1 1]);stabImage=uiimage(stig,'ScaleMethod','fit');
showImage(stabImage,fullfile(resultRoot,'03_暂态稳定性','ieee9_bus5_fault_response.png'));

stabTablePanel=uipanel(stabGrid,'Title','清除时间与稳定性','FontWeight','bold');stabTablePanel.Layout.Row=[1 2];stabTablePanel.Layout.Column=3;
stg=uigridlayout(stabTablePanel,[2 1]);stg.RowHeight={'1x',100};
stabilityTable=uitable(stg,'ColumnEditable',false);
stabNote=uitextarea(stg,'Editable','off','Value',{'判据：最大三机功角差<180°、速度有限且切除后重新收敛。','相量模型用于机电暂态，不代表毫秒级EMT波形。'});
loadStability();

%% 7 结果与报告
resultGrid=uigridlayout(tabResults,[2 3]);resultGrid.RowHeight={70,'1x'};resultGrid.ColumnWidth={310,'1x',430};resultGrid.Padding=[12 12 12 12];
resultToolbar=uipanel(resultGrid,'BorderType','none');resultToolbar.Layout.Row=1;resultToolbar.Layout.Column=[1 3];
rtg=uigridlayout(resultToolbar,[1 6]);rtg.ColumnWidth={120,220,110,110,'1x',150};
uilabel(rtg,'Text','结果类别','FontWeight','bold');
resultCategory=uidropdown(rtg,'Items',{'同期与控制','暂态稳定性','理论与仿真对比','单机PSB'},'Value','同期与控制','ValueChangedFcn',@(~,~)refreshResultList());
uibutton(rtg,'Text','刷新','ButtonPushedFcn',@(~,~)refreshResultList());
uibutton(rtg,'Text','打开文件','ButtonPushedFcn',@(~,~)openSelectedResult());
uilabel(rtg,'Text','支持预览PNG和CSV；MAT文件可打开所在目录。');
uibutton(rtg,'Text','课程设计报告PDF','ButtonPushedFcn',@(~,~)openPath(reportPdf));

listPanel=uipanel(resultGrid,'Title','文件列表','FontWeight','bold');listPanel.Layout.Row=2;listPanel.Layout.Column=1;
rlg=uigridlayout(listPanel,[1 1]);resultList=uilistbox(rlg,'ValueChangedFcn',@(~,~)previewSelectedResult());
previewPanel=uipanel(resultGrid,'Title','图片预览','FontWeight','bold');previewPanel.Layout.Row=2;previewPanel.Layout.Column=2;
rpg=uigridlayout(previewPanel,[1 1]);resultImage=uiimage(rpg,'ScaleMethod','fit');
dataPanel=uipanel(resultGrid,'Title','表格预览','FontWeight','bold');dataPanel.Layout.Row=2;dataPanel.Layout.Column=3;
rdg=uigridlayout(dataPanel,[1 1]);resultTable=uitable(rdg,'ColumnEditable',false);

refreshResultList(); updateSyncIndicators(); refreshAll();

%% 嵌套工具函数
    function addStatusRow(parent,row,labelText,isOK,varargin)
        lab=uilabel(parent,'Text',labelText);lab.Layout.Row=row;lab.Layout.Column=1;
        if ~isempty(varargin)
            val=varargin{1}; color=[.15 .55 .20];
        elseif isOK
            val='正常'; color=[.15 .60 .25];
        else
            val='缺失'; color=[.80 .20 .15];
        end
        out=uilabel(parent,'Text',val,'FontWeight','bold','FontColor',color);out.Layout.Row=row;out.Layout.Column=2;
    end

    function b=addRunButton(parent,textValue,callback)
        b=uibutton(parent,'Text',textValue,'ButtonPushedFcn',callback,'BackgroundColor',[0.86 0.92 0.98]);
        allRunButtons(end+1)=b;
    end

    function appendLog(msg)
        if isempty(msg),return;end
        stamp=datestr(now,'HH:MM:SS');v=logBox.Value;if ischar(v),v={v};end
        lines=splitlines(string(msg)); lines=lines(strlength(lines)>0);
        for ii=1:numel(lines),v=[v;{sprintf('[%s] %s',stamp,lines(ii))}];end %#ok<AGROW>
        logBox.Value=v;scroll(logBox,'bottom');drawnow;
    end

    function setBusy(tf,message)
        if tf
            fig.Pointer='watch';globalLamp.Color=[1.00 .65 .10];globalStatus.Text=message;
            for ii=1:numel(allRunButtons),if isvalid(allRunButtons(ii)),allRunButtons(ii).Enable='off';end,end
        else
            fig.Pointer='arrow';globalLamp.Color=[.20 .80 .35];globalStatus.Text='系统就绪';
            for ii=1:numel(allRunButtons),if isvalid(allRunButtons(ii)),allRunButtons(ii).Enable='on';end,end
        end
        drawnow;
    end

    function runTask(name,fun)
        appendLog([name '：开始']);setBusy(true,['正在运行：' name]);
        cleanup=onCleanup(@()setBusy(false)); %#ok<NASGU>
        try
            txt=evalc('fun();');appendLog(strtrim(txt));appendLog([name '：完成']);
            refreshAll();
        catch ME
            appendLog([name '：失败 - ' ME.message]);
            uialert(fig,getReport(ME,'basic','hyperlinks','off'),[name '失败']);
        end
    end

    function checkEnvironment(~,~)
        appendLog(['MATLAB：' version]);
        appendLog(['powerlib：' which('powerlib')]);
        appendLog(['Simulink许可证：' num2str(license('test','Simulink'))]);
        appendLog(['SPS许可证：' num2str(license('test','Power_System_Blocks'))]);
        appendLog(['报告：' reportPdf]);
    end

    function openPath(pathValue)
        if exist(pathValue,'file') || exist(pathValue,'dir'),winopen(pathValue);else,uialert(fig,['未找到：' pathValue],'文件不存在');end
    end

    function openModel(modelName)
        try,open_system(ieee9_model_file(modelName));catch ME,uialert(fig,ME.message,'模型打开失败');end
    end

    function openSingleModel()
        f=fullfile(projectRoot,'02_单机并网实验','models','psb_generator_sync_demo.slx');
        if exist(f,'file'),open_system(f);else,uialert(fig,'单机PSB模型不存在。','模型缺失');end
    end

    function runSingleMachineBatch(~,~)
        scriptFile=fullfile(projectRoot,'02_单机并网实验','start_single_machine_demo.m');
        runTask('单机PSB七工况',@()run(scriptFile));loadSingleMetrics();
        showImage(singleImage,fullfile(projectRoot,'02_单机并网实验','results','psb_generator_sync_results.png'));
    end

    function presetChanged(~,~)
        setIEEEPreset(preset.Value);updateSyncIndicators();
    end

    function setIEEEPreset(name)
        switch name
            case '理想同期',du.Value=0;df.Value=0;dp.Value=0;
            case '电压+10%',du.Value=.10;df.Value=0;dp.Value=0;
            case '电压-10%',du.Value=-.10;df.Value=0;dp.Value=0;
            case '频率+0.5Hz',du.Value=0;df.Value=.5;dp.Value=0;
            case '频率-0.5Hz',du.Value=0;df.Value=-.5;dp.Value=0;
            case '相角+20°',du.Value=0;df.Value=0;dp.Value=20;
            case '相角-20°',du.Value=0;df.Value=0;dp.Value=-20;
        end
    end

    function applyPresetAndRun(name)
        tabs.SelectedTab=tabIEEE9;preset.Value=name;setIEEEPreset(name);updateSyncIndicators();runSingleCase();
    end

    function updateSyncIndicators(varargin)
        ok=abs(du.Value)<.05 && abs(df.Value)<.1 && abs(dp.Value)<5;
        if ok,caseStatus.Text='同期条件满足';caseStatus.BackgroundColor=[.78 .95 .80];
        else,caseStatus.Text='非同期工况（用于冲击研究）';caseStatus.BackgroundColor=[1.00 .88 .72];end
    end

    function runSingleCase(varargin)
        name=sprintf('IEEE9单次同期：dU=%+.3f, df=%+.3f, dphi=%+.1f',du.Value,df.Value,dp.Value);
        appendLog([name '：开始']);setBusy(true,'正在运行单次IEEE9同期');
        cleanup=onCleanup(@()setBusy(false)); %#ok<NASGU>
        try
            [txt,res]=evalc('run_ieee9_single_case(du.Value,df.Value,dp.Value,tc.Value)');
            appendLog(strtrim(txt));appendLog([name '：完成']);showMetrics(res);showLatestSingleWaveforms();refreshResultList();
        catch ME
            appendLog([name '：失败 - ' ME.message]);uialert(fig,getReport(ME,'basic','hyperlinks','off'),'单次同期失败');
        end
    end

    function showMetrics(res)
        metricTable.Data={ ...
            '冲击电流',res.I_peak_A,'A';'有功峰值',res.P_peak_pu,'pu';'无功峰值',res.Q_peak_pu,'pu'; ...
            '转矩峰值',res.Te_peak_pu,'pu';'最大转速偏差',res.OmegaDeviationMax_pu,'pu'; ...
            '最大功角',res.DeltaAbsMax_deg,'deg';'合闸时刻',res.t_close_s,'s'};
    end

    function showLatestSingleWaveforms()
        d=fullfile(resultRoot,'02_同期与控制','single_case');files=dir(fullfile(d,'*.mat'));if isempty(files),return;end
        [~,ix]=max([files.datenum]);S=load(fullfile(d,files(ix).name),'out','result');out=S.out;r=S.result;
        I=out.get('G1_I');m=out.get('G1_m');pe=m.Output_active_power___Peo__pu_;qe=m.Output_reactive_power__Qeo__pu_;
        w=m.Mechanical.Rotor_speed__wm___pu_;ang=m.Load_angle___delta___deg_;
        cla(axI);plot(axI,I.Time,real(I.Data));grid(axI,'on');xline(axI,r.t_close_s,'k--');xlabel(axI,'Time / s');ylabel(axI,'A');
        cla(axPQ);plot(axPQ,pe.Time,pe.Data,qe.Time,qe.Data);grid(axPQ,'on');xline(axPQ,r.t_close_s,'k--');legend(axPQ,'P','Q');xlabel(axPQ,'Time / s');ylabel(axPQ,'pu');
        cla(axW);plot(axW,w.Time,w.Data);grid(axW,'on');xline(axW,r.t_close_s,'k--');xlabel(axW,'Time / s');ylabel(axW,'pu');
        cla(axD);plot(axD,ang.Time,ang.Data);grid(axD,'on');xline(axD,r.t_close_s,'k--');xlabel(axD,'Time / s');ylabel(axD,'deg');
        showMetrics(r);
    end

    function copyIEEEParams(~,~)
        autoDU.Value=du.Value;autoDF.Value=df.Value;autoDP.Value=dp.Value;updateAutoLamps();
    end

    function setAutoValues(a,b,c)
        autoDU.Value=a;autoDF.Value=b;autoDP.Value=c;updateAutoLamps();
    end

    function updateAutoLamps(varargin)
        uok=abs(autoDU.Value)<.05;fok=abs(autoDF.Value)<.1;pok=abs(autoDP.Value)<5;
        setLamp(uLamp,uok);setLamp(fLamp,fok);setLamp(pLamp,pok);setLamp(permitLamp,uok&&fok&&pok);
        if uok&&fok&&pok,permitText.Text='允许合闸';permitText.FontColor=[.05 .55 .15];else,permitText.Text='闭锁断路器';permitText.FontColor=[.80 .10 .10];end
    end

    function setLamp(lampHandle,ok)
        if ok,lampHandle.Color=[.10 .80 .25];else,lampHandle.Color=[.90 .15 .10];end
    end

    function loadSingleMetrics()
        f=fullfile(projectRoot,'02_单机并网实验','results','psb_theory_vs_simulation.csv');
        if exist(f,'file'),singleTable.Data=readtable(f,'VariableNamingRule','preserve','Encoding','UTF-8');end
    end

    function loadAutoTable()
        f=fullfile(resultRoot,'02_同期与控制','auto_sync_demo_results.csv');if exist(f,'file'),autoTable.Data=readtable(f,'VariableNamingRule','preserve');end
    end

    function loadControlTables()
        f1=fullfile(resultRoot,'02_同期与控制','ieee9_avr_governor_metrics.csv');
        f2=fullfile(resultRoot,'02_同期与控制','ieee9_avr_optimization.csv');
        if exist(f1,'file'),controlTable.Data=readtable(f1,'VariableNamingRule','preserve');end
        if exist(f2,'file'),optimizationTable.Data=readtable(f2,'VariableNamingRule','preserve');end
        showImage(ctrlImage,fullfile(resultRoot,'02_同期与控制','ieee9_avr_governor_response.png'));
    end

    function loadStability()
        f=fullfile(resultRoot,'03_暂态稳定性','ieee9_bus5_fault_stability.csv');
        if exist(f,'file')
            T=readtable(f,'VariableNamingRule','preserve');stabilityTable.Data=T;
            stableDur=T.FaultDuration_s(logical(T.Stable));unstableDur=T.FaultDuration_s(~logical(T.Stable));
            if ~isempty(stableDur)&&~isempty(unstableDur),stabVerdict.Text=sprintf('CCT：%.2f～%.2f s',max(stableDur),min(unstableDur));end
        end
        showImage(stabImage,fullfile(resultRoot,'03_暂态稳定性','ieee9_bus5_fault_response.png'));
    end

    function showImage(imageHandle,fileName)
        if exist(fileName,'file'),imageHandle.ImageSource=fileName;imageHandle.Visible='on';else,imageHandle.Visible='off';end
    end

    function dirValue=currentResultDir()
        switch resultCategory.Value
            case '同期与控制',dirValue=fullfile(resultRoot,'02_同期与控制');
            case '暂态稳定性',dirValue=fullfile(resultRoot,'03_暂态稳定性');
            case '理论与仿真对比',dirValue=fullfile(resultRoot,'04_理论与仿真对比');
            otherwise,dirValue=fullfile(projectRoot,'02_单机并网实验','results');
        end
    end

    function refreshResultList()
        d=currentResultDir();files=[dir(fullfile(d,'*.png'));dir(fullfile(d,'*.csv'));dir(fullfile(d,'*.mat'));dir(fullfile(d,'*.md'))];
        resultList.Items={files.name};resultImage.Visible='off';resultTable.Data=table();
        if ~isempty(files),resultList.Value=files(1).name;previewSelectedResult();end
    end

    function previewSelectedResult()
        if isempty(resultList.Items),return;end
        f=fullfile(currentResultDir(),resultList.Value);[~,~,ext]=fileparts(f);
        switch lower(ext)
            case '.png',showImage(resultImage,f);resultTable.Data=table();
            case '.csv',resultImage.Visible='off';try,resultTable.Data=readtable(f,'VariableNamingRule','preserve','Encoding','UTF-8');catch,resultTable.Data=readtable(f,'VariableNamingRule','preserve');end
            otherwise,resultImage.Visible='off';resultTable.Data=table({'双击“打开文件”查看该结果。'},'VariableNames',{'说明'});
        end
    end

    function openSelectedResult()
        if isempty(resultList.Items),return;end;openPath(fullfile(currentResultDir(),resultList.Value));
    end

    function refreshAll()
        loadSingleMetrics();loadAutoTable();loadControlTables();loadStability();refreshResultList();
        if exist(fullfile(resultRoot,'02_同期与控制','single_case'),'dir'),showLatestSingleWaveforms();end
    end
end
