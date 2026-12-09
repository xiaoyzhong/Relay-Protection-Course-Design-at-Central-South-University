function T = calibrate_ieee9_closing_angle()
% 扫描G1初始转子角，寻找断路器两侧电压相位最接近时的最小冲击点。
outDir=ieee9_results_dir('02_同期与控制');
mdl='IEEE9_SynchronousGridConnection_Phasor'; load_system(ieee9_model_file(mdl));
p=ieee9_parameters(); ic0=str2num(get_param([mdl '/G1'],'InitialConditions')); %#ok<ST2NM>
angles=(-20:5:80)'; Ipeak=zeros(size(angles)); Ppeak=Ipeak;
set_param([mdl '/Wref_G1'],'Value','1');
for k=1:numel(angles)
  ic=ic0; ic(1)=0; ic(2)=ic0(2)+angles(k);
  set_param([mdl '/G1'],'InitialConditions',mat2str(ic,8));
  out=sim(mdl,'StopTime','1.08','ReturnWorkspaceOutputs','on');
  I=out.get('G1_I'); ix=I.Time>=p.tClose; Ipeak(k)=max(abs(I.Data(ix,:)),[],'all');
  m=out.get('G1_m'); pe=m.Output_active_power___Peo__pu_; ix=pe.Time>=p.tClose;
  Ppeak(k)=max(abs(pe.Data(ix)),[],'all');
  fprintf('angle offset=%+.1f deg, Ipeak=%.3f A\n',angles(k),Ipeak(k));
end
[~,i]=min(Ipeak); best=angles(i);
T=table(angles,Ipeak,Ppeak,'VariableNames',{'RotorAngleOffset_deg','I_peak_A','P_peak_pu'});
writetable(T,fullfile(outDir,'closing_angle_calibration.csv'));
save(fullfile(outDir,'closing_angle_calibration.mat'),'T','best');
f=figure('Color','w'); plot(angles,Ipeak,'ko-','LineWidth',1.2); grid on;
xline(best,'k--',sprintf('best = %.1f deg',best)); xlabel('Rotor-angle offset / deg'); ylabel('Closing current peak / A');
title('IEEE 9-bus G1 closing-angle calibration');
exportgraphics(f,fullfile(outDir,'closing_angle_calibration.png'),'Resolution',180); close(f);
set_param([mdl '/G1'],'InitialConditions',mat2str(ic0,8)); close_system(mdl,0);
fprintf('Calibrated zero-phase rotor-angle offset: %.1f deg\n',best);
end
