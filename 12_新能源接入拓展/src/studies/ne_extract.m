function res = ne_extract(info, out, cfg)
%NE_EXTRACT  从 Simulink 输出对象提取原始时间序列，并计算全部研究指标。
%
%   res = ne_extract(info, out, cfg)
%
%   ==== 指标定义（全部可复算）====
%   系统频率 f(t)：取 **G2（Bus7 平衡机）的转子转速 wm（pu）**。
%     理由：平衡机在潮流与动态中都是全网功率平衡点，其转速直接反映全网
%     惯量中心的平均频率；G1/G3 的转速在故障后会相对 G2 摆动，单独取任一台
%     都会把本地功角振荡误读成频率事件。同步机转速 pu = 频率 pu（同一标幺
%     基值）。同时输出三机转速，便于报告说明三机转速一致性。
%   频率最低点 fNadir：f(t) 在考察窗内（有故障时取故障后，否则取全程）的最小值。
%   RoCoF：df/dt 的最大绝对值（对 f(t) 先做 5 ms 滑动平均以抑制数值噪声，
%     滑动窗宽可复算）。
%   最大功角差 maxAngleSep：max_t max_{i<j} |delta_i(t) − delta_j(t)|，
%     delta 取各机 Load angle（deg）。注意 delta 是相对各自参考的绝对角，
%     本模型三机 Load angle 已登记在同一参考下（源工程同一做法）。
%   最低母线电压 minBusV：6 条 230 kV 母线线电压幅值的最小值；同时记录母线号
%     与时刻。恢复时间 recoveryTime：故障清除后电压首次回升并保持在 0.90 pu
%     以上的时刻（若全程未回到 0.9 pu 记为 Inf 且 recovered=false）。
%   稳定判据（documented）：满足任一条即判 unstable：
%     (1) maxAngleSep > 180 deg（失步的经典判据）；
%     (2) 任一台机 |w−1| 在末段仍单调发散（末段 |w−1| 的最大值 > 0.10 pu）；
%     (3) 任一台机 delta 非有限（数值发散）。
%     否则判 stable。

p   = info.p;
t   = out.get('tout');
n   = numel(t);
m   = ne_empty_metrics();
m.tEnd = t(end); m.nSamples = n;

% ---------- 三机转速 / 功角 / 功率 ----------
W = zeros(n,3); D = zeros(n,3); PE = zeros(n,3); QE = zeros(n,3);
ok = true(1,3);
for g = 1:3
    try
        mm = out.get(sprintf('G%d_m',g));
        W(:,g)  = rs(mm.Mechanical.Rotor_speed__wm___pu_, t);
        D(:,g)  = rs(mm.Load_angle___delta___deg_, t);
        PE(:,g) = rs(mm.Mechanical.Electrical_power__Pe__pu_, t);
        QE(:,g) = rs(mm.Output_reactive_power__Qeo__pu_, t);
    catch ME
        ok(g) = false;
        warning('ne_extract:sigMissing','G%d 信号缺失：%s', g, ME.message);
    end
end
if ~any(ok)
    error('ne_extract:noMachineSignals','三台机的测量信号全部缺失，无法计算指标。');
end

% ---------- 系统频率 = G2（平衡机）转速 ----------
if ok(2)
    f = W(:,2);
else
    f = W(:,find(ok,1));
end

% ---------- 6 条 230 kV 母线电压 ----------
% 来源：ne_model_prepare 在各 230 kV 母线节点接入的三相 V-I 量测块
% （NE_VI_Bus<bus>，输出 1 = Vabc）。
% ==== 峰值 / 有效值（重要，勿漏 sqrt(2)）====
% PSB 相量模式下 V-I 量测块输出的复相量幅值是**峰值**（peak），而本工程的
% 标幺基准 VbaseHV = 230 kV 是**有效值**（RMS）。因此
%     有效值标幺 = |Va − Vb|_peak / VbaseHV / sqrt(2)
% 实测校核：|Va−Vb|/230e3 = 1.3227（峰值/有效值基准），
%           ÷√2 = 0.93529 = 与建模同学记录的 NE_IBR5_V 基态 0.935294 一致。
% 漏掉 √2 会把电压整体抬高 41%，并让 |ΔV|<0.02 的判据差 √2 倍。
SQ2 = sqrt(2);
if ~isfield(info,'vLog') || isempty(fieldnames(info.vLog))
    warning('ne_extract:noVmeas','模型未装配 230 kV 母线电压量测（info.vLog 为空）。');
end
buses = info.buses;
VB = nan(n,6);
haveV = false(n,1);
for k = 1:6
    bus = buses(k);
    if ~isfield(info.vLog, sprintf('b%d',bus))
        continue
    end
    lg = info.vLog.(sprintf('b%d',bus));
    try
        v = out.get(lg.v);
        Vabc = unpack_abc(v.Data);
        assert(size(Vabc,2) >= 3, 'ne_extract:badVmeas','母线 %d 电压量测列数不足 (%d)', bus, size(Vabc,2));
        Vll = abs(Vabc(:,1)-Vabc(:,2))/p.VbaseHV/SQ2;   % 有效值标幺 / pu
        VB(:,k) = rs_v(Vll, v.Time, t);
        haveV(k) = true;
    catch ME
        warning('ne_extract:vMissing','母线 %d 电压缺失（变量 %s, class=%s）：%s', ...
            bus, lg.v, class(v), ME.message);
    end
end

% ---------- 三机端电压（用于报告，不是 230 kV 母线）----------
VT = nan(n,3);
for g = 1:3
    try
        vi = out.get(sprintf('G%d_VI',g));
        Vll = abs(vi.Data(:,1)-vi.Data(:,2))/p.VbaseHV/SQ2;   % 同样峰值->有效值
        VT(:,g) = rs(Vll, t);
    catch
    end
end

% ---------- IBR 输出（若模型就绪）----------
ibr = struct([]);
if info.haveIBR
    for k = 1:numel(info.ibr.buses)
        bus = info.ibr.buses(k);
        e = struct('bus',bus,'t',t,'P',nan(n,1),'Q',nan(n,1),'I',nan(n,1),'V',nan(n,1));
        for fld = {'P','Q','I','V'}
            nm = info.ibr.log.(sprintf('b%d_%s',bus,fld{1}));
            try
                e.(fld{1}) = rs(out.get(nm), t);
            catch
            end
        end
        % 若模型未按契约记录 I，则由 P/Q 与 V 反推
        if all(isnan(e.I)) && any(~isnan(e.P))
            S = e.P + 1i*e.Q;
            e.I = abs(S) ./ max(e.V, eps);
        end
        if isempty(ibr), ibr = e; else, ibr(end+1) = e; end %#ok<AGROW>
    end
end

% ---------- 指标 ----------
% 考察窗：有故障时排除故障前段（频率最低点取 tFault 之后）
if cfg.fault
    iWin = t >= p.fault.tFault;
    tClear = p.fault.tFault + cfg.clearTime;
else
    iWin = true(n,1);
    tClear = NaN;
end

% 频率
fWin = f; fWin(~iWin) = NaN;
[m.fNadir_pu, iN] = min(fWin);
m.fNadir_Hz = m.fNadir_pu * p.fbase;
if isfinite(iN), m.fNadirTime_s = t(iN); end
iSteady = t >= t(end) - max(0.2, 0.1*t(end));
m.fSteady_pu    = mean(f(iSteady),'omitnan');
m.fSteadyDev_pu = m.fSteady_pu - 1;
m.fSteadyDev_Hz = m.fSteadyDev_pu * p.fbase;

% RoCoF（df/dt）
% 相量模式在离散开关瞬间（故障投入/清除、负荷阶跃）会产生数值上极大的
% d(w)/dt，不是物理 RoCoF。为此采用**滑动窗口线性回归斜率**估计 RoCoF：
%   对每个采样点，取其前后各 50 ms（共 100 ms）的 f 数据做一次最小二乘
%   直线拟合，取斜率作为该点的 df/dt。这等价于对 100 ms 窗做低通微分，
%   能给出物理意义上的初始频率变化率（标准做法）。
% 同时给出：
%   rocofMax_*      全窗 |df/dt| 最大值（可能含开关瞬间尖峰，仅供参考）
%   rocofClean_*    排除开关瞬间 ±20 ms 后的最大值（报告采用）
%   rocofResp_*     扰动后 1 s 窗内 |df/dt| 最大值（RoCoF 指标的标准取法）
dt   = mean(diff(t));
half = max(1, round(0.05/dt));
nT   = numel(t);
df   = nan(nT,1);
for i = 1:nT
    i1 = max(1, i-half); i2 = min(nT, i+half);
    if i2-i1 < 3, continue; end
    tt = t(i1:i2); yy = f(i1:i2);
    pp = polyfit(tt - tt(1), yy, 1);
    df(i) = pp(1);
end
df(~iWin) = NaN;
[m.rocofMax_pu_s, iR] = max(abs(df));
m.rocofMax_Hz_s = m.rocofMax_pu_s * p.fbase;
if isfinite(iR), m.rocofTime_s = t(iR); end

dfClean = df;
tSwitch = [];
if cfg.fault
    tSwitch = [p.fault.tFault, p.fault.tFault + cfg.clearTime];
end
if isfield(cfg,'loadStep') && ~isempty(cfg.loadStep)
    tSwitch(end+1) = cfg.loadStep(4);
end
for tc = tSwitch
    dfClean(t >= tc-0.02 & t <= tc+0.02) = NaN;
end
[m.rocofClean_pu_s, iRC] = max(abs(dfClean));
m.rocofClean_Hz_s = m.rocofClean_pu_s * p.fbase;
if isfinite(iRC), m.rocofCleanTime_s = t(iRC); end

% 扰动后 1 s 窗内的最大 RoCoF（标准 RoCoF 指标口径）
if ~isempty(tSwitch)
    t0r = min(tSwitch);
    iResp = t >= t0r & t <= t0r + 1.0;
    [m.rocofResp_pu_s, iRR] = max(abs(df(iResp)));
    m.rocofResp_Hz_s = m.rocofResp_pu_s * p.fbase;
    if isfinite(iRR)
        tr = t(iResp); m.rocofRespTime_s = tr(iRR);
    end
end

% 功角差
sep = zeros(n,1);
for i = 1:3
    for j = i+1:3
        sep = max(sep, abs(D(:,i)-D(:,j)));
    end
end
sepW = sep; sepW(~iWin) = NaN;
[m.maxAngleSep_deg, iA] = max(sepW);
if isfinite(iA), m.angleSepTime_s = t(iA); end
m.finalAngleSep_deg = sep(end);

% 母线电压
if any(haveV)
    Vw = VB; Vw(~iWin,:) = NaN;
    [mm_, ii_] = min(Vw(:), [], 'omitnan');
    m.minBusV_pu = mm_;
    if isfinite(ii_)
        [ir, ic] = ind2sub(size(Vw), ii_);
        m.minBusV_bus    = buses(ic);
        m.minBusV_time_s = t(ir);
    end
    % 恢复时间：故障清除后，6 条母线电压全部 >= 0.90 pu 的首个时刻
    if cfg.fault
        Vmin = min(VB,[],2,'omitnan');
        iAfter = t >= tClear;
        good = iAfter & Vmin >= 0.90;
        if any(good)
            m.recoveryTime_s = t(find(good,1)) - tClear;
            m.recovered = true;
        else
            m.recoveryTime_s = Inf;
            m.recovered = false;
        end
    end
end

% IBR 指标
if ~isempty(ibr)
    Ptot = zeros(n,1); Qtot = zeros(n,1); Itot = zeros(n,1);
    for k = 1:numel(ibr)
        Ptot = Ptot + zeroifnan(ibr(k).P);
        Qtot = Qtot + zeroifnan(ibr(k).Q);
        Itot = max(Itot, zeroifnan(ibr(k).I));
    end
    Pw = Ptot; Pw(~iWin) = NaN;
    m.ibrPeak_pu       = max(abs(Pw),[],'omitnan');
    m.ibrSteady_pu     = mean(Ptot(iSteady),'omitnan');
    m.ibrSteadyQ_pu    = mean(Qtot(iSteady),'omitnan');
    m.ibrCurrentPeak_pu= max(Itot,[],'omitnan');
    if isfield(p.ctrl,'Ilim_pu') && isfinite(m.ibrCurrentPeak_pu)
        m.ibrLimitHit = m.ibrCurrentPeak_pu >= 0.995*p.ctrl.Ilim_pu;
    end
    % 是否在故障期间保持在线：故障窗内 IBR 出力未掉到 0
    if cfg.fault
        iF = t >= p.fault.tFault & t <= tClear;
        m.ibrStayedOnline = any(Ptot(iF) > 0.01) || any(Itot(iF) > 0.01);
    else
        m.ibrStayedOnline = true;
    end
end

% 功率量（统一折算到 **100 MVA 系统基准**）
%   ==== 单位口径（团队最终裁决，勿再改）====
%   模型 G*_m 的 Electrical_power__Pe__pu_ / Qeo 是**各机自身容量基准**的 pu，
%   必须乘 machineMVA/Sbase 才能相加、才能与 p.baseline.Pe_pu（系统基准）对齐。
%   交叉验证：Peo×MVA = [-5.91, 194.97, 77.04] MW ≈ 230 kV 侧 V-I 相量实测
%   [-6.37, 193.56, 76.55] MW。
ownRatio = p.machineMVA(:)'/p.Sbase;         % [G1 G2 G3] = [2.5 1.92 1.28]
PeSys = PE .* ownRatio;                      % n x 3, pu@100 MVA
QeSys = QE .* ownRatio;

% 功率平衡（用于稳态门控）
%   ==== 口径说明（重要）====
%   负荷是恒阻抗（P∝V²）且同步机无 AVR：注入功率会被电压上升吃掉，
%   "ΣPe + P_ne 恒定"在数学上不成立。因此**不做硬功率守恒判据**，
%   改用**稳态质量**判据（|Δw|、|ΔV|），见 ne_steady_check。
%   下面的 pGen/pSync 一律为 100 MVA 基准，供报告与参考。
m.pSync_pu = sum(mean(PeSys(iSteady,:),1,'omitnan'));
m.pIbr_pu  = 0;
if ~isempty(ibr)
    m.pIbr_pu = m.ibrSteady_pu;              % IBR 出力按契约已是 pu@100 MVA
end
m.pGen_pu = m.pSync_pu + m.pIbr_pu;
% 负荷侧估算仅作为**参考量**记录，不作为判据
[m.pLoadEst_pu, m.qLoadEst_pu] = ne_load_estimate(p, mean(VB(iSteady,:),1,'omitnan'), buses);
m.pBalance_pu = m.pGen_pu - m.pLoadEst_pu;      % 仅参考
m.Pe_pu_100 = mean(PeSys(iSteady,:),1,'omitnan');
m.Qe_pu_100 = mean(QeSys(iSteady,:),1,'omitnan');

% 稳定判据
finiteAll = all(isfinite(W(iSteady,:)),'all') && all(isfinite(D(iSteady,:)),'all');
iEnd = t >= t(end) - max(0.5, 0.2*t(end));
wDevEnd = max(abs(W(iEnd,:)-1),[],'all');
if ~finiteAll
    m.verdict = 'unstable'; m.verdictReason = '末段出现非有限数值（数值发散）';
elseif m.maxAngleSep_deg > 180
    m.verdict = 'unstable';
    m.verdictReason = sprintf('最大功角差 %.1f deg > 180 deg（失步）', m.maxAngleSep_deg);
elseif wDevEnd > 0.10
    m.verdict = 'unstable';
    m.verdictReason = sprintf('末段最大转速偏差 %.3f pu > 0.10 pu（单调发散）', wDevEnd);
else
    m.verdict = 'stable';
    m.verdictReason = sprintf('最大功角差 %.1f deg <= 180 deg 且末段转速偏差 %.4f pu <= 0.10 pu', ...
        m.maxAngleSep_deg, wDevEnd);
end

res = struct('t',t, 'f',f, 'w',W, 'delta',D, 'Pe',PE, 'Qe',QE, ...
             'Vbus',VB, 'Vterm',VT, 'ibr',ibr, 'buses',buses, ...
             'metrics',m, 'valid',false, 'notes',{{}}, ...
             'ssCheck',struct('passed',false,'reason','pending'), ...
             'cfg',cfg, 'dispatch',struct([]), 'baseline',struct([]));
end

% ==================================================================
function y = rs(ts, t)
%RS 把一个 timeseries 重采样到公共时间向量（hold 前值以保证因果性）。
if isempty(ts) || isempty(ts.Time)
    y = nan(numel(t),1); return
end
y = interp1(ts.Time, ts.Data, t, 'previous', 'extrap');
y = y(:);
end

function y = rs_v(x, tt, t)
%RS_V 重采样一个普通数值序列。
if isempty(x) || isempty(tt)
    y = nan(numel(t),1); return
end
y = interp1(tt, x, t, 'previous', 'extrap');
y = y(:);
end

function A = unpack_abc(D)
%UNPACK_ABC 兼容 V-I 量测块的两种输出形式：
%   1) 数值矩阵 n x 3（OutputType = Complex，列 = A/B/C 相）
%   2) 带 Vabc 字段的 bus / struct（块参数输出成结构体时）
if isnumeric(D)
    A = D; return
end
if isstruct(D)
    f = fieldnames(D);
    for k = 1:numel(f)
        if contains(lower(f{k}),'vabc') || strcmpi(f{k},'V')
            A = D.(f{k}); return
        end
    end
    % 退化：取第一个数值字段
    for k = 1:numel(f)
        if isnumeric(D.(f{k})), A = D.(f{k}); return; end
    end
end
error('ne_extract:unpack','无法解析 V-I 量测输出（class=%s）', class(D));
end

function y = zeroifnan(x)
y = x; y(isnan(y)) = 0;
end
