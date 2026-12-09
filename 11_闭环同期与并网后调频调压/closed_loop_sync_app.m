function closed_loop_sync_app()
% 动态闭环同期与并网后控制试验台。
p0=closed_loop_sync_parameters();r=[];playIndex=1;tm=[];
c.green=[.15 .72 .28];c.red=[.86 .18 .18];c.gray=[.55 .58 .62];c.blue=[.05 .42 .72];
fig=uifigure('Name','同步发电机闭环同期与并网后控制试验台','Position',[25 25 1480 900], ...
 'Color',[.95 .96 .98],'CloseRequestFcn',@closeApp);
root=uigridlayout(fig,[2 2]);root.RowHeight={82,'1x'};root.ColumnWidth={310,'1x'};

head=uipanel(root,'BackgroundColor',[.08 .18 .30],'BorderType','none');head.Layout.Row=1;head.Layout.Column=[1 2];
hg=uigridlayout(head,[2 3]);hg.ColumnWidth={'1x',420,250};hg.RowHeight={43,29};
uilabel(hg,'Text','同步发电机闭环同期与并网后控制试验台','FontSize',23,'FontWeight','bold','FontColor','white');
phaseLabel=uilabel(hg,'Text','● 待机','FontSize',19,'FontWeight','bold','FontColor',[.85 .88 .92],'HorizontalAlignment','center');
timeLabel=uilabel(hg,'Text','t = 0.000 s','FontSize',18,'FontColor','white','HorizontalAlignment','right');
flowLabel=uilabel(hg,'Text','调压调频  →  相角追赶  →  同期许可  →  合闸  →  P/Q控制','FontSize',13,'FontColor',[.75 .84 .93]);flowLabel.Layout.Column=[1 3];

side=uipanel(root,'Title','工况与演示控制','FontWeight','bold');side.Layout.Row=2;side.Layout.Column=1;
sg=uigridlayout(side,[18 2]);sg.ColumnWidth={155,'1x'};sg.RowHeight={26,30,30,30,30,30,30,12,28,28,28,12,34,34,30,30,'1x',36};
section(sg,'初始状态',1);u0=makeField(sg,'初始电压 / pu',p0.initialVoltage,[.6 1.4]);f0=makeField(sg,'初始频率 / Hz',p0.initialFrequency,[45 55]);
ph0=makeField(sg,'初始相角 / deg',p0.initialPhaseDeg,[-180 180]);p0f=makeField(sg,'并网后 P0 / pu',p0.post.P0,[0 1]);
psf=makeField(sg,'P 阶跃 / pu',p0.post.Pstep,[0 1.2]);qsf=makeField(sg,'Q 阶跃 / pu',p0.post.Qstep,[-.5 .5]);
section(sg,'控制器投退',8);speedBox=uicheckbox(sg,'Text','调速与相角追踪','Value',true);speedBox.Layout.Column=[1 2];
excBox=uicheckbox(sg,'Text','励磁自动调压','Value',true);excBox.Layout.Column=[1 2];autoBox=uicheckbox(sg,'Text','自动同期合闸','Value',true);autoBox.Layout.Column=[1 2];
section(sg,'动画控制',12);runBtn=uibutton(sg,'Text','计算并播放','FontWeight','bold','FontSize',15,'BackgroundColor',c.blue,'FontColor','white','ButtonPushedFcn',@runCase);runBtn.Layout.Column=[1 2];
pauseBtn=uibutton(sg,'Text','暂停','Enable','off','ButtonPushedFcn',@togglePause);resetBtn=uibutton(sg,'Text','复位','Enable','off','ButtonPushedFcn',@resetPlayback);
uilabel(sg,'Text','播放速度');speedDrop=uidropdown(sg,'Items',{'0.5×','1×','2×','5×','10×'},'Value','2×');
uilabel(sg,'Text','时间拖动');seek=uislider(sg,'Limits',[0 p0.tEnd],'Value',0,'ValueChangingFcn',@seekChanging,'ValueChangedFcn',@seekChanged);
status=uitextarea(sg,'Editable','off','Value',{'设置工况后点击“计算并播放”。'},'FontSize',12);status.Layout.Column=[1 2];
manualBtn=uibutton(sg,'Text','打开实时手动操作台','FontWeight','bold','BackgroundColor',[.12 .60 .38],'FontColor','white','ButtonPushedFcn',@(~,~)interactive_sync_console);manualBtn.Layout.Column=1;
saveBtn=uibutton(sg,'Text','保存结果','Enable','off','ButtonPushedFcn',@saveCurrent);saveBtn.Layout.Column=2;

tabs=uitabgroup(root);tabs.Layout.Row=2;tabs.Layout.Column=2;
tabDash=uitab(tabs,'Title','动态试验台');dg=uigridlayout(tabDash,[2 3]);dg.RowHeight={'1x',235};dg.ColumnWidth={'1.15x','1.15x',330};
axSystem=uiaxes(dg);axSystem.Layout.Row=1;axSystem.Layout.Column=1;setupSystemAxis();
axPhasor=uiaxes(dg);axPhasor.Layout.Row=1;axPhasor.Layout.Column=2;setupPhasorAxis();
meterPanel=uipanel(dg,'Title','实时测量','FontWeight','bold');meterPanel.Layout.Row=1;meterPanel.Layout.Column=3;
mg=uigridlayout(meterPanel,[3 2]);mg.RowHeight={'1x','1x','1x'};
freqGauge=uigauge(mg,'semicircular','Limits',[49 51],'MajorTicks',[49 49.5 50 50.5 51]);voltGauge=uigauge(mg,'semicircular','Limits',[.7 1.3],'MajorTicks',[.7 .85 1 1.15 1.3]);
phaseGauge=uigauge(mg,'semicircular','Limits',[-180 180],'MajorTicks',[-180 -90 0 90 180]);currentGauge=uigauge(mg,'semicircular','Limits',[0 1.2],'MajorTicks',[0 .3 .6 .9 1.2]);
freqText=uilabel(mg,'Text','f = -- Hz','HorizontalAlignment','center','FontSize',14);voltText=uilabel(mg,'Text','U = -- pu','HorizontalAlignment','center','FontSize',14);

lampPanel=uipanel(dg,'Title','同期许可与断路器','FontWeight','bold');lampPanel.Layout.Row=2;lampPanel.Layout.Column=3;
lg=uigridlayout(lampPanel,[5 2]);lg.ColumnWidth={70,'1x'};
lampU=uilamp(lg,'Color',c.gray);uilabel(lg,'Text','电压差 |ΔU| ≤ 0.05 pu','FontSize',13);
lampF=uilamp(lg,'Color',c.gray);uilabel(lg,'Text','频率差 |Δf| ≤ 0.10 Hz','FontSize',13);
lampPhi=uilamp(lg,'Color',c.gray);uilabel(lg,'Text','相角差 |Δφ| ≤ 5°','FontSize',13);
lampHold=uilamp(lg,'Color',c.gray);holdText=uilabel(lg,'Text','保持时间 0.000 / 0.150 s','FontSize',13);
breakerLamp=uilamp(lg,'Color',c.red);breakerText=uilabel(lg,'Text','断路器：分闸','FontWeight','bold','FontSize',14);

axMini=uiaxes(dg);axMini.Layout.Row=2;axMini.Layout.Column=[1 2];grid(axMini,'on');hold(axMini,'on');
miniU=plot(axMini,nan,nan,'LineWidth',1.4,'DisplayName','ΔU / pu');miniF=plot(axMini,nan,nan,'LineWidth',1.4,'DisplayName','Δf / Hz');miniPhi=plot(axMini,nan,nan,'LineWidth',1.4,'DisplayName','Δφ / 100°');
yline(axMini,0,'k:','HandleVisibility','off');legend(axMini,'Location','best');xlabel(axMini,'Time / s');title(axMini,'同期误差实时轨迹');

tabCurve=uitab(tabs,'Title','全过程曲线');cg=uigridlayout(tabCurve,[2 2]);
axUF=uiaxes(cg);grid(axUF,'on');hold(axUF,'on');title(axUF,'电压与频率');lineU=plot(axUF,nan,nan,'LineWidth',1.3,'DisplayName','U / pu');lineFn=plot(axUF,nan,nan,'LineWidth',1.3,'DisplayName','f / 50');legend(axUF);
axAngle=uiaxes(cg);grid(axAngle,'on');hold(axAngle,'on');title(axAngle,'相角差');lineAngle=plot(axAngle,nan,nan,'LineWidth',1.3);ylabel(axAngle,'deg');
axPower=uiaxes(cg);grid(axPower,'on');hold(axPower,'on');title(axPower,'有功与机械功率');linePe=plot(axPower,nan,nan,'LineWidth',1.3,'DisplayName','Pe');linePref=plot(axPower,nan,nan,'--','LineWidth',1.2,'DisplayName','Pref');linePm=plot(axPower,nan,nan,':','LineWidth',1.3,'DisplayName','Pm');legend(axPower);
axReactive=uiaxes(cg);grid(axReactive,'on');hold(axReactive,'on');title(axReactive,'无功与励磁');lineQ=plot(axReactive,nan,nan,'LineWidth',1.3,'DisplayName','Qe');lineQref=plot(axReactive,nan,nan,'--','LineWidth',1.2,'DisplayName','Qref');lineEfd=plot(axReactive,nan,nan,':','LineWidth',1.3,'DisplayName','Efd');legend(axReactive);

tabHelp=uitab(tabs,'Title','原理与操作');uitextarea(tabHelp,'Editable','off','FontSize',14,'Value',{ ...
 '演示流程';'1. 励磁器把发电机电压调到电网电压附近。';'2. 调速器改变转速，用微小频差追赶相角。'; ...
 '3. 三盏同期灯同时变绿并保持0.15 s后自动合闸。';'4. 合闸后调速器以5%下垂抑制转速摆动并调节有功。'; ...
 '5. 励磁器通过无功反馈调节无功和机端电压。';'';'注意：这是正序机电暂态模型，不是三相EMT模型。'});

    function runCase(~,~)
        stopTimer();runBtn.Enable='off';phaseLabel.Text='● 正在计算';drawnow;
        try
            p=p0;p.initialVoltage=u0.Value;p.initialEfd=u0.Value;p.initialFrequency=f0.Value;p.initialPhaseDeg=ph0.Value;p.post.P0=p0f.Value;p.post.Pstep=psf.Value;p.post.Qstep=qsf.Value;
            p.enableSpeedControl=speedBox.Value;p.enableExcitationControl=excBox.Value;p.enableAutoClose=autoBox.Value;r=simulate_closed_loop_sync(p);
            playIndex=1;seek.Limits=[0 p.tEnd];seek.Value=0;pauseBtn.Enable='on';pauseBtn.Text='暂停';resetBtn.Enable='on';saveBtn.Enable='on';runBtn.Enable='on';updateFrame(1);startTimer();
            if r.closed,status.Value={sprintf('自动合闸：%.3f s',r.closeTime),sprintf('合闸误差：ΔU=%+.4f pu，Δf=%+.4f Hz，Δφ=%+.2f°',r.metrics.CloseDeltaU_pu,r.metrics.CloseDeltaF_Hz,r.metrics.CloseDeltaPhi_deg)};
            else,status.Value={'未满足同期条件，断路器保持分闸。'};end
        catch ME,runBtn.Enable='on';phaseLabel.Text='● 运行失败';phaseLabel.FontColor=c.red;status.Value={ME.message};uialert(fig,ME.message,'仿真错误');end
    end
    function startTimer(),stopTimer();tm=timer('ExecutionMode','fixedSpacing','Period',.04,'BusyMode','drop','TimerFcn',@tick);start(tm);end
    function tick(~,~)
        if isempty(r)||~isvalid(fig),stopTimer();return;end
        mult=[.5 1 2 5 10];idx=find(strcmp(speedDrop.Items,speedDrop.Value),1);advance=max(1,round(.04*mult(idx)/r.params.dt));playIndex=min(numel(r.t),playIndex+advance);updateFrame(playIndex);
        if playIndex>=numel(r.t),stopTimer();pauseBtn.Text='重播';phaseLabel.Text='● 演示完成';end
    end
    function togglePause(~,~)
        if strcmp(pauseBtn.Text,'重播'),playIndex=1;updateFrame(1);pauseBtn.Text='暂停';startTimer();
        elseif ~isempty(tm)&&isvalid(tm)&&strcmp(tm.Running,'on'),stop(tm);pauseBtn.Text='继续';phaseLabel.Text='● 已暂停';
        else,pauseBtn.Text='暂停';startTimer();end
    end
    function resetPlayback(~,~),stopTimer();playIndex=1;updateFrame(1);pauseBtn.Text='继续';end
    function seekChanging(~,event),if ~isempty(r),playIndex=find(r.t>=event.Value,1);updateFrame(playIndex);end,end
    function seekChanged(~,~),if ~isempty(r),playIndex=find(r.t>=seek.Value,1);updateFrame(playIndex);end,end
    function saveCurrent(~,~),try,out=run_closed_loop_sync_case(r.params,'SaveResult',true);status.Value={['结果已保存：' out.outputDir]};catch ME,uialert(fig,ME.message,'保存失败');end,end

    function updateFrame(k)
        if isempty(r),return;end;k=max(1,min(k,numel(r.t)));playIndex=k;seek.Value=r.t(k);timeLabel.Text=sprintf('t = %.3f s',r.t(k));
        freqGauge.Value=clip(r.omega(k)*r.params.f0,49,51);voltGauge.Value=clip(r.E(k),.7,1.3);phaseGauge.Value=r.dphi(k);currentGauge.Value=clip(r.I(k),0,1.2);
        freqText.Text=sprintf('f = %.3f Hz',r.omega(k)*r.params.f0);voltText.Text=sprintf('U = %.4f pu',r.E(k));
        lampU.Color=lampColor(abs(r.du(k))<=r.params.sync.Umax);lampF.Color=lampColor(abs(r.df(k))<=r.params.sync.fmax);lampPhi.Color=lampColor(abs(r.dphi(k))<=r.params.sync.phimaxDeg);
        lampHold.Color=lampColor(r.hold(k)>=r.params.sync.holdTime);holdText.Text=sprintf('保持时间 %.3f / %.3f s',min(r.hold(k),r.params.sync.holdTime),r.params.sync.holdTime);
        if r.closeCmd(k),breakerLamp.Color=c.green;breakerText.Text='断路器：合闸';phaseLabel.Text='● 已并网：P/Q控制';phaseLabel.FontColor=c.green;
        elseif r.permit(k),breakerLamp.Color=[1 .65 .05];breakerText.Text='断路器：同期保持中';phaseLabel.Text='● 同期许可计时';phaseLabel.FontColor=[1 .72 .12];
        else,breakerLamp.Color=c.red;breakerText.Text='断路器：分闸';phaseLabel.Text='● 调压、调频与追相';phaseLabel.FontColor=[.35 .75 1];end
        drawSystem(k);drawPhasor(k);ii=1:max(1,round(.01/r.params.dt)):k;
        set(miniU,'XData',r.t(ii),'YData',r.du(ii));set(miniF,'XData',r.t(ii),'YData',r.df(ii));set(miniPhi,'XData',r.t(ii),'YData',r.dphi(ii)/100);
        set(lineU,'XData',r.t(ii),'YData',r.E(ii));set(lineFn,'XData',r.t(ii),'YData',r.omega(ii));set(lineAngle,'XData',r.t(ii),'YData',r.dphi(ii));
        set(linePe,'XData',r.t(ii),'YData',r.Pe(ii));set(linePref,'XData',r.t(ii),'YData',r.Pref(ii));set(linePm,'XData',r.t(ii),'YData',r.Pm(ii));
        set(lineQ,'XData',r.t(ii),'YData',r.Qe(ii));set(lineQref,'XData',r.t(ii),'YData',r.Qref(ii));set(lineEfd,'XData',r.t(ii),'YData',r.Efd(ii));drawnow limitrate;
    end
    function setupSystemAxis(),axis(axSystem,'equal');axis(axSystem,[-2.6 2.6 -1.65 1.65]);axis(axSystem,'off');title(axSystem,'发电机—断路器—无穷大电网');end
    function drawSystem(k)
        cla(axSystem);hold(axSystem,'on');axis(axSystem,'equal');axis(axSystem,[-2.6 2.6 -1.65 1.65]);axis(axSystem,'off');
        rectangle(axSystem,'Position',[-2.2 -.65 1.15 1.3],'Curvature',[1 1],'LineWidth',3,'EdgeColor',c.blue);text(axSystem,-1.63,-.95,'同步发电机','HorizontalAlignment','center','FontWeight','bold');
        th=deg2rad(r.dphi(k));plot(axSystem,[-1.63 -1.63+.48*cos(th)],[0 .48*sin(th)],'LineWidth',4,'Color',[.95 .45 .08]);plot(axSystem,[-1.05 -.35],[0 0],'k-','LineWidth',3);plot(axSystem,[.35 1.35],[0 0],'k-','LineWidth',3);
        if r.closeCmd(k),plot(axSystem,[-.35 .35],[0 0],'-','LineWidth',5,'Color',c.green);else,plot(axSystem,[-.35 .27],[0 .42],'-','LineWidth',5,'Color',c.red);end
        rectangle(axSystem,'Position',[1.35 -.75 .75 1.5],'FaceColor',[.88 .93 1],'EdgeColor',c.blue,'LineWidth',2);for y=-.48:.24:.48,plot(axSystem,[1.48 1.97],[y y],'Color',c.blue,'LineWidth',2);end
        text(axSystem,1.73,-1,'无穷大电网','HorizontalAlignment','center','FontWeight','bold');text(axSystem,0,.72,sprintf('I = %.3f pu',r.I(k)),'HorizontalAlignment','center','FontSize',13);title(axSystem,'发电机—断路器—无穷大电网');
    end
    function setupPhasorAxis(),axis(axPhasor,'equal');axis(axPhasor,[-1.45 1.45 -1.45 1.45]);grid(axPhasor,'on');title(axPhasor,'断路器两侧实时相量');end
    function drawPhasor(k)
        cla(axPhasor);hold(axPhasor,'on');axis(axPhasor,'equal');axis(axPhasor,[-1.45 1.45 -1.45 1.45]);grid(axPhasor,'on');thGrid=2*pi*r.params.f0*r.t(k);thGen=thGrid+deg2rad(r.dphi(k));
        quiver(axPhasor,0,0,cos(thGrid),sin(thGrid),0,'LineWidth',3,'Color',c.blue,'MaxHeadSize',.18);quiver(axPhasor,0,0,r.E(k)*cos(thGen),r.E(k)*sin(thGen),0,'LineWidth',3,'Color',[.95 .42 .08],'MaxHeadSize',.18);
        title(axPhasor,sprintf('U_g=1∠0°，E=%.3f∠%+.1f°',r.E(k),r.dphi(k)));legend(axPhasor,'电网电压','发电机电压','Location','southoutside','Orientation','horizontal');
    end
    function col=lampColor(ok),if ok,col=c.green;else,col=c.red;end,end
    function stopTimer(),if ~isempty(tm)&&isvalid(tm),if strcmp(tm.Running,'on'),stop(tm);end;delete(tm);end;tm=[];end
    function closeApp(~,~),stopTimer();delete(fig);end
end

function ef=makeField(parent,text,value,limits),uilabel(parent,'Text',text);ef=uieditfield(parent,'numeric','Value',value,'Limits',limits);end
function section(parent,text,row),x=uilabel(parent,'Text',text,'FontWeight','bold','FontColor',[.08 .32 .58]);x.Layout.Row=row;x.Layout.Column=[1 2];end
function y=clip(x,lo,hi),y=min(max(x,lo),hi);end
