function result=run_ieee9_single_case(delta_U,delta_f,delta_phi,t_close)
% 运行一个用户指定的G1并网工况并保存图、MAT和CSV。
if nargin<1,delta_U=0;end
if nargin<2,delta_f=0;end
if nargin<3,delta_phi=0;end
if nargin<4,t_close=1;end
outDir=fullfile(ieee9_results_dir('02_同期与控制'),'single_case');
if ~exist(outDir,'dir'),mkdir(outDir);end
mdl='IEEE9_SynchronousGridConnection_Phasor'; load_system(ieee9_model_file(mdl)); p=ieee9_parameters();
ic0=str2num(get_param([mdl '/G1'],'InitialConditions')); %#ok<ST2NM>
vf0=str2double(get_param([mdl '/G1_Vf'],'Value')); ic=ic0;
ic(1)=delta_f/p.fbase;
ic(2)=ic0(2)+40+delta_phi-360*delta_f*t_close;
set_param([mdl '/G1'],'InitialConditions',mat2str(ic,8));
set_param([mdl '/G1_Vf'],'Value',num2str(vf0*1.118*(1+delta_U),12));
set_param([mdl '/Wref_G1'],'Value',num2str(1+delta_f/p.fbase,12));
set_param([mdl '/CB_G1'],'InitialState','open','SwitchTimes',num2str(t_close));
out=sim(mdl,'StopTime',num2str(max(1.2,t_close+0.2)),'ReturnWorkspaceOutputs','on');
I=out.get('G1_I'); m=out.get('G1_m'); ix=I.Time>=t_close;
pe=m.Output_active_power___Peo__pu_;qe=m.Output_reactive_power__Qeo__pu_;
te=m.Mechanical.Electromagnetic_torque__Te__pu_;w=m.Mechanical.Rotor_speed__wm___pu_;
d=m.Load_angle___delta___deg_;
result=struct('Delta_U_pu',delta_U,'Delta_f_Hz',delta_f,'Delta_phi_deg',delta_phi, ...
 't_close_s',t_close,'I_peak_A',max(abs(I.Data(ix,:)),[],'all'), ...
 'P_peak_pu',max(abs(pe.Data(pe.Time>=t_close)),[],'all'), ...
 'Q_peak_pu',max(abs(qe.Data(qe.Time>=t_close)),[],'all'), ...
 'Te_peak_pu',max(abs(te.Data(te.Time>=t_close)),[],'all'), ...
 'OmegaDeviationMax_pu',max(abs(w.Data(w.Time>=t_close)-1),[],'all'), ...
 'DeltaAbsMax_deg',max(abs(d.Data(d.Time>=t_close)),[],'all'));
stamp=datestr(now,'yyyymmdd_HHMMSS'); base=sprintf('single_du%+.3f_df%+.3f_phi%+.1f_%s',delta_U,delta_f,delta_phi,stamp);
save(fullfile(outDir,[base '.mat']),'out','result','-v7.3'); writetable(struct2table(result),fullfile(outDir,[base '.csv']));
f=figure('Color','w','Position',[80 80 1050 700]);
subplot(2,2,1);plot(I.Time,real(I.Data));xline(t_close,'k--');grid on;xlabel('Time / s');ylabel('Current / A');title('G1 three-phase current');
subplot(2,2,2);plot(pe.Time,pe.Data,qe.Time,qe.Data);xline(t_close,'k--');grid on;xlabel('Time / s');ylabel('Power / pu');legend('P','Q');
subplot(2,2,3);plot(w.Time,w.Data);xline(t_close,'k--');grid on;xlabel('Time / s');ylabel('Speed / pu');
subplot(2,2,4);plot(d.Time,d.Data);xline(t_close,'k--');grid on;xlabel('Time / s');ylabel('Load angle / deg');
sgtitle(sprintf('IEEE9 G1: dU=%+.3f pu, df=%+.3f Hz, dphi=%+.1f deg',delta_U,delta_f,delta_phi));
exportgraphics(f,fullfile(outDir,[base '.png']),'Resolution',180);close(f);
set_param([mdl '/G1'],'InitialConditions',mat2str(ic0,8));set_param([mdl '/G1_Vf'],'Value',num2str(vf0,12));set_param([mdl '/Wref_G1'],'Value','1');close_system(mdl,0);
disp(struct2table(result));
end
