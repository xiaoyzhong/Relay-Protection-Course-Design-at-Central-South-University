function [ok, chk] = ne_steady_check(res, p, cfg)
%NE_STEADY_CHECK  工况有效性门控：只有通过的工况才允许进入趋势结果。
%
%   [ok, chk] = ne_steady_check(res, p, cfg)
%
%   ==== 判据（团队最终裁决，2026-10-01 第二次更正）====
%     (1) 三机转速一致性：末段 max |w_i − w̄| < 1e-3 pu
%     (2) 三机转速偏差：末段 max |w_i − 1| < 5e-3 pu（频率未漂移）
%     (3) 各机 Pm ≥ 0 且未触限幅（p.fault 之外，由 res.dispatch 判定）；
%     (4) 信号有效性：末段转速/功角全部有限，且至少 4 条 230 kV 母线电压有效。
%
%   ==== 为什么**不**把 |ΔV| 当门控（重要）====
%   基线模型无 AVR、恒阻抗负荷（P∝V²）、基态电压仅 0.935 pu。实测：只注入
%   10 MW 就让 Bus5 电压升高 ≈ +0.0238 pu（约 3%/10 MW）。也就是说纯有功
%   注入必然抬高电压，`|ΔV|<0.02` 在纯 P 工况下**数学上不可能满足**，
%   用它当门控会把所有合法工况误判为 invalid。
%   ΔV 改为**物理结果**输出（见 chk.dVbus_pu / res.Vbus），并在文档里按
%   Lead 给出的论证解读：
%     在无 AVR、基态 0.935 pu、恒阻抗负荷的基线里，纯有功注入必然抬高电压
%     （约 3%/10 MW）；电压升高又使恒阻抗负荷增大，所以"注入多少就等量少发
%     同步机"不成立。**这个过电压本身就是新能源接入必须解决的问题**，
%     也正是 Q–V 电压支撑研究的价值。
%   因此：纯 P–f 工况只用 |Δw| 与 Pm 门控，ΔV 作为结果报告；
%   投入 Q–V 下垂的工况则要求 ΔV 明显小于纯 P 工况 —— 那是电压支撑有效的证据。
%
%   阈值可用 cfg.ssTol* 覆盖：ssTolSpeedSpread / ssTolWSpeed / ssTolPmMin。

chk = struct('passed',false, 'reason','', ...
             'maxSpeedSpread_pu',NaN, 'maxSpeedDev_pu',NaN, ...
             'dVmax_pu',NaN, 'dVbus_pu',NaN(1,6), 'nValidBusV',0, ...
             'pSync_pu',NaN, 'pIbr_pu',NaN, 'pTotal_pu',NaN, ...
             'pBaseline_pu',NaN, 'pConserveRes_pu',NaN, ...
             'pmOK',NaN, 'pmWorst',NaN, ...
             'criterion','steadyState', ...
             'tolSpeedSpread',1e-3, 'tolWSpeed',5e-3, 'tolPmMin',-1e-6, ...
             'detail',struct());

t = res.t;
ok = false;
if isempty(t) || numel(t) < 10
    chk.reason = '没有有效的仿真输出（时间向量为空或过短）';
    return
end

% 阈值覆盖
if isfield(cfg,'ssTolSpeedSpread') && ~isempty(cfg.ssTolSpeedSpread)
    chk.tolSpeedSpread = cfg.ssTolSpeedSpread;
end
if isfield(cfg,'ssTolWSpeed') && ~isempty(cfg.ssTolWSpeed)
    chk.tolWSpeed = cfg.ssTolWSpeed;
end

iSt = t >= t(end) - max(0.5, 0.2*t(end));
W   = res.w(iSt,:);
if isempty(W) || ~any(isfinite(W),'all')
    chk.reason = '末段三机转速全为 NaN';
    return
end

% (1)(2) 转速
wbar   = mean(W, 2, 'omitnan');
chk.maxSpeedSpread_pu = max(max(abs(W - wbar), [], 2), [], 'omitnan');
chk.maxSpeedDev_pu    = max(max(abs(W - 1), [], 2), [], 'omitnan');

% (3) 各机 Pm ≥ 0 且未触限幅
% Pm 由模型侧 NE_ALLOC_* 施加；这里通过 res.Pm_pu（若可用）或 dispatch 记录判定。
chk.pmWorst = NaN;
if isfield(res,'Pm_pu') && ~isempty(res.Pm_pu)
    chk.pmWorst = min(res.Pm_pu);
    chk.pmOK = chk.pmWorst >= chk.tolPmMin;
else
    chk.pmOK = true;      % 无 Pm 记录时不判该项（基线模型路径）
end
chk.dVbus_pu = nan(1,6);
Vbase = get_baseline_Vbus(p, res.buses);
Vnow  = mean(res.Vbus(iSt,:), 1, 'omitnan');
if any(isfinite(Vbase))
    chk.dVbus_pu = Vnow - Vbase;
    chk.dVmax_pu = max(abs(chk.dVbus_pu), [], 'omitnan');
else
    chk.dVmax_pu = NaN;    % 没有基线电压可比 -> 该项不判，reason 里说明
end

% (4) 信号有效性
chk.nValidBusV = sum(all(isfinite(res.Vbus(iSt,:)),1));

% 功率量（仅报告，不判据）
m = res.metrics;
chk.pSync_pu = m.pSync_pu;
chk.pIbr_pu  = m.pIbr_pu;
if ~isfinite(chk.pIbr_pu), chk.pIbr_pu = 0; end
chk.pTotal_pu = chk.pSync_pu + chk.pIbr_pu;
if isfield(p,'baseline') && isfield(p.baseline,'totalPsync_pu')
    chk.pBaseline_pu = p.baseline.totalPsync_pu;
else
    chk.pBaseline_pu = NaN;
end
chk.pConserveRes_pu = chk.pTotal_pu - chk.pBaseline_pu;

bad = {};
if ~(chk.maxSpeedSpread_pu < chk.tolSpeedSpread)
    bad{end+1} = sprintf('三机转速不一致 max|w-wbar| = %.3e pu (门限 %.0e)', ...
        chk.maxSpeedSpread_pu, chk.tolSpeedSpread);
end
if ~(chk.maxSpeedDev_pu < chk.tolWSpeed)
    bad{end+1} = sprintf('末段转速偏差 max|w-1| = %.3e pu (门限 %.0e)', ...
        chk.maxSpeedDev_pu, chk.tolWSpeed);
end
if chk.pmOK == false
    bad{end+1} = sprintf('存在同步机 Pm < 0（最差 %.4f pu），减发量超过可减容量', chk.pmWorst);
end
if chk.nValidBusV < 4
    bad{end+1} = sprintf('有效的 230 kV 母线电压只有 %d 条 (<4)', chk.nValidBusV);
end

% 不可行工况（IBR 出力超过同步机可减容量）直接判 invalid 并给出明确原因
if isfield(res,'dispatch') && ~isempty(res.dispatch) && ...
        isfield(res.dispatch,'feasible') && ~res.dispatch.feasible
    bad{end+1} = sprintf(['渗透率不可行：请求 IBR 出力 %.4f pu 超过同步机可减容量 %.4f pu' ...
        '（不可减发部分 %.4f pu）'], res.dispatch.requested_pu, ...
        res.dispatch.requested_pu - res.dispatch.unserved100_pu, ...
        res.dispatch.unserved100_pu);
end

chk.detail.threeMachineSpeed = struct('G1',mean(res.w(iSt,1),'omitnan'), ...
    'G2',mean(res.w(iSt,2),'omitnan'), 'G3',mean(res.w(iSt,3),'omitnan'));
chk.detail.Psync_pu   = chk.pSync_pu;
chk.detail.Pibr_pu    = chk.pIbr_pu;
chk.detail.Pgen_total_pu     = chk.pTotal_pu;
chk.detail.Psync_baseline_pu = chk.pBaseline_pu;
chk.detail.Vbus_now_pu  = Vnow;
chk.detail.Vbus_base_pu = Vbase;
chk.detail.dVbus_pu     = chk.dVbus_pu;
chk.detail.fSteadyDev_pu= m.fSteadyDev_pu;
if isfield(cfg,'penetration'), chk.detail.penetration = cfg.penetration; end

if isempty(bad)
    ok = true;
    chk.passed = true;
    if isfinite(chk.dVmax_pu)
        chk.reason = sprintf(['通过（稳态质量判据）：转速差 %.2e pu、转速偏差 %.2e pu、' ...
            '有效母线 %d 条；ΔV 作为物理结果：max|dV| = %.4f pu（不作为门控，' ...
            '见 ne_steady_check 文件头说明）'], ...
            chk.maxSpeedSpread_pu, chk.maxSpeedDev_pu, chk.nValidBusV, chk.dVmax_pu);
    else
        chk.reason = sprintf(['通过（稳态质量判据）：转速差 %.2e pu、转速偏差 %.2e pu、' ...
            '有效母线 %d 条'], chk.maxSpeedSpread_pu, chk.maxSpeedDev_pu, chk.nValidBusV);
    end
else
    chk.passed = false;
    chk.reason = strjoin(bad, '；');
end
end

% ==================================================================
function Vb = get_baseline_Vbus(p, buses)
%GET_BASELINE_VBUS 取基线 6 条 230 kV 母线电压（pu），优先磁盘缓存。
Vb = nan(1,numel(buses));
if isfield(p,'baseline') && isfield(p.baseline,'Vbus_pu') && ...
        numel(p.baseline.Vbus_pu) == numel(buses)
    Vb = p.baseline.Vbus_pu(:)';
    return
end
try
    f = fullfile(ne_results_dir('02_研究基础'),'ne_baseline_measured.mat');
    if isfile(f)
        L = load(f,'base');
        if isfield(L,'base') && isfield(L.base,'Vbus_pu') && ...
                numel(L.base.Vbus_pu) == numel(buses)
            Vb = L.base.Vbus_pu(:)';
        end
    end
catch
end
end
