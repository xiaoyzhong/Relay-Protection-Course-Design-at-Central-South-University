function mdl=build_ieee9_avr_model()
% 在三机调速模型基础上增加简化AVR：Vf=Vf0+Ka/(Ta*s+1)*(Vref-|Vdq|)。
src='IEEE9_SynchronousGridConnection_Phasor'; mdl='IEEE9_Controlled_AVR_Governor_Phasor';
load_system(ieee9_model_file(src)); if bdIsLoaded(mdl),close_system(mdl,0);end
save_system(src,ieee9_model_file(mdl)); close_system(src,0); load_system(ieee9_model_file(mdl));
for g=1:3
 tag=sprintf('G%d',g); y=80+(g-1)*260;
 try, delete_line(mdl,[tag '_Vf/1'],[tag '/2']); catch, end
 add_block('simulink/Signal Routing/Bus Selector',[mdl '/Vsel_' tag], ...
  'OutputSignals','dq0 components.Stator voltage  vq (pu),dq0 components.Stator voltage  vd (pu)', ...
  'Position',[195 y+170 290 y+220]);
 add_block('simulink/Signal Routing/Mux',[mdl '/VdqMux_' tag],'Inputs','2','Position',[315 y+170 320 y+220]);
 add_block('simulink/User-Defined Functions/Fcn',[mdl '/Vmag_' tag], ...
  'Expr','sqrt(u(1)^2+u(2)^2)','Position',[345 y+180 415 y+210]);
 add_block('simulink/Sources/Constant',[mdl '/Vref_' tag],'Value','1','Position',[270 y+235 310 y+260]);
 add_block('simulink/Math Operations/Sum',[mdl '/Verr_' tag],'Inputs','+-','Position',[440 y+180 465 y+215]);
 add_block('simulink/Math Operations/Gain',[mdl '/Ka_' tag],'Gain','1','Position',[490 y+180 535 y+215]);
 add_block('simulink/Continuous/Transfer Fcn',[mdl '/AVRdyn_' tag], ...
  'Numerator','1','Denominator','[0.05 1]','Position',[555 y+180 625 y+215]);
 add_block('simulink/Math Operations/Sum',[mdl '/VfSum_' tag],'Inputs','++','Position',[650 y+180 675 y+215]);
 add_block('simulink/Discontinuities/Saturation',[mdl '/VfLimit_' tag], ...
  'LowerLimit','0','UpperLimit','5','Position',[700 y+180 750 y+215]);
 add_line(mdl,[tag '/1'],['Vsel_' tag '/1'],'autorouting','on');
 add_line(mdl,['Vsel_' tag '/1'],['VdqMux_' tag '/1']); add_line(mdl,['Vsel_' tag '/2'],['VdqMux_' tag '/2']);
 add_line(mdl,['VdqMux_' tag '/1'],['Vmag_' tag '/1']); add_line(mdl,['Vref_' tag '/1'],['Verr_' tag '/1']);
 add_line(mdl,['Vmag_' tag '/1'],['Verr_' tag '/2']); add_line(mdl,['Verr_' tag '/1'],['Ka_' tag '/1']);
 add_line(mdl,['Ka_' tag '/1'],['AVRdyn_' tag '/1']); add_line(mdl,[tag '_Vf/1'],['VfSum_' tag '/1'],'autorouting','on');
 add_line(mdl,['AVRdyn_' tag '/1'],['VfSum_' tag '/2']); add_line(mdl,['VfSum_' tag '/1'],['VfLimit_' tag '/1']);
 add_line(mdl,['VfLimit_' tag '/1'],[tag '/2'],'autorouting','on');
end
save_system(mdl); close_system(mdl,0); fprintf('AVR/governor model created: %s.slx\n',mdl);
end
