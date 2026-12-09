function [T, csvFile, pngFile, cct] = run_ne_fault_lvrt(varargin)
%RUN_NE_FAULT_LVRT  LVRT / 暂态稳定研究：扫 Bus5 三相短路的故障清除时间。
%
%   [T, csvFile, pngFile, cct] = run_ne_fault_lvrt()
%   [...] = run_ne_fault_lvrt('Penetration',0.20,'Bus',8,'Type','pv','Verbose',true)
%
%   ==== 研究内容 ====
%   在 p.fault.bus（默认 Bus5）施加三相短路，故障持续时间取 p.fault.clearTimes
%   = [0.05 0.10 0.15 0.20 0.25] s，对下列 IBR 形态逐一重复：
%     noIBR      无新能源（渗透率 0）
%     ibr_lvrt   有新能源，LVRT 不脱网（限流 + 无功优先）
%     ibr_trip   有新能源，低压直接脱网（对比组）
%
%   ==== 输出 ====
%   CSV: results/03_LVRT与暂态稳定/ne_fault_lvrt.csv
%        一行一个工况，列为 penetration, bus, type, clearTime,
%        maxAngleSep_deg, minBusV_pu, ibrStayedOnline, verdict（外加
%        valid/fNadir_pu/recoveryTime_s/notes 便于追溯）
%   CSV: .../ne_fault_lvrt_cct.csv     各配置的 CCT 与插值说明
%   PNG: .../ne_fault_lvrt_vs_cleartime.png
%
%   ==== CCT 的插值方式（明确说明）====
%   对每条配置，把 maxAngleSep(clearTime) 视为分段线性函数，在**首次超过
%   180 deg 的相邻两个扫描点之间做线性插值**求 180 deg 交点，作为 CCT。
%   若全部点都 <= 180 deg，则不外推，报 "CCT >= 最大扫描点"；若首个点即
%   超过 180 deg，报 "CCT <= 最小扫描点"。所有情形都在 cct.<config>.how
%   与 CSV 的 interpolation_note 列里写明。
%
%   ==== 重要前提 ====
%   只有通过初始稳态门控的工况才参与 CCT 拟合（valid=1）；无效工况仍写入
%   CSV 但 valid=0，并在趋势图中不参与判断，避免把无效工况混进结论。

ip = inputParser;
addParameter(ip,'Penetration',0.20,@(x)isnumeric(x)&&isscalar(x));
addParameter(ip,'Bus',8,@(x)isnumeric(x)&&isscalar(x));
addParameter(ip,'Type','pv',@(x)ischar(x)||isstring(x));
addParameter(ip,'tEnd',5.0,@(x)isnumeric(x)&&isscalar(x));
addParameter(ip,'ClearTimes',[],@(x)isnumeric(x));
addParameter(ip,'Verbose',true,@(x)islogical(x)||ismember(x,[0 1]));
parse(ip,varargin{:});
o = ip.Results;
p = ne_parameters();

opt = struct('penetration',o.Penetration, 'bus',o.Bus, 'type',char(o.Type), ...
             'tEnd',o.tEnd, 'verbose',logical(o.Verbose));
if ~isempty(o.ClearTimes), opt.clearTimes = o.ClearTimes; end

% 从磁盘上的干净模型开始，避免上一次运行在内存里留下的装配块（故障/量测/
% 负荷阶跃）影响本次结果 —— 实测中这会让"同一配置"两次运行给出不同 verdict。
% ne_model_reset 只卸载+重载，绝不 save_system。
ne_model_reset('IEEE9_NE_Phasor');
ne_model_reset('IEEE9_NE_Phasor_VRE');

[csvFile, pngFile, T] = ne_fault_lvrt_core(opt);

% 重新汇总 CCT（与 core 内一致，供调用方直接使用）
cct = struct();
validN = ne_col(T,'valid');
cfgNames = T.config;
if iscell(cfgNames), cfgNames = cellfun(@char, cfgNames, 'UniformOutput', false); end
unames = unique(cfgNames,'stable');
for k = 1:numel(unames)
    nm = unames{k};
    S = T(strcmp(cfgNames,nm) & validN>0,:);
    if isempty(S), continue; end
    ctS = ne_col(S,'clearTime_s');
    aS  = ne_col(S,'maxAngleSep_deg');
    [ctS,io] = sort(ctS); aS = aS(io);
    ic = find(aS>180,1,'first');
    if ~isempty(ic) && ic>1
        t1=ctS(ic-1); t2=ctS(ic); a1=aS(ic-1); a2=aS(ic);
        cct.(nm) = t1 + (180-a1)*(t2-t1)/(a2-a1);
    else
        cct.(nm) = NaN;
    end
end
if o.Verbose
    fprintf('\n结果文件：\n  %s\n  %s\n', csvFile, pngFile);
end
end
