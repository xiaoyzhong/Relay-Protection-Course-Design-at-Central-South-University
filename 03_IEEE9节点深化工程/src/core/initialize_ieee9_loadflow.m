function LF = initialize_ieee9_loadflow(mdl)
% 使用 Specialized Power Systems 潮流工具初始化三机九节点系统。
if nargin < 1, mdl = 'IEEE9_SynchronousGridConnection'; end
load_system(ieee9_model_file(mdl));
p = ieee9_parameters();
set_param([mdl '/powergui'],'frequency',num2str(p.fbase),'Pbase',num2str(p.Sbase));
set_param([mdl '/G1'],'BusType','PV','Pref','0');
set_param([mdl '/G2'],'BusType','swing','Pref','0');
set_param([mdl '/G3'],'BusType','PV','Pref','85e6');
% 潮流求解时临时闭合G1断路器，使全网只有一个电气岛；求解完成后
% 恢复“仿真开始时断开、tClose时合闸”的研究结构。
set_param([mdl '/CB_G1'],'InitialState','closed');
LF = power_loadflow(mdl,'solve');
if LF.status ~= 1
    set_param([mdl '/CB_G1'],'InitialState','open');
    error('IEEE9潮流未收敛：%s',string(LF.error));
end
set_param([mdl '/CB_G1'],'InitialState','open','SwitchTimes',num2str(p.tClose));
save_system(mdl);
save(fullfile(ieee9_results_dir('01_拓扑与初始化'),'ieee9_loadflow_solution.mat'),'LF','p');
fprintf('IEEE9 load flow converged and machine initial conditions updated.\n');
end
