function LF = ne_initialize_baseline(varargin)
%NE_INITIALIZE_BASELINE 在本工程的基线模型副本上重新求解潮流，建立自洽基线。
%
%   LF = NE_INITIALIZE_BASELINE()
%
%   为什么必须重解潮流：
%   源工程的相量模型 .slx 内已固化的同步机初值与其交付的潮流 .mat 并不一致
%   （G1 的 th0/Vf 是更早一次求解的结果，G2 的 Pm 常数块与潮流给定也对不上）。
%   若直接沿用，基线本身就是不自洽的，后续所有新能源对比都会建立在这个偏差上。
%   本函数在**本工程自己的模型副本**上重解潮流，源工程只读。
%
%   求解流程（与源工程 initialize_ieee9_loadflow.m 的做法一致）：
%     1) 设置 powergui 频率与容量基准；
%     2) G2 = swing，G1/G3 = PV；
%     3) 潮流求解期间临时闭合 CB_G1，使全网为单一电气岛；
%     4) power_loadflow 求解；成功后恢复"初始断开、tClose 合闸"。

ip = inputParser;
addParameter(ip,'Model','IEEE9_NE_Phasor',@(x)ischar(x)||isstring(x));
addParameter(ip,'Verbose',true,@(x)islogical(x)||ismember(x,[0 1]));
parse(ip,varargin{:});
mdl  = char(ip.Results.Model);
verb = logical(ip.Results.Verbose);

p = ne_parameters();
f = ne_model_file(mdl);
assert(isfile(f),'基线模型不存在，请先运行 ne_copy_baseline_model。\n缺失：%s',f);

wasLoaded = bdIsLoaded(mdl);
if ~wasLoaded, load_system(f); end

% ---- 1) 基准设置 ----
set_param([mdl '/powergui'],'frequency',num2str(p.fbase),'Pbase',num2str(p.Sbase));

% ---- 2) 潮流角色 ----
set_param([mdl '/G1'],'BusType','PV','Pref','0');
set_param([mdl '/G2'],'BusType','swing','Pref','0');
set_param([mdl '/G3'],'BusType','PV','Pref',num2str(p.Pref_G3));

% ---- 3) 临时闭合 G1 断路器 ----
cb = [mdl '/CB_G1'];
cbWas = get_param(cb,'InitialState');
set_param(cb,'InitialState','closed');

cleanup = onCleanup(@() restoreState());
    function restoreState()
        try
            set_param(cb,'InitialState',cbWas);
        catch
        end
    end

% ---- 4) 求解 ----
LF = power_loadflow(mdl,'solve');

if ~isfield(LF,'status') || LF.status ~= 1
    errMsg = '未知错误';
    if isfield(LF,'error'), errMsg = char(string(LF.error)); end
    set_param(cb,'InitialState','open','SwitchTimes',num2str(p.tClose));
    error('ne_initialize_baseline:notConverged','潮流未收敛：%s',errMsg);
end

% ---- 恢复研究结构：G1 起始断开，tClose 合闸 ----
set_param(cb,'InitialState','open','SwitchTimes',num2str(p.tClose));
save_system(mdl);

% ---- 保存基线 ----
outDir = ne_results_dir('01_基线与模型');
save(fullfile(outDir,'ne_baseline_loadflow.mat'),'LF','p');
pth = fullfile(outDir,'ne_baseline_loadflow.mat');

if verb
    fprintf('基线潮流已收敛（迭代 %d 次），结果：\n  %s\n', LF.iterations, pth);
    try
        fprintf('  平衡机出力 sm(%d).Pmec = %.4f pu\n', p.pvGens(end), LF.sm(2).Pmec);
    catch
    end
end
end
