function [base, res] = ne_measure_baseline(info)
%NE_MEASURE_BASELINE  现场实测"无 IBR、无故障"的动态基线（带磁盘缓存）。
%
%   [base, res] = ne_measure_baseline(info)
%
%   与 ne_baseline_measured 的区别：本函数**总是**跑一次仿真，并把结果写入
%   results/02_研究基础/ne_baseline_measured.mat 作为缓存与证据。
%   ne_baseline_measured 优先读 ne_parameters.m 里的团队口径；本函数用于
%   独立复核该口径是否仍然成立（run_ne_validation 会调用它做回归检查）。
%
%   同时做一次**负荷模型标定**（p.baseline.loadModelCaveat 的定量依据）：
%   把三个负荷的 ActivePower/InductivePower 依次置 0 / 名义 / 2 倍名义，
%   记录三机总出力，得到"名义负荷功率 → 实际抽取功率"的标定表。

if nargin < 1 || isempty(info)
    info = ne_model_prepare(struct('model','IEEE9_NE_Phasor','tEnd',5.0,'voltage',true));
end
p = ne_parameters();

% ---------- 基线运行 ----------
b = ne_model_prepare(struct('model',info.model,'tEnd',5.0,'maxStep',1e-3, ...
                            'fault',false,'voltage',true,'loadFlow',false));
if b.haveIBR
    try
        b.ibr.setAll(struct('penetration',0,'P_ne_total_pu',0,'Q_ne_total_pu',0, ...
                            'droopOn',false,'vsgOn',false,'lvrt',true,'trip',true));
    catch ME
        warning('ne_measure_baseline:ibrReset','IBR 退出失败：%s', ME.message);
    end
end
out = sim(b.model,'ReturnWorkspaceOutputs','on');
cfg = struct('fault',false,'clearTime',0,'penetration',0);
res = ne_extract(b, out, cfg);
iSt = res.t >= res.t(end) - 0.5;

base = struct();
base.model  = b.model;
base.buses  = res.buses;

% ==== 单位折算（关键，勿漏）====
% 模型 G*_m 的 Pe / Peo / Qeo 是**各机自身容量基准**的 pu；本工程统一口径是
% 100 MVA 系统基准，因此必须乘 machineMVA/Sbase 后再相加。
% 交叉验证：Peo × MVA = [-5.91, 194.97, 77.04] MW，与 230 kV 侧 V-I 相量实测
% [-6.37, 193.56, 76.55] MW 一致（差 1% 内，差的是定子/变压器损耗）。
ownRatio = p.machineMVA(:)'/p.Sbase;      % [2.5 1.92 1.28]
base.Pe_pu_own  = mean(res.Pe(iSt,:), 1, 'omitnan');
base.Peo_pu_own = nan(1,3);
for g = 1:3
    try
        m = out.get(sprintf('G%d_m',g));
        ts = m.Output_active_power___Peo__pu_;
        base.Peo_pu_own(g) = mean(interp1(ts.Time, ts.Data, res.t(iSt),'previous','extrap'),'omitnan');
    catch
    end
end
base.Qeo_pu_own = mean(res.Qe(iSt,:), 1, 'omitnan');
base.ownRatio   = ownRatio;
base.Pe_pu      = base.Pe_pu_own  .* ownRatio;   % pu@100 MVA
base.Peo_pu     = base.Peo_pu_own .* ownRatio;
base.Qeo_pu     = base.Qeo_pu_own .* ownRatio;
base.delta_deg  = mean(res.delta(iSt,:), 1, 'omitnan');
base.totalPsync_pu = sum(base.Pe_pu);            % pu@100 MVA（渗透率分母）
base.Vbus_pu    = mean(res.Vbus(iSt,:), 1, 'omitnan');
base.f_pu       = mean(res.f(iSt),'omitnan');
base.w_pu       = mean(res.w(iSt,:), 1, 'omitnan');
base.machineMVA = p.machineMVA;
base.source     = sprintf(['现场实测（ne_measure_baseline）：IBR 全退出、无故障、' ...
    'tEnd=%.1f s，取末段 0.5 s 均值；Pe/Peo 已由自身基准折算到 100 MVA 系统基准' ...
    '（乘 machineMVA/Sbase）'], res.t(end));
base.fromCache  = false;

% ---------- 负荷模型标定（一次性、定量）----------
base.calibration = calibrate_load_model(b.model, p);
base.calibrated  = true;

[~, base.ss] = ne_steady_check(res, p, cfg);

try
    cacheFile = fullfile(ne_results_dir('02_研究基础'),'ne_baseline_measured.mat');
    save(cacheFile,'base');
catch ME
    warning('ne_measure_baseline:noSave','基线缓存写入失败（不影响结果）：%s', ME.message);
end
end

% ==================================================================
function cal = calibrate_load_model(mdl, p)
%CALIBRATE_LOAD_MODEL 负荷模型标定：名义负荷 → 实际抽取功率。
%   在内存中改三个负荷块的 ActivePower/InductivePower（**不保存模型**），
%   分别在 0 / 名义 / 2x名义 三档下跑稳态，记录三机总出力 Pe 与 6 条母线电压。
%   由于同步机是定 Pm（无一次调频闭环到原动机），负荷增量必须由机组转速下降
%   （惯量释放）或网损变化吸收，因此这里报告的是**运行点**对比，而不是严格
%   的"负荷功率=增发功率"；但足以定量回答"每个名义负荷实际抽取多少"。
%
%   返回 cal 结构数组，每档含：
%     scale, Pload_nominal_pu, Pe_total_pu, Vbus_pu, f_pu, dPe_pu(相对 0 档)

scales = [0 1 2];
N = numel(scales);
cal = struct('scale',num2cell(scales), 'Pload_nominal_pu',num2cell(zeros(1,N)), ...
             'Pe_total_pu',num2cell(nan(1,N)), 'Vbus_pu',{cell(1,N)}, ...
             'f_pu',num2cell(nan(1,N)), 'dPe_pu',num2cell(nan(1,N)), ...
             'Pload_est_fromV2_pu',num2cell(nan(1,N)), ...
             'Qload_est_fromV2_pu',num2cell(nan(1,N)), 'note','');

% 记录原始值
orig = struct();
for b = [5 6 8]
    blk = sprintf('%s/Load_Bus%d', mdl, b);
    orig.(sprintf('b%d',b)) = struct('P',get_param(blk,'ActivePower'), ...
                                     'Q',get_param(blk,'InductivePower'));
end
restore = onCleanup(@() restore_loads(mdl, orig));

set_param(mdl,'StopTime','4.0','MaxStep','1e-3');
for k = 1:N
    s = scales(k);
    Pnom = 0;
    for b = [5 6 8]
        blk = sprintf('%s/Load_Bus%d', mdl, b);
        i = p.loads(:,1)==b;
        P0 = p.loads(i,2)*1e6; Q0 = p.loads(i,3)*1e6;
        set_param(blk,'ActivePower',num2str(s*P0),'InductivePower',num2str(s*Q0));
        Pnom = Pnom + p.loads(i,2)/p.Sbase;
    end
    cal(k).Pload_nominal_pu = s*Pnom;
    try
        o = sim(mdl,'ReturnWorkspaceOutputs','on');
        t = o.get('tout'); iSt = t >= t(end)-0.5;
        Pt = 0;
        for g = 1:3
            m = o.get(sprintf('G%d_m',g));
            ts = m.Mechanical.Electrical_power__Pe__pu_;
            Pt = Pt + mean(interp1(ts.Time, ts.Data, t(iSt),'previous','extrap'),'omitnan');
        end
        cal(k).Pe_total_pu = Pt;
        w = o.get('G2_m');
        cal(k).f_pu = mean(interp1(w.Mechanical.Rotor_speed__wm___pu_.Time, ...
            w.Mechanical.Rotor_speed__wm___pu_.Data, t(iSt),'previous','extrap'),'omitnan');
        % 6 条 230 kV 母线电压（把负荷实际抽取功率与电压一起记录，供标定引用）
        Vb = nan(1,6);
        for j = 1:6
            try
                s = b.vLog.(sprintf('b%d',info.buses(j)));
                vv = o.get(s.v);
                Vll = abs(vv.Data(:,1)-vv.Data(:,2))/230e3;
                Vb(j) = mean(interp1(vv.Time, Vll, t(iSt),'previous','extrap'),'omitnan');
            catch
            end
        end
        cal(k).Vbus_pu = {Vb};
        % 由实测电压按恒阻抗定义式计算负荷抽取（与名义值对照，即为标定结论）
        [Pz, Qz] = ne_load_estimate(p, Vb, info.buses);
        cal(k).Pload_est_fromV2_pu = Pz;
        cal(k).Qload_est_fromV2_pu = Qz;
    catch ME
        cal(k).note = sprintf('仿真失败：%s', ME.message);
    end
end
cal(1).dPe_pu = 0;
for k = 2:N
    cal(k).dPe_pu = cal(k).Pe_total_pu - cal(1).Pe_total_pu;
end
end

% ==================================================================
function restore_loads(mdl, orig)
for b = [5 6 8]
    try
        blk = sprintf('%s/Load_Bus%d', mdl, b);
        o = orig.(sprintf('b%d',b));
        set_param(blk,'ActivePower',o.P,'InductivePower',o.Q);
    catch
    end
end
end
