function T=run_ieee9_auto_sync_demo()
outDir=ieee9_results_dir('02_同期与控制');
mdl=build_ieee9_auto_sync_model(); load_system(ieee9_model_file(mdl));
assignin('base','U_limit',0.05); assignin('base','f_limit',0.1); assignin('base','phi_limit',5);
assignin('base','t_close',1); assignin('base','sync_mode',1);
C=[0 0 0; .03 .05 3; .08 0 0; 0 .2 0; 0 0 10]; rows=cell(size(C,1),1);
for k=1:size(C,1)
 assignin('base','delta_U',C(k,1)); assignin('base','delta_f',C(k,2)); assignin('base','delta_phi',C(k,3));
 out=sim(mdl,'StopTime','1.2','ReturnWorkspaceOutputs','on'); I=out.get('G1_I');
 pre=max(abs(I.Data(I.Time<1,:)),[],'all'); post=max(abs(I.Data(I.Time>=1,:)),[],'all');
 allowed=abs(C(k,1))<.05 && abs(C(k,2))<.1 && abs(C(k,3))<5;
 rows{k}=struct('Delta_U_pu',C(k,1),'Delta_f_Hz',C(k,2),'Delta_phi_deg',C(k,3), ...
  'ExpectedAllow',allowed,'Post1sCurrent_A',post,'BreakerClosedDetected',post>max(1,pre*2));
end
T=struct2table(vertcat(rows{:})); writetable(T,fullfile(outDir,'auto_sync_demo_results.csv'));
save(fullfile(outDir,'auto_sync_demo_results.mat'),'T'); close_system(mdl,0); disp(T);
end
