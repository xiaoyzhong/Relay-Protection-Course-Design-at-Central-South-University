function base = ne_baseline_measured(info, forceMeasure)
%NE_BASELINE_MEASURED  取"无 IBR、无故障"的动态实测基线工作点。
%
%   base = ne_baseline_measured(info)
%   base = ne_baseline_measured(info, true)   % 强制现场重测（含负荷模型标定）
%
%   默认走**快路径**：直接读取 ne_parameters.m 里团队统一的 p.baseline.*
%   （100 MVA 基准，勿乘容量比），不跑仿真。若需要独立复核该口径是否仍成立
%   （run_ne_validation 会这么做），传 forceMeasure = true。
%   ==== 单位口径（已由独立复测确认，勿再改）====
%   模型 `G*_m` 里的 `Output_active_power___Peo__pu_`、`Electrical_power__Pe__pu_`、
%   以及 `Te*wm` 三者彼此一致（比值 0.88–1.00），**单位都是 100 MVA 系统基准的 pu**，
%   **不是**机组自身容量基准 —— 乘容量比会差 1.6–2.5 倍。
%   本次口径：同步机出力一律取 `Pe = Te*wm`（= 机构 Electrical_power），
%   稳态总出力 sum(Pe) = 1.6377 pu@100 MVA，作为渗透率的分母。
%
%   ==== 数据来源优先级 ====
%   1) p.baseline.Pe_pu（由 ne_parameters.m 提供，团队统一口径）—— 默认路径；
%   2) 若字段缺失，则现场 sim 一次基线模型实测（带磁盘缓存）。
%
%   返回 base 字段：
%     Pe_pu            [1x3] G1/G2/G3 稳态有功 / pu(100 MVA)
%     Peo_pu           [1x3] 机构输出 Peo / pu(100 MVA)
%     Qeo_pu           [1x3] 稳态无功 / pu(100 MVA)
%     delta_deg        [1x3] 稳态功角 / deg
%     totalPsync_pu    三机总有功 / pu(100 MVA) = 渗透率分母
%     Vbus_pu          [1x6] 6 条 230 kV 母线电压 / pu（实测/缓存，可为 NaN）
%     f_pu             稳态频率 / pu
%     source           口径说明

p = ne_parameters();
base = struct();
if nargin < 2, forceMeasure = false; end
if nargin < 1, info = struct(); end

% ---------- 强制重测 ----------
if forceMeasure
    base = ne_measure_baseline(info);   % 注意：本函数签名只接收 info
    return
end

% ---------- 路径 1：参数文件提供的团队统一口径 ----------
if isfield(p,'baseline') && isfield(p.baseline,'Pe_pu') && numel(p.baseline.Pe_pu) == 3
    base.Pe_pu        = p.baseline.Pe_pu(:)';
    base.totalPsync_pu= pickfield(p.baseline,'totalPsync_pu', sum(base.Pe_pu));
    base.Peo_pu       = pickfield(p.baseline,'Peo_pu', NaN(1,3));
    base.Qeo_pu       = pickfield(p.baseline,'Qeo_pu', NaN(1,3));
    base.delta_deg    = pickfield(p.baseline,'delta_deg', NaN(1,3));
    base.machineMVA   = pickfield(p.baseline,'machineMVA', p.machineMVA);
    base.source       = sprintf(['ne_parameters.m 中 p.baseline.*（团队统一实测口径）：' ...
        'Pe = Te*wm，pu@100 MVA；sum(Pe) = %.4f pu'], base.totalPsync_pu);
    base.fromCache    = false;
    base.Vbus_pu      = NaN(1,6);
    base.f_pu         = NaN;
    base.calibrated   = false;

    % 电压/频率等附加信息：若磁盘缓存可用则补上（不阻塞）
    try
        cacheFile = fullfile(ne_results_dir('02_研究基础'), 'ne_baseline_measured.mat');
        if isfile(cacheFile)
            L = load(cacheFile,'base');
            if isfield(L,'base')
                b = L.base;
                if isfield(b,'Vbus_pu') && numel(b.Vbus_pu) == 6, base.Vbus_pu = b.Vbus_pu; end
                if isfield(b,'f_pu') && isfinite(b.f_pu),        base.f_pu    = b.f_pu;    end
                if isfield(b,'ss'),                              base.ss      = b.ss;      end
                if isfield(b,'calibration'),                     base.calibration = b.calibration; end
                base.calibrated = true;
            end
        end
    catch
    end
    return
end

% ---------- 路径 2：现场实测（参数文件未提供时）----------
warning('ne_baseline_measured:noParamField', ...
    'p.baseline.Pe_pu 不存在，改为现场实测基线（较慢，建议在 ne_parameters.m 中固化）。');
[b, ~] = ne_measure_baseline(info);
base = b;
end

function v = pickfield(s, name, dflt)
if isfield(s,name) && ~isempty(s.(name))
    v = s.(name);
else
    v = dflt;
end
end
