function r=run_closed_loop_sync_case(p,varargin)
% 运行、保存并绘制一个闭环同期工况。
if nargin<1||isempty(p),p=closed_loop_sync_parameters();end
ip=inputParser;
addParameter(ip,'SaveResult',true,@(x)islogical(x)||ismember(x,[0 1]));
addParameter(ip,'OutputRoot',fullfile(fileparts(mfilename('fullpath')),'results'),@(x)ischar(x)||isstring(x));
parse(ip,varargin{:});opt=ip.Results;
r=simulate_closed_loop_sync(p);
if opt.SaveResult
 stamp=char(datetime('now','Format','yyyyMMdd_HHmmss'));
 outDir=fullfile(char(opt.OutputRoot),stamp);if ~isfolder(outDir),mkdir(outDir);end
 save(fullfile(outDir,'closed_loop_sync_result.mat'),'r','p');
 writetable(struct2table(r.metrics),fullfile(outDir,'metrics.csv'),'Encoding','UTF-8');
 T=table(r.t,r.E,r.omega*p.f0,r.dphi,r.du,r.df,r.Pe,r.Qe,r.Pm,r.Efd,r.I, ...
   r.Pref,r.Qref,logical(r.permit),logical(r.closeCmd), ...
   'VariableNames',{'Time_s','Voltage_pu','Frequency_Hz','Phase_deg','DeltaU_pu', ...
   'DeltaF_Hz','P_pu','Q_pu','Pm_pu','Efd_pu','Current_pu','Pref_pu','Qref_pu','SyncPermit','BreakerClosed'});
 writetable(T,fullfile(outDir,'timeseries.csv'),'Encoding','UTF-8');
 plotResult(r,fullfile(outDir,'closed_loop_sync_overview.png'));
 r.outputDir=outDir;
end
disp(struct2table(r.metrics));
end

function plotResult(r,fileName)
p=r.params;f=figure('Color','w','Position',[40 40 1300 850]);
tl=tiledlayout(f,3,2,'TileSpacing','compact','Padding','compact');
ax=nexttile(tl);plot(ax,r.t,r.E,'LineWidth',1.3);hold(ax,'on');yline(ax,1,'k--');grid(ax,'on');ylabel(ax,'Voltage / pu');title(ax,'励磁调压');
ax=nexttile(tl);plot(ax,r.t,r.omega*p.f0,'LineWidth',1.3);hold(ax,'on');yline(ax,p.f0,'k--');grid(ax,'on');ylabel(ax,'Frequency / Hz');title(ax,'调速与频率');
ax=nexttile(tl);plot(ax,r.t,r.dphi,'LineWidth',1.3);hold(ax,'on');yline(ax,p.sync.phimaxDeg,'r:');yline(ax,-p.sync.phimaxDeg,'r:');grid(ax,'on');ylabel(ax,'Delta phi / deg');title(ax,'相角追赶');
ax=nexttile(tl);plot(ax,r.t,r.du,r.t,r.df,'LineWidth',1.2);grid(ax,'on');ylabel(ax,'Mismatch');legend(ax,'Delta U / pu','Delta f / Hz');title(ax,'同期误差');
ax=nexttile(tl);plot(ax,r.t,r.Pe,r.t,r.Pref,'--','LineWidth',1.3);hold(ax,'on');plot(ax,r.t,r.Pm,':','LineWidth',1.2);grid(ax,'on');ylabel(ax,'P / pu');xlabel(ax,'Time / s');legend(ax,'Pe','Pref','Pm');title(ax,'并网后有功—调速控制');
ax=nexttile(tl);plot(ax,r.t,r.Qe,r.t,r.Qref,'--',r.t,r.Efd,':','LineWidth',1.3);grid(ax,'on');ylabel(ax,'Q / pu, Efd / pu');xlabel(ax,'Time / s');legend(ax,'Qe','Qref','Efd');title(ax,'并网后无功—励磁控制');
axs=findall(f,'Type','axes');if r.closed,for ax=axs',xline(ax,r.closeTime,'k--','Close','HandleVisibility','off');end,end
title(tl,'闭环调压、调频、自动同期及并网后P/Q控制');
exportgraphics(f,fileName,'Resolution',180);close(f);
end
