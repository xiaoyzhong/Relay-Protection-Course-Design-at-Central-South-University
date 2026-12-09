function steady_state_panel(parent, fig)
%STEADY_STATE_PANEL 稳态调频调压交互面板（嵌入父容器）。
%
%   STEADY_STATE_PANEL(parent, fig)
%     parent : 承载本面板的容器（uitab 或 uipanel 均可）
%     fig    : 顶层 uifigure 句柄，用于状态显示
%
%   交互逻辑：拖动任何给定值滑块后，立即用 steady_state_regulation.m
%   解算新的稳态工作点，并在三张特性图上移动工作点，同时刷新数字读数。
%   因此它演示的是"稳态关系"而不是时域积分，不存在积分误差。
%
%   演示内容：
%     1) 调频：本机调差特性与等值电网频率响应特性的交点即稳态频率；
%        拖动调度给定 P0 或网侧负荷，可见本机出力按调差率分担功率缺额。
%     2) 调压：机端电压—无功特性。AVR 方式下给定电压被闭环保持在 Uref，
%        无功由电网无功负荷决定；手动励磁下 Efd 固定，机端电压随无功负荷
%        自然变化，用以说明为何必须装设自动励磁调节器。
%
%   全部数字来自 steady_state_regulation.m 的解析解算，可在
%   run_steady_state_validation.m 中回归校验。

if nargin<1 || isempty(parent), parent = figure('Visible','off'); end
if nargin<2, fig = parent; end

p0 = closed_loop_sync_parameters();
col.bg    = [0.97 0.98 1.00];
col.panel = [0.93 0.95 0.98];
col.blue  = [0.06 0.40 0.72];
col.red   = [0.86 0.18 0.18];
col.green = [0.13 0.62 0.28];
col.amber = [0.95 0.62 0.05];
col.gray  = [0.55 0.58 0.62];

root = uigridlayout(parent,[1 3]);
root.ColumnWidth = {310,'1x',330};
root.BackgroundColor = col.bg;
root.Padding = [4 4 4 4];

%% ---------------- 左：给定值 ----------------
ctl = uipanel(root,'Title','稳态给定值（拖动即刷新）','FontWeight','bold', ...
    'BackgroundColor',col.panel);
ctl.Layout.Column = 1;
cg = uigridlayout(ctl,[24 1]);
cg.RowHeight = {22,44,22,44,22,44,22,44,22,44,22,44,26,32,30,26,30,30,30,'1x',22,26,26,26};
cg.Padding = [6 6 6 6];

lab(cg,'① 调频：本机有功调度给定 P0 / pu');
sP0 = uislider(cg,'Limits',[0 1.0],'Value',p0.post.P0, ...
    'MajorTicks',[0 .25 .5 .75 1],'ValueChangingFcn',@(s,e)onSlide('P0',e.Value));
eP0 = uieditfield(cg,'numeric','Value',p0.post.P0,'Limits',[0 1.0], ...
    'ValueChangedFcn',@(s,e)onEdit('P0',e.Value,sP0));

lab(cg,'② 调频：网侧有功负荷 / pu');
sPL = uislider(cg,'Limits',[0 1.0],'Value',p0.post.P0-0.015, ...
    'MajorTicks',[0 .25 .5 .75 1],'ValueChangingFcn',@(s,e)onSlide('PloadRef',e.Value));
ePL = uieditfield(cg,'numeric','Value',p0.post.P0-0.015,'Limits',[0 1.0], ...
    'ValueChangedFcn',@(s,e)onEdit('PloadRef',e.Value,sPL));

lab(cg,'③ 调频：本机调差率 R（标幺，越小越硬）');
sR = uislider(cg,'Limits',[0.01 0.10],'Value',p0.post.droop, ...
    'MajorTicks',[0.02 0.05 0.08],'ValueChangingFcn',@(s,e)onSlide('droop',e.Value));
eR = uieditfield(cg,'numeric','Value',p0.post.droop,'Limits',[0.01 0.10], ...
    'ValueChangedFcn',@(s,e)onEdit('droop',e.Value,sR));

lab(cg,'④ 调压：机端电压给定 Uref / pu');
sU = uislider(cg,'Limits',[0.92 1.08],'Value',1.00, ...
    'MajorTicks',[0.92 1.00 1.08],'ValueChangingFcn',@(s,e)onSlide('Uref',e.Value));
eU = uieditfield(cg,'numeric','Value',1.00,'Limits',[0.92 1.08], ...
    'ValueChangedFcn',@(s,e)onEdit('Uref',e.Value,sU));

lab(cg,'⑤ 调压：网侧无功负荷增量 / pu');
sQ = uislider(cg,'Limits',[-0.4 0.5],'Value',0.00, ...
    'MajorTicks',[-0.4 -0.2 0 .25 .5],'ValueChangingFcn',@(s,e)onSlide('PloadQ',e.Value));
eQ = uieditfield(cg,'numeric','Value',0.00,'Limits',[-0.4 0.5], ...
    'ValueChangedFcn',@(s,e)onEdit('PloadQ',e.Value,sQ));

lab(cg,'励磁方式');
modeDrop = uidropdown(cg,'Items',{'AVR 自动调压','手动固定励磁'}, ...
    'Value','AVR 自动调压','ValueChangedFcn',@(s,e)refreshPanel());

lab(cg,'手动方式励磁电势 Efd / pu');
sE = uislider(cg,'Limits',[0.6 1.4],'Value',1.00, ...
    'MajorTicks',[0.6 0.8 1.0 1.2 1.4],'ValueChangingFcn',@(s,e)onSlide('Efd',e.Value));
eE = uieditfield(cg,'numeric','Value',1.00,'Limits',[0.6 1.4], ...
    'ValueChangedFcn',@(s,e)onEdit('Efd',e.Value,sE));

% 电网等值与快捷工况
gl = uilabel(cg,'Text','等值电网','FontWeight','bold','FontColor',col.blue);
gl.Layout.Row = 19;
uibutton(cg,'Text','无穷大电网 / 有限容量 切换','ButtonPushedFcn',@toggleGrid);

presetDrop = uidropdown(cg,'Items',{ ...
    '默认稳态（P=0.30）', ...
    '负荷加重 +0.20 pu', ...
    '负荷减轻 -0.20 pu', ...
    '本机多带 0.20 pu', ...
    '高电压给定 1.04', ...
    '低电压给定 0.96', ...
    '感性无功负荷 +0.30', ...
    '容性无功负荷 -0.30', ...
    '手动励磁、无功+0.30'},'Value','默认稳态（P=0.30）');
uibutton(cg,'Text','应用所选工况','FontWeight','bold','BackgroundColor',col.blue, ...
    'FontColor','white','ButtonPushedFcn',@applyPreset);

tip = uitextarea(cg,'Editable','off','FontSize',11,'BackgroundColor',[.96 .98 1]);
tip.Value = {'操作说明：'; ...
    '1. 拖①②看一次调频：本机按调差率分担'; ...
    '   功率缺额，系统频率落在两条调差'; ...
    '   特性的交点上。'; ...
    '2. 拖④⑤看调压：AVR 把机端电压锁在'; ...
    '   给定值；切到手动励磁后同一无功'; ...
    '   负荷会让机端电压明显偏移。'; ...
    '3. 改③调差率可看频率刚度变化。'; ...
    '注：稳态解算为解析工作点，不含时域积分。'};
tip.Layout.Row = 24;

%% ---------------- 中：特性图 ----------------
mid = uipanel(root,'BackgroundColor',col.bg,'BorderType','none');
mid.Layout.Column = 2;
mg = uigridlayout(mid,[1 3]);
mg.Padding = [2 2 2 2];

axPF = uiaxes(mg); axPF.Layout.Column = 1;
axQV = uiaxes(mg); axQV.Layout.Column = 2;
axPH = uiaxes(mg); axPH.Layout.Column = 3;
for ax = [axPF axQV axPH], grid(ax,'on'); hold(ax,'on'); end
title(axPF,'调频：调差特性与稳态交点');
xlabel(axPF,'系统频率 f / Hz'); ylabel(axPF,'功率 / pu');
title(axQV,'调压：无功—电压特性');
xlabel(axQV,'机端/节点电压 / pu'); ylabel(axQV,'无功 / pu');
title(axPH,'稳态相量（机端）'); xlabel(axPH,'实部 / pu'); ylabel(axPH,'虚部 / pu');

hPFm = plot(axPF,nan,nan,'-','LineWidth',1.8,'DisplayName','本机调差特性 Pm(f)');
hPFg = plot(axPF,nan,nan,'--','LineWidth',1.8,'DisplayName','电网频率响应 Pgrid(f)');
hPFo = plot(axPF,nan,nan,'o','MarkerSize',11,'LineWidth',2, ...
    'MarkerEdgeColor',col.red,'DisplayName','稳态工作点');
hQF  = plot(axQV,nan,nan,'-','LineWidth',1.8,'DisplayName','Q–U 特性');
hQo  = plot(axQV,nan,nan,'o','MarkerSize',11,'LineWidth',2, ...
    'MarkerEdgeColor',col.red,'DisplayName','稳态工作点');
hQref = plot(axQV,nan,nan,'s','MarkerSize',10,'LineWidth',1.8, ...
    'MarkerEdgeColor',col.gray,'DisplayName','若无自动调压（同一 Efd）');
hPhE = quiver(axPH,0,0,0,0,0,'LineWidth',2.4,'Color',col.blue,'DisplayName','E'' 暂态电势');
hPhU = quiver(axPH,0,0,0,0,0,'LineWidth',2.4,'Color',col.green,'DisplayName','U 机端电压');
hPhI = quiver(axPH,0,0,0,0,0,'LineWidth',1.8,'Color',col.red,'DisplayName','I 电流');
legend(axPF,'Location','best','FontSize',9);
legend(axQV,'Location','best','FontSize',9);
legend(axPH,'Location','best','FontSize',9);

%% ---------------- 右：读数 ----------------
mon = uipanel(root,'Title','稳态量与判定','FontWeight','bold','BackgroundColor',col.panel);
mon.Layout.Column = 3;
rg = uigridlayout(mon,[22 2]);
rg.ColumnWidth = {118,'1x'};
rg.RowHeight = {30,30,30,30,30,30,30,30,30,24,30,30,30,30,30,30,30,'1x',26,26,26,26};
rg.Padding = [6 6 6 6];

fLamp = uilamp(rg,'Color',col.gray);
fTxt  = whiteLabel(rg,'稳态频率 -- Hz');
qLamp = uilamp(rg,'Color',col.gray);
qTxt  = whiteLabel(rg,'解算状态：待解算');
uilabel(rg,'Text','—— 调频量 ——','FontWeight','bold','FontColor',col.blue);
names = {'系统频率','频率偏差','本机出力 P','机械功率 Pm','网侧功率 Pgrid','网侧频率阻尼','功角 δ','最大调频能力'};
valLbl = gobjects(numel(names),1);
for i=1:numel(names)
    uilabel(rg,'Text',names{i},'FontColor',[.15 .2 .28]);
    valLbl(i) = uilabel(rg,'Text','--','FontWeight','bold','HorizontalAlignment','right', ...
        'FontColor',[.05 .18 .35]);
end
uilabel(rg,'Text','—— 调压量 ——','FontWeight','bold','FontColor',col.blue);
names2 = {'机端电压 Ut','节点电压 Ubus','无功 Q','励磁电势 Efd','暂态电势 E''','电流 I','有功损耗','AVR 电压偏差'};
valLbl2 = gobjects(numel(names2),1);
for i=1:numel(names2)
    uilabel(rg,'Text',names2{i},'FontColor',[.15 .2 .28]);
    valLbl2(i) = uilabel(rg,'Text','--','FontWeight','bold','HorizontalAlignment','right', ...
        'FontColor',[.05 .18 .35]);
end
noteArea = uitextarea(rg,'Editable','off','FontSize',11,'BackgroundColor',[1 .99 .94]);
noteArea.Layout.Row = [19 22]; noteArea.Layout.Column = [1 2];

%% ---------------- 状态与回调 ----------------
st = struct();
st.P0 = p0.post.P0; st.PloadQ = 0; st.Uref = 1.0; st.PloadRef = p0.post.P0-0.015;
st.droop = p0.post.droop; st.Efd = 1.0; st.mode = 'avr'; st.stiff = false;
st.Kgrid = 3.0; st.Bgrid = 12.0; st.Q0 = 0.05;
last = [];

refreshPanel();

    function onSlide(which,val)
        setVal(which,val);
    end
    function onEdit(which,val,slider)
        slider.Value = val;
        setVal(which,val);
    end
    function setVal(which,val)
        if isfield(st,which), st.(which) = val; end
        if strcmp(which,'PloadRef'), st.PloadRef = val; end
        refreshPanel();
    end
    function toggleGrid(~,~)
        st.stiff = ~st.stiff;
        refreshPanel();
    end
    function applyPreset(~,~)
        switch presetDrop.Value
            case '负荷加重 +0.20 pu',   st.PloadRef = clip(st.PloadRef+0.20,0,1.2);
            case '负荷减轻 -0.20 pu',   st.PloadRef = clip(st.PloadRef-0.20,0,1.2);
            case '本机多带 0.20 pu',    st.P0 = clip(st.P0+0.20,0,1.0);
            case '高电压给定 1.04',     st.Uref = 1.04; st.mode = 'avr';
            case '低电压给定 0.96',     st.Uref = 0.96; st.mode = 'avr';
            case '感性无功负荷 +0.30',  st.PloadQ = 0.30;
            case '容性无功负荷 -0.30',  st.PloadQ = -0.30;
            case '手动励磁、无功+0.30', st.mode = 'manual'; st.PloadQ = 0.30;
            otherwise
                st.P0 = p0.post.P0; st.PloadRef = p0.post.P0-0.015;
                st.Uref = 1.0; st.PloadQ = 0; st.droop = p0.post.droop;
                st.mode = 'avr'; st.stiff = false; st.Efd = 1.0;
        end
        % 同步界面控件
        sP0.Value = st.P0; eP0.Value = st.P0;
        sPL.Value = st.PloadRef; ePL.Value = st.PloadRef;
        sR.Value = st.droop; eR.Value = st.droop;
        sU.Value = st.Uref; eU.Value = st.Uref;
        sQ.Value = st.PloadQ; eQ.Value = st.PloadQ;
        sE.Value = st.Efd; eE.Value = st.Efd;
        if strcmp(st.mode,'manual'), modeDrop.Value = '手动固定励磁';
        else, modeDrop.Value = 'AVR 自动调压'; end
        refreshPanel();
    end

    function refreshPanel()
        st.mode = 'avr';
        if strcmp(modeDrop.Value,'手动固定励磁'), st.mode = 'manual'; end
        gridCfg = struct('PloadRef',st.PloadRef,'Kgrid',st.Kgrid,'Bgrid',st.Bgrid, ...
            'Q0',st.Q0,'Xt',0.10,'stiff',st.stiff);
        cfg = struct('P0',st.P0,'PloadQ',st.PloadQ,'Uref',st.Uref, ...
            'droop',st.droop,'mode',st.mode,'Efd',st.Efd,'grid',gridCfg);
        try
            S = steady_state_regulation(p0,cfg);
        catch ME
            qLamp.Color = col.red; qTxt.Text = ['解算失败：' ME.message];
            return;
        end
        last = S;
        okColor = col.green; if ~S.converged, okColor = col.amber; end
        qLamp.Color = okColor;
        if S.converged
            qTxt.Text = sprintf('解算状态：收敛（残差 %.1e）',S.flowResidual);
        else
            qTxt.Text = sprintf('解算状态：未完全收敛（%.1e）',S.ssResidual_pu);
        end
        fLamp.Color = col.green; if abs(S.df_Hz)>0.2, fLamp.Color = col.amber; end
        if abs(S.df_Hz)>0.5, fLamp.Color = col.red; end
        fTxt.Text = sprintf('稳态频率 %.4f Hz',S.freq_Hz);
        vals = { sprintf('%.4f Hz',S.freq_Hz), ...
                 sprintf('%+.4f Hz',S.df_Hz), ...
                 sprintf('%+.4f pu',S.P_pu), ...
                 sprintf('%+.4f pu',S.Pm_pu), ...
                 sprintf('%+.4f pu',S.Pgrid_pu), ...
                 sprintf('%+.4f pu',S.DgridLoss_pu), ...
                 sprintf('%+.2f °',S.delta_deg), ...
                 sprintf('%.3f pu',S.PmaxFollow_pu) };
        for i=1:numel(vals), valLbl(i).Text = vals{i}; end
        vals2 = { sprintf('%.4f pu',S.Ut_pu), ...
                  sprintf('%.4f pu',S.Ubus_pu), ...
                  sprintf('%+.4f pu',S.Q_pu), ...
                  sprintf('%.4f pu',S.Efd_pu), ...
                  sprintf('%.4f pu',S.E_pu), ...
                  sprintf('%.4f pu',S.I_pu), ...
                  sprintf('%.4f pu',S.loss_pu), ...
                  sprintf('%+.4f pu',S.avrFeedbackError) };
        for i=1:numel(vals2), valLbl2(i).Text = vals2{i}; end
        noteArea.Value = regexp(S.note,'\n','split');
        drawPF(S); drawQV(S); drawPH(S);
        % 便于脚本化验收：把最近一次解算结果挂到图窗 UserData
        try
            fig.UserData = struct('role','steady_state_panel','state',st, ...
                'result',S,'source','refreshPanel');
        catch
        end
        drawnow limitrate;
    end

    function drawPF(S)
        % 两条调差特性直线 + 交点
        g = S.grid;
        fSpan = linspace(S.freq_Hz-0.9, S.freq_Hz+0.9, 60);
        fpu = fSpan/50;
        Pm = min(max(S.P0 - (fpu-1)/S.droop, 0), 1.2);
        Pg = min(max(g.PgridRef + g.Kgrid*(fpu-1), g.PgridMin), g.PgridMax);
        set(hPFm,'XData',fSpan,'YData',Pm);
        set(hPFg,'XData',fSpan,'YData',Pg);
        set(hPFo,'XData',S.freq_Hz,'YData',S.P_pu);
        yline(axPF,0,'k:','HandleVisibility','off');
        ylim(axPF,[min(-0.15,min([Pm Pg])-0.05), max([Pm Pg])+0.10]);
        xlim(axPF,[min(fSpan) max(fSpan)]);
        if S.isStiffGrid
            title(axPF,'调频：无穷大电网（频率被强网锁定）');
        else
            title(axPF,sprintf('调频：交点 f*=%.4f Hz（偏差 %+.4f Hz）',S.freq_Hz,S.df_Hz));
        end
    end

    function drawQV(S)
        % Q–U 特性、稳态工作点，以及"若无自动调压"的对照点
        uSpan = linspace(0.90, 1.10, 60);
        Qu = S.grid.Q0 + S.PloadQ + S.grid.Bgrid*(uSpan-1);
        set(hQF,'XData',uSpan,'YData',Qu);
        set(hQo,'XData',S.Ubus_pu,'YData',S.Qload_pu);
        % 对照点：同一工况下改用固定 Efd 的机端电压
        refUt = NaN; refQ = NaN;
        try
            cfgRef = struct('P0',st.P0,'PloadQ',st.PloadQ,'droop',st.droop, ...
                'mode','manual','Efd',S.Efd_pu, ...
                'grid',struct('PloadRef',st.PloadRef,'Kgrid',st.Kgrid, ...
                'Bgrid',st.Bgrid,'Q0',st.Q0,'Xt',0.10,'stiff',st.stiff));
            Sref = steady_state_regulation(p0,cfgRef);
            refUt = Sref.Ut_pu; refQ = Sref.Q_pu;
        catch
        end
        set(hQref,'XData',refUt,'YData',refQ);
        yline(axQV,0,'k:','HandleVisibility','off');
        xline(axQV,S.Uref,'k--','HandleVisibility','off');
        xlim(axQV,[0.90 1.10]);
        ylim(axQV,[min(-0.5,min(Qu)-0.05), max(0.6,max(Qu)+0.05)]);
        if strcmp(S.mode,'avr')
            title(axQV,sprintf('调压：AVR 把 Ut 锁在 %.4f pu',S.Ut_pu));
        else
            title(axQV,sprintf('调压：手动励磁 Ut=%.4f pu（给定 %.4f）',S.Ut_pu,S.Uref));
        end
    end

    function drawPH(S)
        % 机端相量：E'、Ut、I
        X = p0.X; Xtot = X + S.grid.Xt;
        Zt = p0.R + 1j*Xtot;
        dl = deg2rad(S.delta_deg);
        Eg = S.E_pu*exp(1j*dl);
        I  = (1.0 - Eg)/Zt;             % 电流由电网节点流入发电机
        Ifrom = -I;                     % 发电机送出电流
        Ut = Eg - 1j*X*I;
        set(hPhE,'UData',real(Eg),'VData',imag(Eg));
        set(hPhU,'UData',real(Ut),'VData',imag(Ut));
        set(hPhI,'UData',real(Ifrom),'VData',imag(Ifrom));
        axis(axPH,'equal');
        lim = max([1.3, abs(Eg)*1.25, abs(Ut)*1.25, abs(Ifrom)*1.25]);
        xlim(axPH,[-lim lim]); ylim(axPH,[-lim lim]);
        title(axPH,sprintf('稳态相量 E''=%.3f∠%+.1f°  U=%.3f  I=%.3f', ...
            S.E_pu,S.delta_deg,abs(Ut),abs(I)));
    end
end

% ---------------- 局部小工具 ----------------
function x = lab(parent,text)
x = uilabel(parent,'Text',text,'FontColor',[.12 .16 .24],'FontSize',11);
end
function x = whiteLabel(parent,text)
x = uilabel(parent,'Text',text,'FontSize',12,'FontColor',[.05 .12 .25]);
end
function y = clip(x,lo,hi), y = min(max(x,lo),hi); end
