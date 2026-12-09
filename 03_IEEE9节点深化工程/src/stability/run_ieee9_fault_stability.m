function T=run_ieee9_fault_stability()
% Bus5三相短路不同清除时间的三机暂态稳定性研究。
outDir=ieee9_results_dir('03_暂态稳定性');
if ~exist(outDir,'dir'), mkdir(outDir); end
mdl=build_ieee9_stability_model();
clearTimes=[0.55 0.60 0.65 0.70]; rows=cell(numel(clearTimes),1); saved=struct();
for k=1:numel(clearTimes)
  set_param([mdl '/Fault_Bus5'],'SwitchTimes',sprintf('[0.5 %.4f]',clearTimes(k)));
  out=sim(mdl,'StopTime','3','ReturnWorkspaceOutputs','on');
  [t,w,d]=machine_arrays(out); ix=t>=0.5;
  spread=max(d,[],2)-min(d,[],2); dev=max(abs(w-1),[],2);
  stable=all(isfinite(w),'all') && max(spread(ix))<180 && max(dev(ix))<0.2;
  rows{k}=struct('Case',sprintf('Bus5_3ph_clear_%.2fs',clearTimes(k)), ...
    'FaultDuration_s',clearTimes(k)-0.5,'MaxRotorAngleSpread_deg',max(spread(ix)), ...
    'MaxSpeedDeviation_pu',max(dev(ix)),'EndAngleSpread_deg',spread(end), ...
    'EndMaxSpeedDeviation_pu',dev(end),'Stable',stable);
  if abs(clearTimes(k)-0.60)<1e-9, saved.typical=out; end
  fprintf('%s: spread=%.2f deg, dw=%.4f pu, stable=%d\n',rows{k}.Case,rows{k}.MaxRotorAngleSpread_deg,rows{k}.MaxSpeedDeviation_pu,stable);
end
T=struct2table(vertcat(rows{:}));
writetable(T,fullfile(outDir,'ieee9_bus5_fault_stability.csv'));
save(fullfile(outDir,'ieee9_bus5_fault_stability.mat'),'T','saved','-v7.3');
plot_typical(saved.typical,outDir); close_system(mdl,0);
end

function [t,w,d]=machine_arrays(out)
for g=1:3
 m=out.get(sprintf('G%d_m',g)); ws=m.Mechanical.Rotor_speed__wm___pu_; ds=m.Load_angle___delta___deg_;
 if g==1, t=ws.Time; w=zeros(numel(t),3); d=w; end
 w(:,g)=interp1(ws.Time,ws.Data,t); d(:,g)=unwrap(interp1(ds.Time,ds.Data,t)*pi/180)*180/pi;
end
end

function plot_typical(out,outDir)
[t,w,d]=machine_arrays(out); f=figure('Color','w','Position',[80 80 1050 700]);
subplot(2,1,1); plot(t,w,'LineWidth',1.1); xline(.5,'k--'); xline(.6,'k--'); grid on; ylabel('Speed / pu'); legend('G1','G2','G3'); title('Bus5 three-phase fault: speed response');
subplot(2,1,2); plot(t,d,'LineWidth',1.1); xline(.5,'k--'); xline(.6,'k--'); grid on; ylabel('Rotor angle / deg'); xlabel('Time / s'); legend('G1','G2','G3'); title('Rotor-angle response');
exportgraphics(f,fullfile(outDir,'ieee9_bus5_fault_response.png'),'Resolution',180); close(f);
end
