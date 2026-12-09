function fig = interactive_sync_console()
%INTERACTIVE_SYNC_CONSOLE 设备级实时操作台：操作调速器/励磁手柄完成并网与调频调压。
%
%   与旧版"参数试验台"不同，本界面直接暴露物理手柄：
%     原动机/调速器：转速给定 n_ref（同步器）→ 并网前决定频率，并网后决定有功
%     励磁系统：电压给定 Uref（AVR）或励磁电势 Efd（手动）→ 决定机端电压与无功
%     断路器：手动合闸/分闸，允许"非同期强行合闸"并给出冲击电流
%
%   物理背景为有限容量等值电网（并网后系统频率会随功率变动），
%   动态由 finite_grid_step.m 积分，稳态关系由 steady_state_panel 展示。
%   全部数值与 steady_state_regulation.m 的解析工作点一致
%   （见 run_dynamic_stability_check.m）。
%
%   绘图采用持久句柄（只更新属性，不每帧重建对象），保证刷新流畅；
%   定时器回调均带 isvalid/try 防护，避免关窗或复位时的竞态报错。

p0 = closed_loop_sync_parameters();
f0 = p0.f0;
dt = 0.005;              % 积分步长
timerPeriod = 0.06;      % 定时器周期 / s（约 16 fps，兼顾流畅与渲染开销）
speedItems = [0.5 1 2 4];
speedNames = {'0.5×','1×','2×','4×'};
simSpeed = 1;
steps = max(1, round(simSpeed*timerPeriod/dt));

X = [deg2rad(p0.initialPhaseDeg); p0.initialFrequency/f0; p0.initialVoltage;
     0; p0.initialEfd; 1.0; 0];
closed = false; holdTimer = 0; simTime = 0;
peakSinceClose = 0;
running = true; tm = [];
hist = struct('t',0,'f',X(2)*f0,'v',X(3),'P',0,'Q',0,'d',rad2deg(X(1)),'I',0);
xWin = [0 30];           % 曲线滚动时间窗（分档滚动，避免每帧重排坐标区）
wallTic = tic;           % 用于壁钟时间补偿仿真倍率

col.bg=[.05 .08 .12]; col.panel=[.09 .13 .18]; col.panel2=[.12 .17 .23];
col.blue=[.10 .55 .95]; col.green=[.18 .78 .38]; col.red=[.92 .24 .25];
col.amber=[1 .65 .08]; col.gray=[.5 .54 .58]; col.text=[.88 .92 .97];
col.ok=[.18 .78 .38]; col.bad=[.92 .24 .25];

%% ---------------- 窗体与根布局 ----------------
fig = uifigure('Name','同步发电机设备级实时操作台','Position',[30 20 1560 950], ...
    'Color',col.bg,'CloseRequestFcn',@closeApp);
root = uigridlayout(fig,[2 3]);
root.RowHeight={64,'1x'}; root.ColumnWidth={336,'1x',322};
root.BackgroundColor=col.bg; root.Padding=[6 6 6 6]; root.RowSpacing=6; root.ColumnSpacing=6;

head = uipanel(root,'BackgroundColor',[.05 .20 .34],'BorderType','none');
head.Layout.Row=1; head.Layout.Column=[1 3];
hg = uigridlayout(head,[1 4]); hg.ColumnWidth={'1x',300,230,140};
uilabel(hg,'Text','发电机并网与调频调压 实时操作台','FontSize',21,'FontWeight','bold','FontColor','white');
stateLabel = uilabel(hg,'Text','● 等待并网','FontSize',17,'FontWeight','bold', ...
    'FontColor',col.amber,'HorizontalAlignment','center');
syncSummary = uilabel(hg,'Text','Δφ --  Δf --  ΔU --','FontSize',13,'FontColor',[.8 .87 .95]);
clockLabel = uilabel(hg,'Text','t = 0.00 s','FontSize',15,'FontColor','white','HorizontalAlignment','right');

%% ---------------- 左：设备操作台 ----------------
leftPanel = uipanel(root,'Title','设备操作台','FontWeight','bold','ForegroundColor','white', ...
    'BackgroundColor',col.panel,'Scrollable','on');
leftPanel.Layout.Row=2; leftPanel.Layout.Column=1;
lg = uigridlayout(leftPanel,[16 1]);
lg.RowHeight={20,52,52,20,52,52,52,20,52,52,20,26,40,20,38,120};
lg.Padding=[8 4 8 6]; lg.RowSpacing=2; lg.BackgroundColor=col.panel;

sec(lg,1,'原动机 / 调速器（调频）');
[nRefSlider,nRefEdit] = sliderRow(lg,2,'① 转速给定 n_ref（同步器）/ Hz',[49.0 51.0],50.00,[49 49.5 50 50.5 51],@(v)live(v));
[droopSlider,~] = sliderRow(lg,3,'② 调差率 R（并网后生效）',[0.01 0.10],p0.gov.droop,[0.01 0.05 0.10],@(v)live(v));
sec(lg,4,'励磁系统（调压）');
modeDrop = uidropdown(lg,'Items',{'AVR 自动调压','手动固定励磁'},'Value','AVR 自动调压', ...
    'FontColor',col.text,'BackgroundColor',col.panel2,'ValueChangedFcn',@(s,e)onMode());
modeDrop.Layout.Row=5;
[uRefSlider,uRefEdit] = sliderRow(lg,6,'③ 电压给定 U_ref（AVR）/ pu',[0.90 1.10],1.00,[0.90 1.00 1.10],@(v)live(v));
[efdSlider,efdEdit] = sliderRow(lg,7,'④ 手动励磁 Efd / pu',[0.60 1.40],1.00,[0.6 0.8 1.0 1.2 1.4],@(v)live(v));
sec(lg,8,'电网 / 负荷扰动');
[pLoadSlider,~] = sliderRow(lg,9,'⑤ 网侧有功负荷 / pu',[0 1.0],p0.grid.PloadRef,[0 0.25 0.5 0.75 1],@(v)live(v));
[kGridSlider,~] = sliderRow(lg,10,'⑥ 网侧频率刚度 Kgrid',[1 8],p0.grid.Kgrid,[1 3 5 8],@(v)live(v));
sec(lg,11,'同期与断路器');
assistBox = uicheckbox(lg,'Text','同期辅助：自动微调转速追相（接管①）','Value',false, ...
    'FontColor',col.text,'FontSize',11);
assistBox.Layout.Row=12;
btns = uigridlayout(lg,[1 2]); btns.Layout.Row=13; btns.Padding=[0 0 0 0]; btns.ColumnSpacing=6;
closeBtn = uibutton(btns,'Text','合闸','FontWeight','bold','FontSize',14, ...
    'BackgroundColor',col.green,'FontColor','white','ButtonPushedFcn',@closeBreaker);
tripBtn = uibutton(btns,'Text','紧急分闸','FontWeight','bold','FontSize',14, ...
    'BackgroundColor',col.red,'FontColor','white','Enable','off','ButtonPushedFcn',@tripBreaker);
sec(lg,14,'运行控制');
runRow = uigridlayout(lg,[1 3]); runRow.Layout.Row=15; runRow.Padding=[0 0 0 0]; runRow.ColumnSpacing=5;
runBtn = uibutton(runRow,'Text','暂停','FontWeight','bold','FontSize',13, ...
    'BackgroundColor',col.amber,'FontColor','white','ButtonPushedFcn',@toggleRun);
resetBtn = uibutton(runRow,'Text','复位','FontWeight','bold','FontSize',13,'ButtonPushedFcn',@resetAll);
speedDrop = uidropdown(runRow,'Items',speedNames,'Value','1×','ValueChangedFcn',@onSpeed);
tip = uitextarea(lg,'Editable','off','FontSize',11,'Value', ...
    {'并网前：③ 调励磁把机端电压抬到 1 pu；① 把转速给定调到 50 Hz。'; ...
     '追相：把 ① 微调到 50±(0.02~0.08) Hz（须 |Δf|≤0.1），相角以 频差×360°/s 扫过；'; ...
     '同期表指向 12 点 → 三灯全绿保持 0.15 s → 按「合闸」；灯未绿合闸=非同期冲击。'; ...
     '并网后：抬 ① → 增有功；抬 ③ → 增无功与电压；改 ⑤ 看一次调频、⑥ 看刚度；'; ...
     '无功—电压的负荷效应见「稳态调频调压」页。可用 4× 档加速演示。'});
tip.Layout.Row=16; tip.BackgroundColor=[.96 .98 1];

%% ---------------- 中：实时系统 + 稳态页 ----------------
center = uipanel(root,'BackgroundColor',col.bg,'BorderType','none');
center.Layout.Row=2; center.Layout.Column=2;
cg = uigridlayout(center,[1 1]); cg.Padding=[0 0 0 0];
tabs = uitabgroup(cg);
tabLive = uitab(tabs,'Title','实时系统');
tabSS = uitab(tabs,'Title','稳态调频调压');
gridLive = uigridlayout(tabLive,[2 3]);
gridLive.BackgroundColor=[.97 .98 1]; gridLive.RowSpacing=4; gridLive.ColumnSpacing=4;

% --- 一次系统（持久绘制的背景 + 动态句柄）---
axPlant = uiaxes(gridLive); axPlant.Layout.Row=1; axPlant.Layout.Column=1;
axis(axPlant,'equal'); axis(axPlant,[-2.6 2.6 -1.7 1.7]); axis(axPlant,'off'); hold(axPlant,'on');
rectangle(axPlant,'Position',[-2.1 -.75 1.2 1.5],'Curvature',[1 1],'LineWidth',3,'EdgeColor',col.blue);
plot(axPlant,[-0.9 -0.3],[0 0],'k-','LineWidth',3);
plot(axPlant,[0.3 1.3],[0 0],'k-','LineWidth',3);
rectangle(axPlant,'Position',[1.3 -.75 0.7 1.5],'FaceColor',[.86 .93 1],'EdgeColor',col.blue,'LineWidth',2);
for y=-0.45:0.225:0.45, plot(axPlant,[1.42 1.88],[y y],'Color',col.blue,'LineWidth',2); end
text(axPlant,-1.5,-1.05,'同步发电机 G','HorizontalAlignment','center','FontSize',11);
text(axPlant,1.65,-1.05,'等值电网','HorizontalAlignment','center','FontSize',11);
hRotor = plot(axPlant,nan,nan,'LineWidth',4,'Color',col.amber);
hBrk   = plot(axPlant,nan,nan,'LineWidth',5,'Color',col.red);
hITxt  = text(axPlant,0,0.78,'I = --','HorizontalAlignment','center','FontSize',11);
title(axPlant,'一次系统与断路器');

% --- 同期表 ---
axSync = uiaxes(gridLive); axSync.Layout.Row=1; axSync.Layout.Column=2;
axis(axSync,'equal'); axis(axSync,[-1.35 1.35 -1.35 1.35]); axis(axSync,'off'); hold(axSync,'on');
th = linspace(0,2*pi,120);
plot(axSync,cos(th),sin(th),'Color',col.gray,'LineWidth',1.5);
plot(axSync,0,0,'.','Color',[.9 .9 .9],'MarkerSize',4);
for a=0:30:330
    ar=deg2rad(a); plot(axSync,0.88*[cos(ar) 1.0*cos(ar)],0.88*[sin(ar) 1.0*sin(ar)],'Color',col.gray);
end
text(axSync,0,1.16,'12',"HorizontalAlignment","center",'FontSize',10);
text(axSync,1.16,0,'3',"HorizontalAlignment","center",'FontSize',10);
text(axSync,-1.16,0,'9',"HorizontalAlignment","center",'FontSize',10);
text(axSync,0,-1.16,'6',"HorizontalAlignment","center",'FontSize',10);
hNeedle = plot(axSync,[0 0.85],[0 0.855],'LineWidth',3,'Color',col.amber);
hMark   = plot(axSync,0,0,'o','MarkerSize',8,'MarkerFaceColor',col.amber,'MarkerEdgeColor',col.amber);
hSyncTtl = title(axSync,'同期表 δ = --');

% --- 相量图 ---
axPh = uiaxes(gridLive); axPh.Layout.Row=1; axPh.Layout.Column=3;
axis(axPh,'equal'); axis(axPh,[-1.45 1.45 -1.45 1.45]); axis(axPh,'off'); grid(axPh,'on'); hold(axPh,'on');
hPhU = quiver(axPh,0,0,1,0,0,'LineWidth',3,'Color',col.blue,'MaxHeadSize',0.15);
hPhE = quiver(axPh,0,0,0,0,0,'LineWidth',3,'Color',col.amber,'MaxHeadSize',0.15);
% 用静态文字代替 legend（legend 每帧重绘的代价远高于文字）
text(axPh,0.55,0.10,'电网 U','HorizontalAlignment','center','Color',col.blue,'FontSize',9);
text(axPh,-0.28,-0.30,'发电机 E''','Color',col.amber,'FontSize',9);
hPhTtl = title(axPh,'E'' = --   Ut = --');

% --- 三张趋势曲线（双纵轴，避免量纲混叠导致轴跳动）---
axTrend = uiaxes(gridLive); axTrend.Layout.Row=2; axTrend.Layout.Column=1;
axPQ    = uiaxes(gridLive); axPQ.Layout.Row=2; axPQ.Layout.Column=2;
axDelta = uiaxes(gridLive); axDelta.Layout.Row=2; axDelta.Layout.Column=3;
grid(axTrend,'on'); grid(axPQ,'on'); grid(axDelta,'on');
hold(axTrend,'on'); hold(axPQ,'on'); hold(axDelta,'on');
% axTrend: 左 f，右 Ut
yyaxis(axTrend,'left');
trF = plot(axTrend,nan,nan,'LineWidth',1.4); ylabel(axTrend,'频率 f / Hz'); ylim(axTrend,[48 52]);
yyaxis(axTrend,'right');
trV = plot(axTrend,nan,nan,'LineWidth',1.4,'LineStyle','--'); ylabel(axTrend,'Ut / pu'); ylim(axTrend,[0.6 1.3]);
xlim(axTrend,[0 30]); xlabel(axTrend,'t / s');
% axPQ: 左 P/Q，右 I
yyaxis(axPQ,'left');
trP = plot(axPQ,nan,nan,'LineWidth',1.4); ylabel(axPQ,'P,Q / pu');
trQ = plot(axPQ,nan,nan,'LineWidth',1.4,'LineStyle','--'); ylim(axPQ,[-0.6 1.4]);
yyaxis(axPQ,'right');
trI = plot(axPQ,nan,nan,':','LineWidth',1.2); ylabel(axPQ,'I / pu'); ylim(axPQ,[0 3.2]);
xlim(axPQ,[0 30]); xlabel(axPQ,'t / s');
% axDelta: 左 δ，右 Δf
yyaxis(axDelta,'left');
trD = plot(axDelta,nan,nan,'LineWidth',1.4); ylabel(axDelta,'δ / °'); ylim(axDelta,[-180 180]);
yyaxis(axDelta,'right');
trS = plot(axDelta,nan,nan,':','LineWidth',1.2); ylabel(axDelta,'Δf / Hz'); ylim(axDelta,[-1 1]);
xlim(axDelta,[0 30]); xlabel(axDelta,'t / s');
title(axTrend,'频率与机端电压'); title(axPQ,'有功、无功与电流'); title(axDelta,'功角 δ 与频差');
yyaxis(axTrend,'left'); yyaxis(axPQ,'left'); yyaxis(axDelta,'left');

try
    steady_state_panel(tabSS,fig);
catch ME
    uitextarea(tabSS,'Editable','off','Value', ...
        {'稳态面板加载失败：', ME.message, '可在命令行运行 steady_state_panel 单独检查。'});
end

%% ---------------- 右：盘表与读数 ----------------
rightPanel = uipanel(root,'Title','实时仪表','FontWeight','bold','ForegroundColor','white', ...
    'BackgroundColor',col.panel);
rightPanel.Layout.Row=2; rightPanel.Layout.Column=3;
rg = uigridlayout(rightPanel,[14 2]);
rg.RowHeight={96,96,24,22,22,22,22,23,23,23,23,23,'1x',52};
rg.ColumnWidth={'1x','1x'}; rg.Padding=[8 4 8 6]; rg.RowSpacing=2;
gFreq = uigauge(rg,'semicircular','Limits',[48.5 51.5],'MajorTicks',[48.5 49.5 50.5 51.5],'FontSize',8);
gFreq.Layout.Row=1; gFreq.Layout.Column=[1 2];
gVolt = uigauge(rg,'semicircular','Limits',[0.7 1.3],'MajorTicks',[0.7 0.85 1 1.15 1.3],'FontSize',8);
gVolt.Layout.Row=2; gVolt.Layout.Column=[1 2];
lampU = lamp(rg,3,'|ΔU| ≤ 0.05 pu');
lampF = lamp(rg,4,'|Δf| ≤ 0.10 Hz');
lampP = lamp(rg,5,'|Δφ| ≤ 5°');
lampH = lamp(rg,6,'同期保持计时');
readLabels = gobjects(6,1);
names = {'转速 n / r/min','机械功率 Pm / pu','机端电压 Ut / pu','励磁 Efd / pu','有功 P / pu','无功 Q / pu'};
for i=1:6
    lb = uilabel(rg,'Text',names{i},'FontColor',[.8 .86 .93],'FontSize',11);
    lb.Layout.Row=6+i; lb.Layout.Column=1;
    readLabels(i)=uilabel(rg,'Text','--','FontColor','white','FontWeight','bold', ...
        'FontSize',12,'HorizontalAlignment','right');
    readLabels(i).Layout.Row=6+i; readLabels(i).Layout.Column=2;
end
verdict = uitextarea(rg,'Editable','off','FontSize',11,'Value',{'稳态判定：等待并网'});
verdict.Layout.Row=13; verdict.Layout.Column=[1 2];
msgArea = uitextarea(rg,'Editable','off','FontSize',11,'Value',{'▶ 演示进行中'});
msgArea.Layout.Row=14; msgArea.Layout.Column=[1 2];
msgArea.BackgroundColor=[.96 .98 1];

updateAll();
startTimer();

%% ================= 嵌套函数 =================
    function p = buildP()
        p = p0;
        p.gov.nRef = nRefSlider.Value;
        p.gov.droop = droopSlider.Value;
        if strcmp(modeDrop.Value,'手动固定励磁'), p.exc.mode='manual'; else, p.exc.mode='avr'; end
        p.exc.Uref = uRefSlider.Value;
        p.exc.EfdFix = efdSlider.Value;
    end
    function g = buildG()
        g = finite_grid_config(p0, struct('PloadRef',pLoadSlider.Value,'Kgrid',kGridSlider.Value));
    end
    function live(~,~)
        % 拖动即时生效：手柄数值在定时器回调里读取，无需额外动作。
    end
    function onMode()
        manual = strcmp(modeDrop.Value,'手动固定励磁');
        efdSlider.Enable = onoff(manual); efdEdit.Enable = onoff(manual);
        uRefSlider.Enable = onoff(~manual); uRefEdit.Enable = onoff(~manual);
    end
    function onSpeed(~,~)
        simSpeed = speedItems(find(strcmp(speedNames,speedDrop.Value),1));
        steps = max(1,round(simSpeed*timerPeriod/dt));
    end
    function stepOnce(p,g)
        if assistBox.Value && ~closed
            nRefAuto = f0 + clip(-0.02*rad2deg(X(1)), -0.3, 0.3);
            p.gov.nRef = nRefAuto;
            nRefSlider.Value = nRefAuto; nRefEdit.Value = nRefAuto;
        end
        k1 = finite_grid_step(p,g,X,closed);
        k2 = finite_grid_step(p,g,X+dt/2*k1,closed);
        k3 = finite_grid_step(p,g,X+dt/2*k2,closed);
        k4 = finite_grid_step(p,g,X+dt*k3,closed);
        X = X + dt/6*(k1+2*k2+2*k3+k4);
        X(3) = clip(X(3),0.30,2.00);
        simTime = simTime + dt;
        if ~closed
            if syncOK(p,X), holdTimer = holdTimer + dt; else, holdTimer = 0; end
        end
    end
    function tf = syncOK(p,x)
        tf = abs(x(3)-1)<=p.sync.Umax && abs((x(2)-1)*f0)<=p.sync.fmax && ...
             abs(wrap180(rad2deg(x(1))))<=p.sync.phimaxDeg;
    end
    function tick(~,~)
        if ~isvalid(fig), return; end
        try
            if running
                % 按真实经过的壁钟时间补偿积分步数：定时器抖动/丢拍不影响仿真速率
                dtWall = min(toc(wallTic), 0.30); wallTic = tic;
                nSteps = min(160, max(1, round(dtWall*simSpeed/dt)));
                p = buildP(); g = buildG();
                for n=1:nSteps, stepOnce(p,g); end
                updateAll();
            end
        catch
            % 关窗与定时器的竞态：静默退出，由 closeApp 停计时器负责收尾
        end
    end
    function updateAll()
        if ~isvalid(fig), return; end
        p = buildP(); g = buildG();
        [~,ctrl] = finite_grid_step(p,g,X,closed);
        el = ctrl.el;
        du = X(3)-1; df = (X(2)-1)*f0; dph = wrap180(rad2deg(X(1)));
        if closed, peakSinceClose = max(peakSinceClose, el.I); end
        % 仪表
        gFreq.Value = clip(X(2)*f0,48.5,51.5);
        gVolt.Value = clip(el.Ut,0.7,1.3);
        pushHist(simTime,X(2)*f0,el.Ut,el.Pbus,el.Qe,rad2deg(X(1)),el.I);
        % 曲线属性（只改属性，不重建对象）
        trF.XData=hist.t; trF.YData=hist.f;
        trV.XData=hist.t; trV.YData=hist.v;
        trP.XData=hist.t; trP.YData=hist.P;
        trQ.XData=hist.t; trQ.YData=hist.Q;
        trI.XData=hist.t; trI.YData=hist.I;
        trD.XData=hist.t; trD.YData=hist.d;
        trS.XData=hist.t; trS.YData=hist.f-f0;
        % 滚动时间窗：每跨过 5 s 边界才滚动一次，避免每帧重排坐标区
        if isempty(xWin) || simTime < xWin(1) || simTime >= xWin(2)
            if simTime <= 30
                xWin = [0 30];
            else
                base = floor((simTime-30)/5)*5;
                xWin = [base base+30];
            end
            xlim(axTrend,xWin); xlim(axPQ,xWin); xlim(axDelta,xWin);
        end
        % 一次系统：转子相角线与断路器
        tipLen = 0.5;
        hRotor.XData = [-1.5 -1.5+tipLen*cosd(dph)];
        hRotor.YData = [   0       tipLen*sind(dph)];
        if closed
            hBrk.XData = [-0.3 0.3];  hBrk.YData = [0 0];   hBrk.Color = col.ok;
        else
            hBrk.XData = [-0.3 0.25]; hBrk.YData = [0 0.4]; hBrk.Color = col.bad;
        end
        hITxt.String = sprintf('I = %.3f pu',el.I);
        % 同期表指针：δ=0 时指向 12 点
        ang = pi/2 - deg2rad(dph);
        hNeedle.XData = [0 0.85*cos(ang)];
        hNeedle.YData = [0 0.85*sin(ang)];
        if abs(dph)<=p.sync.phimaxDeg, nc = col.ok; else, nc = col.amber; end
        hMark.MarkerFaceColor = nc; hMark.MarkerEdgeColor = nc;
        hSyncTtl.String = sprintf('同期表 δ = %+.1f°',dph);
        % 相量（E' 随功角与幅值实时旋转）
        hPhE.UData = X(3)*cos(X(1)); hPhE.VData = X(3)*sin(X(1));
        hPhTtl.String = sprintf('E'' = %.3f   Ut = %.3f',X(3),el.Ut);
        % 同期灯
        lampU.Color = lampColor(abs(du)<=p.sync.Umax);
        % 状态
        if closed
            stateLabel.Text='● 已并网运行'; stateLabel.FontColor=col.green;
        elseif holdTimer>=p.sync.holdTime
            stateLabel.Text='● 同期许可，可合闸'; stateLabel.FontColor=col.amber;
        else
            stateLabel.Text='● 等待并网'; stateLabel.FontColor=col.amber;
        end
        clockLabel.Text = sprintf('t = %.2f s',simTime);
        syncSummary.Text = sprintf('Δφ %+.1f°   Δf %+.3f Hz   ΔU %+.3f pu',dph,df,du);
        lampF.Color = lampColor(abs(df)<=p.sync.fmax);
        lampP.Color = lampColor(abs(dph)<=p.sync.phimaxDeg);
        lampH.Color = lampColor(holdTimer>=p.sync.holdTime);
        rpm = X(2)*3000;
        readLabels(1).Text = sprintf('%.1f',rpm);
        readLabels(2).Text = sprintf('%.4f',X(4));
        readLabels(3).Text = sprintf('%.4f',el.Ut);
        readLabels(4).Text = sprintf('%.4f',X(5));
        readLabels(5).Text = sprintf('%+.4f',el.Pbus);
        readLabels(6).Text = sprintf('%+.4f',el.Qe);
        isSteady = closed && abs(X(2)-1)<5e-4 && abs(el.Pbus-ctrl.P0)<0.03;
        if isSteady
            verdict.Value = {'稳态判定：已进入新稳态','本机已按调差率分担功率'};
        elseif closed
            verdict.Value = {'稳态判定：调节/振荡中'};
        else
            verdict.Value = {'稳态判定：等待并网'};
        end
        fig.UserData = struct('time',simTime,'frequency',X(2)*f0,'voltage',el.Ut, ...
            'phase',dph,'closed',closed,'P',el.Pbus,'Q',el.Qe,'pm',X(4),'efd',X(5));
        drawnow limitrate;
    end
    function pushHist(t,f,v,P,Q,d,I)
        hist.t(end+1)=t; hist.f(end+1)=f; hist.v(end+1)=v; hist.P(end+1)=P;
        hist.Q(end+1)=Q; hist.d(end+1)=d; hist.I(end+1)=I;
        if numel(hist.t)>2400
            fn=fieldnames(hist);
            for z=1:numel(fn), hist.(fn{z})=hist.(fn{z})(end-2399:end); end
        end
    end
    function closeBreaker(~,~)
        if closed, return; end
        p = buildP(); g = buildG();
        Iin = abs(X(3)*exp(1j*X(1)) - 1)/abs(p0.R + 1j*(p0.X+g.Xt));
        du=X(3)-1; df=(X(2)-1)*f0; dph=wrap180(rad2deg(X(1)));
        closed = true; holdTimer = 0; peakSinceClose = Iin;
        tripBtn.Enable = 'on'; closeBtn.Enable = 'off'; closeBtn.Text = '已合闸';
        if syncOK(p,X)
            setMsg({'✔ 平稳并网成功。','并网后抬 ① 转速给定增加有功，抬 ③ 励磁增加无功。'},[.90 .98 .90]);
        else
            setMsg({'⚠ 非同期合闸！','冲击电流约 %.2f pu（额定约 1.0 pu），绕组与轴系受冲击。'},[1 .92 .92],Iin);
        end
    end
    function tripBreaker(~,~)
        if ~closed, return; end
        closed = false; holdTimer = 0;
        closeBtn.Enable = 'on'; closeBtn.Text = '合闸'; tripBtn.Enable = 'off';
        setMsg({sprintf('已紧急分闸（甩负荷），合闸期间峰值电流曾达 %.2f pu。',peakSinceClose)},[.96 .98 1]);
    end
    function setMsg(lines,bg,varargin)
        if ~isvalid(fig), return; end
        out = cellfun(@(s) sprintf(s,varargin{:}),lines,'UniformOutput',false);
        msgArea.Value = out;
        msgArea.BackgroundColor = bg;
    end
    function toggleRun(~,~)
        if ~isvalid(fig), return; end
        running = ~running;
        wallTic = tic;
        if running, runBtn.Text='暂停'; runBtn.BackgroundColor=col.amber;
        else, runBtn.Text='继续'; runBtn.BackgroundColor=col.blue; end
    end
    function resetAll(~,~)
        if ~isvalid(fig), return; end
        X = [deg2rad(p0.initialPhaseDeg); p0.initialFrequency/f0; p0.initialVoltage;
             0; p0.initialEfd; 1.0; 0];
        closed=false; holdTimer=0; simTime=0; peakSinceClose=0;
        hist=struct('t',0,'f',X(2)*f0,'v',X(3),'P',0,'Q',0,'d',rad2deg(X(1)),'I',0);
        xWin=[0 30];
        closeBtn.Enable='on'; closeBtn.Text='合闸'; tripBtn.Enable='off';
        msgArea.Value = {'▶ 已复位到离网待同期状态。'}; msgArea.BackgroundColor=[.96 .98 1];
        if ~running, toggleRun(); end
        wallTic = tic;
        updateAll();
    end
    function startTimer()
        stopTimer();
        tm = timer('ExecutionMode','fixedSpacing','Period',timerPeriod, ...
            'BusyMode','drop','TimerFcn',@tick);
        start(tm);
    end
    function stopTimer()
        if ~isempty(tm) && isvalid(tm)
            if strcmp(tm.Running,'on'), stop(tm); end
            delete(tm);
        end
        tm = [];
    end
    function closeApp(~,~)
        running = false;
        stopTimer();
        try
            delete(fig);
        catch
            runCleanup = ~isempty(fig); %#ok<NASGU>
        end
    end
end

%% ================= 局部工具函数 =================
function [s,e] = sliderRow(parent,row,text,limits,value,ticks,onchange)
gp = uigridlayout(parent,[2 2]);
gp.Layout.Row = row; gp.Layout.Column = 1;
gp.RowHeight={16,38}; gp.ColumnWidth={'1x',76}; gp.Padding=[0 0 0 0]; gp.RowSpacing=1;
lb = uilabel(gp,'Text',text,'FontColor',[.85 .9 .96],'FontSize',11);
lb.Layout.Row=1; lb.Layout.Column=[1 2];
s = uislider(gp,'Limits',limits,'Value',value,'MajorTicks',ticks,'FontSize',9);
s.Layout.Row=2; s.Layout.Column=1;
s.ValueChangingFcn = @(src,ev) onchange(ev.Value);
e = uieditfield(gp,'numeric','Limits',limits,'Value',value,'FontSize',11);
e.Layout.Row=2; e.Layout.Column=2;
e.ValueChangedFcn = @(src,ev) fromEdit(s,ev.Value,onchange);
end
function fromEdit(s,v,onchange), s.Value=v; onchange(v); end
function sec(parent,row,text)
x = uilabel(parent,'Text',text,'FontWeight','bold','FontColor',[.42 .74 .98],'FontSize',12);
x.Layout.Row=row; x.Layout.Column=1;
end
function l = lamp(parent,row,text)
l = uilamp(parent,'Color',[.5 .54 .58]); l.Layout.Row=row; l.Layout.Column=1;
t = uilabel(parent,'Text',text,'FontColor',[.8 .86 .93],'FontSize',11);
t.Layout.Row=row; t.Layout.Column=2;
end
function c = lampColor(ok), if ok, c=[.18 .78 .38]; else, c=[.92 .24 .25]; end, end
function y = clip(x,lo,hi), y = min(max(x,lo),hi); end
function y = wrap180(x), y = mod(x+180,360)-180; end
function s = onoff(tf), if tf, s='on'; else, s='off'; end, end
