function mdl=build_ieee9_auto_sync_model()
% 建立带模型内自动同期判据的独立模型。
% 输入变量：delta_U, delta_f, delta_phi, sync_mode, t_close。
src='IEEE9_SynchronousGridConnection_Phasor'; mdl='IEEE9_AutoSynchronizing_Phasor';
load_system(ieee9_model_file(src)); if bdIsLoaded(mdl),close_system(mdl,0);end
save_system(src,ieee9_model_file(mdl)); close_system(src,0); load_system(ieee9_model_file(mdl));
set_param([mdl '/CB_G1'],'External','on');
% 使用已标定的理想同期空载电压和转子角基准。
ic=str2num(get_param([mdl '/G1'],'InitialConditions')); %#ok<ST2NM>
ic(2)=ic(2)+40; set_param([mdl '/G1'],'InitialConditions',mat2str(ic,8));
vf=str2double(get_param([mdl '/G1_Vf'],'Value'));
set_param([mdl '/G1_Vf'],'Value',num2str(1.118*vf,12));

% 清理后可重复执行。
if getSimulinkBlockHandle([mdl '/AutoSynchronizer'])~=-1, delete_block([mdl '/AutoSynchronizer']); end
add_block('simulink/Ports & Subsystems/Subsystem',[mdl '/AutoSynchronizer'], ...
 'Position',[330 15 500 70]); s=[mdl '/AutoSynchronizer'];
delete_line(s,'In1/1','Out1/1'); delete_block([s '/In1']); delete_block([s '/Out1']);
add_block('simulink/Sources/Constant',[s '/DeltaU'],'Value','delta_U','Position',[20 20 70 45]);
add_block('simulink/Sources/Constant',[s '/DeltaF'],'Value','delta_f','Position',[20 65 70 90]);
add_block('simulink/Sources/Constant',[s '/DeltaPhi'],'Value','delta_phi','Position',[20 110 70 135]);
for k=1:3
  nm=sprintf('Abs%d',k); add_block('simulink/Math Operations/Abs',[s '/' nm], ...
    'Position',[90 20+(k-1)*45 120 45+(k-1)*45]);
end
limits={'U_limit','f_limit','phi_limit'};
for k=1:3
  nm=sprintf('OK%d',k); add_block('simulink/Logic and Bit Operations/Compare To Constant',[s '/' nm], ...
   'const',limits{k},'relop','<','Position',[145 18+(k-1)*45 225 47+(k-1)*45]);
end
add_block('simulink/Logic and Bit Operations/Logical Operator',[s '/AllOK'], ...
 'Operator','AND','Inputs','3','Position',[250 55 285 105]);
add_block('simulink/Sources/Clock',[s '/Clock'],'Position',[20 165 50 185]);
add_block('simulink/Logic and Bit Operations/Compare To Constant',[s '/AfterCloseTime'], ...
 'const','t_close','relop','>=','Position',[75 158 165 192]);
add_block('simulink/Logic and Bit Operations/Logical Operator',[s '/AutoAND'], ...
 'Operator','AND','Inputs','2','Position',[310 70 345 110]);
add_block('simulink/Sources/Step',[s '/ManualClose'],'Time','t_close', ...
 'Before','0','After','1','Position',[245 145 295 175]);
add_block('simulink/Sources/Constant',[s '/Mode'],'Value','sync_mode','Position',[245 195 295 220]);
add_block('simulink/Signal Routing/Switch',[s '/ModeSwitch'], ...
 'Threshold','0.5','Criteria','u2 >= Threshold','Position',[380 85 430 145]);
add_block('simulink/Sinks/Out1',[s '/CloseCommand'],'Position',[465 105 495 125]);
add_line(s,'DeltaU/1','Abs1/1'); add_line(s,'DeltaF/1','Abs2/1'); add_line(s,'DeltaPhi/1','Abs3/1');
for k=1:3, add_line(s,sprintf('Abs%d/1',k),sprintf('OK%d/1',k)); add_line(s,sprintf('OK%d/1',k),sprintf('AllOK/%d',k)); end
add_line(s,'Clock/1','AfterCloseTime/1'); add_line(s,'AllOK/1','AutoAND/1'); add_line(s,'AfterCloseTime/1','AutoAND/2');
add_line(s,'AutoAND/1','ModeSwitch/1'); add_line(s,'Mode/1','ModeSwitch/2'); add_line(s,'ManualClose/1','ModeSwitch/3'); add_line(s,'ModeSwitch/1','CloseCommand/1');
cb=get_param([mdl '/CB_G1'],'PortHandles'); au=get_param([mdl '/AutoSynchronizer'],'PortHandles');
add_line(mdl,au.Outport(1),cb.Inport(1),'autorouting','on');
set_param(mdl,'StopTime','1.2'); save_system(mdl); close_system(mdl,0);
fprintf('Auto synchronizing model created: %s.slx\n',mdl);
end
