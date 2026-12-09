function T=run_ieee9_avr_governor_demo()
outDir=ieee9_results_dir('02_同期与控制');
mdl=build_ieee9_avr_model(); load_system(ieee9_model_file(mdl)); out=sim(mdl,'StopTime','1.2','ReturnWorkspaceOutputs','on');
rows=cell(3,1); f=figure('Color','w','Position',[80 80 1000 650]);
for g=1:3
 m=out.get(sprintf('G%d_m',g)); w=m.Mechanical.Rotor_speed__wm___pu_;
 vq=m.dq0_components.Stator_voltage__vq__pu_; vd=m.dq0_components.Stator_voltage__vd__pu_;
 vt=hypot(vq.Data,vd.Data); rows{g}=struct('Generator',sprintf('G%d',g), ...
  'SpeedDeviationMax_pu',max(abs(w.Data-1)),'VoltageMin_pu',min(vt),'VoltageMax_pu',max(vt),'VoltageEnd_pu',vt(end));
 subplot(2,1,1); hold on; plot(w.Time,w.Data,'LineWidth',1.1); subplot(2,1,2); hold on; plot(vq.Time,vt,'LineWidth',1.1);
end
subplot(2,1,1); grid on; ylabel('Speed / pu'); legend('G1','G2','G3'); title('Governor response');
subplot(2,1,2); grid on; ylabel('Terminal voltage / pu'); xlabel('Time / s'); legend('G1','G2','G3'); title('AVR response');
exportgraphics(f,fullfile(outDir,'ieee9_avr_governor_response.png'),'Resolution',180); close(f);
T=struct2table(vertcat(rows{:})); writetable(T,fullfile(outDir,'ieee9_avr_governor_metrics.csv'));
save(fullfile(outDir,'ieee9_avr_governor_results.mat'),'T','out','-v7.3'); close_system(mdl,0); disp(T);
end
