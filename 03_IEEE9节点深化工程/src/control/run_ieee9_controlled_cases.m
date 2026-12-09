function T = run_ieee9_controlled_cases()
% 三机调速控制下的G1并网批量仿真（SPS相量模式）。
outDir = ieee9_results_dir('02_同期与控制');
if ~exist(outDir,'dir'), mkdir(outDir); end
mdl = 'IEEE9_SynchronousGridConnection_Phasor';
load_system(ieee9_model_file(mdl)); p=ieee9_parameters();

Vcases=[-0.10 -0.05 0 0.05 0.10];
Fcases=[-0.5 -0.2 -0.1 0 0.1 0.2 0.5];
Pcases=[-20 -10 0 5 10 20 30];
cases=struct('Name',{},'Group',{},'du',{},'df',{},'dphi',{});
for x=Vcases, cases(end+1)=mk("Voltage",x,0,0); end %#ok<AGROW>
for x=Fcases(Fcases~=0), cases(end+1)=mk("Frequency",0,x,0); end %#ok<AGROW>
for x=Pcases(Pcases~=0), cases(end+1)=mk("Phase",0,0,x); end %#ok<AGROW>

ic0=str2num(get_param([mdl '/G1'],'InitialConditions')); %#ok<ST2NM>
vf0=str2double(get_param([mdl '/G1_Vf'],'Value'));
% 由 calibrate_ieee9_closing_angle 实测得到：转子角偏置+40 deg时
% 断路器两侧电压相位最接近。频差工况预补偿 tClose 前累积相角。
syncRotorOffset=40;
% 断开状态实测：原潮流Vf对应G1空载端电压约0.886 pu，Bus4约0.99 pu。
% 因而以1.118倍潮流Vf作为Delta_U=0的同期励磁基准。
syncVfScale=1.118;
rows=cell(numel(cases),1); selected=struct();
for k=1:numel(cases)
    c=cases(k); ic=ic0;
    ic(1)=c.df/p.fbase;               % 初始转速偏差pu
    ic(2)=ic0(2)+syncRotorOffset+c.dphi-360*c.df*p.tClose;
    set_param([mdl '/G1'],'InitialConditions',mat2str(ic,8));
    set_param([mdl '/G1_Vf'],'Value',num2str(vf0*syncVfScale*(1+c.du),12));
    set_param([mdl '/Wref_G1'],'Value',num2str(1+c.df/p.fbase,12));
    set_param([mdl '/CB_G1'],'InitialState','open','SwitchTimes',num2str(p.tClose));
    out=sim(mdl,'StopTime','1.2','ReturnWorkspaceOutputs','on');
    rows{k}=metrics(out,c,p.tClose);
    if (c.Group=="Phase" && c.dphi==20) || (c.Group=="Voltage" && c.du==0)
        selected.(matlab.lang.makeValidName(c.Name))=out;
    end
    fprintf('%2d/%2d %-18s I=%.4g A, |Pe|=%.4g pu, dw=%.4g pu\n', ...
        k,numel(cases),c.Name,rows{k}.I_peak_A,rows{k}.P_peak_pu,rows{k}.omega_dev_max_pu);
end
set_param([mdl '/G1'],'InitialConditions',mat2str(ic0,8));
set_param([mdl '/G1_Vf'],'Value',num2str(vf0,12)); set_param([mdl '/Wref_G1'],'Value','1');
T=struct2table(vertcat(rows{:})); writetable(T,fullfile(outDir,'ieee9_controlled_case_metrics.csv'));
save(fullfile(outDir,'ieee9_controlled_case_results.mat'),'T','cases','selected','-v7.3');
plot_results(T,selected,p,outDir);
close_system(mdl,0);
end

function c=mk(group,du,df,dphi)
c=struct('Name',sprintf('%s_du%+.3f_df%+.3f_phi%+.1f',group,du,df,dphi), ...
 'Group',string(group),'du',du,'df',df,'dphi',dphi);
end

function r=metrics(out,c,tc)
m=out.get('G1_m'); I=out.get('G1_I'); t=I.Time; ix=t>=tc;
pe=m.Output_active_power___Peo__pu_; qe=m.Output_reactive_power__Qeo__pu_;
te=m.Mechanical.Electromagnetic_torque__Te__pu_;
w=m.Mechanical.Rotor_speed__wm___pu_; d=m.Load_angle___delta___deg_;
r=struct('Case',string(c.Name),'Group',c.Group,'Delta_U_pu',c.du,'Delta_f_Hz',c.df, ...
 'Delta_phi_deg',c.dphi,'I_peak_A',max(abs(I.Data(ix,:)),[],'all'), ...
 'P_peak_pu',max(abs(pe.Data(pe.Time>=tc)),[],'all'), ...
 'Q_peak_pu',max(abs(qe.Data(qe.Time>=tc)),[],'all'), ...
 'Te_peak_pu',max(abs(te.Data(te.Time>=tc)),[],'all'), ...
 'omega_dev_max_pu',max(abs(w.Data(w.Time>=tc)-1),[],'all'), ...
 'delta_abs_max_deg',max(abs(d.Data(d.Time>=tc)),[],'all'));
end

function plot_results(T,S,p,outDir)
f=figure('Color','w','Position',[80 80 1150 720]);
groups=["Voltage","Frequency","Phase"];
for k=1:3
  ix=T.Group==groups(k); subplot(2,3,k); 
  if k==1, x=T.Delta_U_pu(ix); xl='Delta U / pu'; elseif k==2, x=T.Delta_f_Hz(ix); xl='Delta f / Hz'; else, x=T.Delta_phi_deg(ix); xl='Delta phi / deg'; end
  plot(x,T.I_peak_A(ix),'ko-','LineWidth',1.2); grid on; xlabel(xl); ylabel('I peak / A'); title(groups(k));
  subplot(2,3,k+3); plot(x,T.P_peak_pu(ix),'ks-','LineWidth',1.2); grid on; xlabel(xl); ylabel('|P| peak / pu');
end
sgtitle('IEEE 9-bus controlled G1 synchronizing-condition study');
exportgraphics(f,fullfile(outDir,'ieee9_controlled_case_summary.png'),'Resolution',180); close(f);
names=fieldnames(S); if isempty(names), return; end
out=S.(names{end}); f=figure('Color','w','Position',[80 80 1050 700]);
for g=1:3, m=out.get(sprintf('G%d_m',g)); w=m.Mechanical.Rotor_speed__wm___pu_; subplot(2,1,1); hold on; plot(w.Time,w.Data,'LineWidth',1.1); d=m.Load_angle___delta___deg_; subplot(2,1,2); hold on; plot(d.Time,d.Data,'LineWidth',1.1); end
subplot(2,1,1); xline(p.tClose,'k--'); grid on; ylabel('Speed / pu'); legend('G1','G2','G3');
subplot(2,1,2); xline(p.tClose,'k--'); grid on; ylabel('Load angle / deg'); xlabel('Time / s'); legend('G1','G2','G3');
sgtitle('Three-machine response for representative non-ideal closing');
exportgraphics(f,fullfile(outDir,'ieee9_three_machine_response.png'),'Resolution',180); close(f);
end
