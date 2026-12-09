function mdl = build_ieee9_stability_model()
% 从受控相量模型复制出独立暂态稳定性模型，并在Bus5接入三相故障。
src='IEEE9_SynchronousGridConnection_Phasor';
mdl='IEEE9_TransientStability_Phasor';
load_system(ieee9_model_file(src));
if bdIsLoaded(mdl), close_system(mdl,0); end
save_system(src,ieee9_model_file(mdl)); close_system(src,0); load_system(ieee9_model_file(mdl));
if getSimulinkBlockHandle([mdl '/Fault_Bus5']) == -1
  add_block('powerlib/Elements/Three-Phase Fault',[mdl '/Fault_Bus5'], ...
    'InitialStates','0','FaultA','on','FaultB','on','FaultC','on','GroundFault','on', ...
    'SwitchTimes','[0.5 0.6]','FaultResistance','0.01','GroundResistance','0.01', ...
    'Position',[940 980 1010 1060]);
  L=get_param([mdl '/Line_4_5'],'PortHandles'); F=get_param([mdl '/Fault_Bus5'],'PortHandles');
  for q=1:3, add_line(mdl,L.RConn(q),F.LConn(q),'autorouting','on'); end
end
% 稳定性试验中G1已并网，避免与合闸事件叠加。
set_param([mdl '/CB_G1'],'InitialState','closed','SwitchTimes','[10 11]');
set_param(mdl,'StopTime','3'); save_system(mdl);
fprintf('Stability model created: %s.slx\n',mdl);
end
