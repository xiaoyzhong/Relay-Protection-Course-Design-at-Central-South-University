function mdl = build_ieee9_sync_model()
% Programmatically builds IEEE9_SynchronousGridConnection.slx using powerlib.
% G1 is a real Specialized Power Systems synchronous machine and is opened
% onto bus 4 through CB_G1. G2/G3 are also synchronous machines and remain on.
mdl = 'IEEE9_SynchronousGridConnection'; p=ieee9_parameters();
modelFile=ieee9_model_file(mdl);
if bdIsLoaded(mdl), close_system(mdl,0); end
if exist(modelFile,'file'), delete(modelFile); end
new_system(mdl); open_system(mdl);
set_param(mdl,'SolverType','Variable-step','Solver','ode23tb', ...
    'MaxStep',num2str(p.Ts),'StopTime',num2str(p.tEnd));
add_block('powerlib/powergui',[mdl '/powergui'],'SimulationMode','Continuous', ...
    'frequency',num2str(p.fbase),'Pbase',num2str(p.Sbase), ...
    'Position',[20 20 120 55]);

% Three generators, transformers, and mechanical/excitation inputs.
for g=1:3
    y=80+(g-1)*260; nm=sprintf('G%d',g);
    add_block('powerlib/Machines/Synchronous Machine pu Standard',[mdl '/' nm], ...
      'NominalParameters',sprintf('[%.12g %.12g %.12g]',p.machineMVA(g),p.machineV(g),p.fbase), ...
      'SetSaturation','off','MechanicalLoad','Mechanical power Pm', ...
      'MeasurementBus','off','Position',[50 y 180 y+115]);
    add_block('simulink/Sources/Constant',[mdl '/' nm '_Pm'],'Value','0.65', ...
      'Position',[5 y+5 35 y+35]);
    add_block('simulink/Sources/Constant',[mdl '/' nm '_Vf'],'Value','1', ...
      'Position',[5 y+55 35 y+85]);
    add_block('powerlib/Elements/Three-Phase Transformer (Two Windings)', ...
      [mdl '/T' num2str(g)],'Winding1Connection','Yg','Winding2Connection','Yg', ...
      'NominalPower',sprintf('[%.12g %.12g]',p.machineMVA(g),p.fbase), ...
      'Winding1',sprintf('[%.12g %.8g %.8g]',p.machineV(g),p.transformerRpu/2,p.transformerXpu(g)/2), ...
      'Winding2',sprintf('[230e3 %.8g %.8g]',p.transformerRpu/2,p.transformerXpu(g)/2), ...
      'Rm','500','Lm','500', ...
      'Position',[230 y+15 320 y+105]);
    % Very small shunt load prevents the synchronous-machine current-source
    % interface from being directly in series with transformer leakage L.
    add_block('powerlib/Elements/Three-Phase Parallel RLC Load',[mdl '/Damp_' nm], ...
      'NominalVoltage',num2str(p.machineV(g)),'NominalFrequency',num2str(p.fbase), ...
      'ActivePower','100','InductivePower','0','CapacitivePower','0', ...
      'Position',[230 y-55 320 y-5]);
    add_line(mdl,[nm '_Pm/1'],[nm '/1']); add_line(mdl,[nm '_Vf/1'],[nm '/2']);
    M=get_param([mdl '/' nm],'PortHandles'); T=get_param([mdl '/T' num2str(g)],'PortHandles');
    D=get_param([mdl '/Damp_' nm],'PortHandles');
    for q=1:3
      add_line(mdl,M.RConn(q),T.LConn(q));
      add_line(mdl,M.RConn(q),D.LConn(q));
    end
    % Load-flow roles: G2 is the main-grid swing unit; G1 and G3 are PV.
    if g==2
      set_param([mdl '/' nm],'BusType','swing','Pref','0');
    elseif g==3
      set_param([mdl '/' nm],'BusType','PV','Pref','85e6');
    else
      set_param([mdl '/' nm],'BusType','PV','Pref','0');
    end
    if g==1
      add_block('powerlib/Elements/Three-Phase Breaker',[mdl '/CB_G1'], ...
       'InitialState','open','SwitchTimes',num2str(p.tClose), ...
       'External','off','Position',[350 y+15 420 y+105]);
      CB=get_param([mdl '/CB_G1'],'PortHandles');
      for q=1:3, add_line(mdl,T.RConn(q),CB.LConn(q)); end
      sourcePorts=CB.RConn;
    else, sourcePorts=T.RConn; end
    % voltage-current measurement at each generator grid terminal
    add_block('powerlib/Measurements/Three-Phase V-I Measurement',[mdl '/' nm '_VI'], ...
      'Position',[450 y+15 520 y+105]);
    VI=get_param([mdl '/' nm '_VI'],'PortHandles');
    for q=1:3, add_line(mdl,sourcePorts(q),VI.LConn(q)); end
    add_block('simulink/Sinks/To Workspace',[mdl '/' nm '_VI_out'], ...
      'VariableName',[nm '_VI'],'SaveFormat','Timeseries','Position',[560 y+15 680 y+50]);
    add_line(mdl,[nm '_VI/1'],[nm '_VI_out/1']);
    add_block('simulink/Sinks/To Workspace',[mdl '/' nm '_I_out'], ...
      'VariableName',[nm '_I'],'SaveFormat','Timeseries','Position',[690 y+15 810 y+50]);
    add_line(mdl,[nm '_VI/2'],[nm '_I_out/1']);
    add_block('simulink/Sinks/To Workspace',[mdl '/' nm '_m_out'], ...
      'VariableName',[nm '_m'],'SaveFormat','Timeseries','Position',[560 y+65 680 y+100]);
    add_line(mdl,[nm '/1'],[nm '_m_out/1']);
    if g==1, G1port=VI.RConn; end
    if g==2, G2port=VI.RConn; end
    if g==3, G3port=VI.RConn; end
end

% Six classic IEEE9 transmission corridors and three loads.
for k=1:size(p.branches,1)
    f=p.branches(k,1); t=p.branches(k,2); nm=sprintf('Line_%d_%d',f,t);
    y=900+k*55;
    Zbase=p.VbaseHV^2/p.Sbase;
    Rpu=p.branches(k,3); Xpu=p.branches(k,4); Bpu=p.branches(k,5);
    Rph=Rpu*Zbase; Xph=Xpu*Zbase; Bph=Bpu/Zbase;
    add_block('powerlib/Elements/Three-Phase PI Section Line',[mdl '/' nm], ...
      'Length','1','Frequency',num2str(p.fbase), ...
      'Resistances',sprintf('[%.8g %.8g]',Rph,Rph*3), ...
      'Inductances',sprintf('[%.8g %.8g]',Xph/(2*pi*p.fbase),Xph*3/(2*pi*p.fbase)), ...
      'Capacitances',sprintf('[%.8g %.8g]',Bph/(2*pi*p.fbase),Bph*3/(2*pi*p.fbase)), ...
      'Position',[760 y 900 y+35]);
end
for k=1:size(p.loads,1)
    b=p.loads(k,1); nm=sprintf('Load_Bus%d',b); y=1300+k*80;
    add_block('powerlib/Elements/Three-Phase Parallel RLC Load',[mdl '/' nm], ...
      'NominalVoltage','230e3','NominalFrequency',num2str(p.fbase), ...
      'ActivePower',num2str(p.loads(k,2)*1e6), ...
      'InductivePower',num2str(p.loads(k,3)*1e6), ...
      'CapacitivePower','0','Position',[1050 y 1180 y+55]);
end

% The physical junctions are wired phase-by-phase through the line endpoints.
% The bus map follows the case9 six-bus transmission ring.
busPorts=cell(9,1); busPorts{4}={}; busPorts{7}={}; busPorts{9}={};
busPorts{4}{end+1}=get_param([mdl '/G1_VI'],'PortHandles').RConn;
busPorts{7}{end+1}=get_param([mdl '/G2_VI'],'PortHandles').RConn;
busPorts{9}{end+1}=get_param([mdl '/G3_VI'],'PortHandles').RConn;
for k=1:size(p.branches,1)
    a=p.branches(k,1); b=p.branches(k,2); L=get_param([mdl sprintf('/Line_%d_%d',a,b)],'PortHandles');
    busPorts{a}{end+1}=L.LConn; busPorts{b}{end+1}=L.RConn;
end
for k=1:size(p.loads,1)
    b=p.loads(k,1); busPorts{b}{end+1}=get_param([mdl sprintf('/Load_Bus%d',b)],'PortHandles').LConn;
end
for b=[4 5 6 7 8 9]
    P=busPorts{b}; if isempty(P), continue; end
    for q=1:3
        for j=2:numel(P), add_line(mdl,P{1}(q),P{j}(q),'autorouting','on'); end
    end
end
% Unused buses are retained as named annotations for the standard 9-bus map.
Simulink.Annotation(mdl,['IEEE 9-Bus / WSCC 3-machine system, MATPOWER case9 topology' newline ...
 'G1->T1->CB_G1->Bus4; G2->T2->Bus7; G3->T3->Bus9' newline ...
 'Transmission: 4-5, 5-6, 6-7, 7-8, 8-9, 9-4; loads: Bus5, Bus6, Bus8']);
save_system(mdl,modelFile);
end
