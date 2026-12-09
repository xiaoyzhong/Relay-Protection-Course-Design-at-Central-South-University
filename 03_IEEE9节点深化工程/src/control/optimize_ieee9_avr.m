function T=optimize_ieee9_avr()
% AVR参数网格搜索，以0.1s后电压偏差、超调和速度偏差构成代价函数。
outDir=ieee9_results_dir('02_同期与控制');
mdl='IEEE9_Controlled_AVR_Governor_Phasor'; if ~exist(ieee9_model_file(mdl),'file'), build_ieee9_avr_model(); end
load_system(ieee9_model_file(mdl)); Ka=[0.2 0.5 1.0]; Ta=[0.05 0.10]; rows=cell(numel(Ka)*numel(Ta),1); n=0;
for a=Ka, for tau=Ta, n=n+1;
 for g=1:3, set_param(sprintf('%s/Ka_G%d',mdl,g),'Gain',num2str(a)); set_param(sprintf('%s/AVRdyn_G%d',mdl,g),'Denominator',sprintf('[%g 1]',tau)); end
 out=sim(mdl,'StopTime','1.2','ReturnWorkspaceOutputs','on'); vdev=0; wdev=0;
 for g=1:3
  m=out.get(sprintf('G%d_m',g)); vq=m.dq0_components.Stator_voltage__vq__pu_; vd=m.dq0_components.Stator_voltage__vd__pu_; vt=hypot(vq.Data,vd.Data); ix=vq.Time>=.1;
  vdev=max(vdev,max(abs(vt(ix)-1))); w=m.Mechanical.Rotor_speed__wm___pu_; wdev=max(wdev,max(abs(w.Data(w.Time>=.1)-1)));
 end
 cost=vdev+5*wdev; rows{n}=struct('Ka',a,'Ta_s',tau,'VoltageDeviationMax_pu',vdev,'SpeedDeviationMax_pu',wdev,'Cost',cost);
 fprintf('Ka=%.2f Ta=%.2f cost=%.4f\n',a,tau,cost);
end,end
T=struct2table(vertcat(rows{:})); T=sortrows(T,'Cost'); writetable(T,fullfile(outDir,'ieee9_avr_optimization.csv'));
save(fullfile(outDir,'ieee9_avr_optimization.mat'),'T');
f=figure('Color','w'); scatter3(T.Ka,T.Ta_s,T.Cost,70,T.Cost,'filled'); grid on; xlabel('K_a'); ylabel('T_a / s'); zlabel('Cost'); title('IEEE 9-bus AVR parameter optimization');
exportgraphics(f,fullfile(outDir,'ieee9_avr_optimization.png'),'Resolution',180); close(f); close_system(mdl,0); disp(T);
end
