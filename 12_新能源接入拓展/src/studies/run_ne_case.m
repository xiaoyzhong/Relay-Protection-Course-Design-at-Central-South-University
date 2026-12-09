function res = run_ne_case(cfg)
%RUN_NE_CASE  跑通**一个**新能源接入工况，返回结果结构（含原始时间序列与指标）。
%
%   res = run_ne_case(cfg)
%
%   ==== cfg 字段（全部可选）====
%     penetration  渗透率 0..0.4（缺省 0）          见下方"渗透率的落实"
%     penBase      渗透率分母口径：'measured'(默认) | 'capacity'(570 MVA，仅对照)
%     bus          IBR 接入母线 5/6/8（缺省 8；仅 3 处均有 IBR 时才有意义）
%     type         'pv' | 'wind'（缺省 'pv'；本工程两者都用受控电流源等效）
%     fault        是否在 p.fault.bus 施加三相短路（缺省 false）
%     clearTime    故障持续时间 / s（缺省 0.10；tClear = tFault + clearTime）
%     droop        IBR 是否投入 P–f / Q–V 下垂（缺省 true）
%     vsg          IBR 是否投入虚拟同步机惯量支撑（缺省 false）
%     lvrt         IBR 是否 LVRT 不脱网（缺省 true）；false = 低压直接脱网
%     trip         IBR 是否强制脱网（缺省 false）
%     loadStep     [母线 有功增量MW 无功增量Mvar 时刻s]，缺省 []（无负荷阶跃）
%     qRef         额外无功给定 / pu（注入为正；负值 = 吸收无功），缺省 0
%     vRef         IBR 电压参考 / pu（缺省 p.ctrl.Vref）
%     droopV       Q–V 下垂系数（缺省 p.ctrl.droop_v）
%     droopF       P–f 下垂系数（缺省 p.ctrl.droop_f）
%     tEnd         仿真时长 / s（缺省 5）
%     maxStep      最大步长 / s（缺省 1e-3）
%     model        模型名（缺省 'IEEE9_NE_Phasor_VRE'，自动回退到基线）
%     allowNoIBR   IBR 不可用时是否降级为"IBR 出力 0"继续跑（缺省 false）
%     verbose      打印进度（缺省 false）
%
%   ==== 渗透率的落实（关键，必须写清）====
%   本函数把渗透率落实为**可平衡的调度**：
%     penBase = 'measured' : P_ne_total = penetration * P_sync_base_pu
%                            （= penetration * 2.7438 pu@100MVA，**默认**，
%                              团队裁决口径 p.baseline.penBaseDecision='measured'）
%     penBase = 'capacity' : P_ne_total = penetration * sum(p.machineMVA)/p.Sbase
%                            （= 渗透率 x 570 MVA，仅作文档对照，不进趋势图）
%   然后同步机按 **G3 → G2 → G1** 的优先顺序减发等量有功（G3 先减完再减 G2）。
%   若 IBR 出力超过全部同步机可减容量，则扣到 0 并把 invalid 记入 notes。
%   这样"只注入不减发"导致的系统持续加速被彻底避免。
%
%   ==== 返回 res 字段 ====
%     t            时间向量 / s
%     f            系统频率 / pu（= G2 平衡机转子转速，见 ne_metrics_core）
%     w            三机转速 / pu            [n x 3]
%     delta        三机功角 / deg           [n x 3]
%     Pe, Qe       三机电磁功率 / pu        [n x 3]
%     Vbus         6 条 230 kV 母线电压 / pu[n x 6]（列序 = res.buses）
%     Vterm        三机端电压 / pu          [n x 3]
%     ibr          struct 数组，每个接入点的 P/Q/I/V 时间序列（IBR 不可用时为空）
%     buses        母线列序 [4 5 6 7 8 9]
%     metrics      指标结构（见 compute_metrics）
%     valid        该工况是否通过初始稳态门控
%     notes        cellstr，记录降级/失败原因
%     cfg          实际使用的配置
%
%   绝不写入源工程；绝不对模型 save_system。

if nargin < 1, cfg = struct(); end
cfg = defaults(cfg);
res = struct();

% ---- 是否需要 IBR 模型 ----
spec     = ne_ibr_spec();
wantIBR  = cfg.penetration > 0 || cfg.loadStepActive || cfg.qRef ~= 0;
haveFile = isfile(spec.file);
if cfg.penetration > 0 && ~haveFile && ~cfg.allowNoIBR
    res = empty_result(cfg);
    res.notes{end+1} = sprintf(['新能源模型尚未就绪：%s 不存在。\n' ...
        '  请先由建模脚本生成该模型（接口契约见 src/studies/ne_ibr_spec.m）。\n' ...
        '  若要用基线模型做单元测试，请设 cfg.allowNoIBR = true（IBR 出力按 0 处理）。'], spec.file);
    res.valid = false;
    if cfg.verbose
        fprintf('[run_ne_case] %s\n', res.notes{end});
    end
    return
end

% ---- 选择模型 ----
if wantIBR && haveFile, mdl = spec.model; else, mdl = 'IEEE9_NE_Phasor'; end
cfg.model = mdl;

% ---- 装配模型 ----
info = ne_model_prepare(struct('model',mdl, 'tEnd',cfg.tEnd, 'maxStep',cfg.maxStep, ...
                               'fault',cfg.fault, 'voltage',true, 'loadFlow',false));
p = info.p;
if ~info.haveIBR && cfg.penetration > 0
    res0 = empty_result(cfg);
    res0.notes{end+1} = sprintf(['cfg.penetration=%.3f > 0，但模型 %s 没有可用的 IBR 接口，' ...
        '无法真正注入新能源。\n' ...
        '  这会让"渗透率"名不副实（只有同步机减发、没有 IBR 增发）。\n' ...
        '  原因：%s'], cfg.penetration, mdl, info.ibr.reason);
    res0.dispatch = struct('requested_pu',NaN, 'note','aborted: no IBR interface');
    res0.valid = false;
    if cfg.verbose, fprintf('[run_ne_case] %s\n', res0.notes{end}); end
    res = res0;
    return
end

% ---- 警告/说明累积容器 ----
% 必须在最早使用之前定义：dispatch_machines / IBR 配置都可能追加说明，
% 而 res 要到最后由 ne_extract 构造（曾因此报 "无法识别的字段名称 notes"）。
notes = {};

% ---- 基线同步机出力（用于渗透率守恒口径）----
% 一律使用 ne_baseline_measured：它优先读 ne_parameters.m 里团队统一的
% p.baseline.Pe_pu（100 MVA 基准，勿乘容量比），字段缺失时才现场实测。
base = ne_baseline_measured(info);
Pbase_pu = base.totalPsync_pu;
if strcmpi(cfg.penBase,'capacity')
    Pne_total = cfg.penetration * sum(p.machineMVA)/p.Sbase;
else
    Pne_total = cfg.penetration * Pbase_pu;
end

% ---- 同步机减发：**由模型侧负责，脚本不写 G*_Pm** ----
% 团队裁决（ne-model-builder 已实现）：模型顶层 NE_ALLOC_* 读取 NE_IBR*_P_ref
% 算出所需减发量，按 G3→G2→G1 分配并叠加到 PmSum_G{k}；同时识别脚本写进
% G*_Pm 的"已减发量"、只补差额（因此即使写了也不会重复减发）。
% 为路径最短、口径单一，脚本**保持 G*_Pm 为交付原值**，只做可行性判定
% （请求注入是否超过同步机可减容量），用于门控与报告。
[redInfo, notes] = check_dispatch_feasible(p, base, Pne_total, notes);
res_dispatchFeasible = redInfo.feasible; %#ok<NASGU>

% ---- 配 IBR ----
% 参数写入失败必须**明确终止该工况**，不能被吞掉继续跑：若 IBR 参数没写进去，
% 仿真会用上一次（或默认）参数运行，结果看起来"正常"但其实是错的 ——
% 这是最危险的一类静默失败。因此这里直接判 invalid 并跳过 sim。
%
% ==== Vref 必须取该母线的**基态电压**，不能用 1.0 pu（重要）====
% 基线机端/母线电压只有 ≈0.935 pu（无 AVR）。若把 Q–V 下垂的 Vref 设成 1.0，
% 下垂环会认为电压严重偏低而猛发无功，随后把电压推得更高、再反过来把 Q 打到
% 限幅，出现"电压塌到 0.62 pu、IBR 电流顶到 1.2 pu"的假象（实测复现过）。
% 物理上正确的参考点应是该母线的基态电压，下垂只负责"偏离基态时提供支撑"。
VrefVec = baseline_Vref(p, base, info.ibr.buses);
if info.haveIBR
    try
        ne_ibr_set(mdl, struct( ...
            'enable', cfg.penetration > 0, ...
            'P_ne_total_pu', Pne_total, ...
            'Q_ne_total_pu', cfg.qRef, ...
            'droopOn', cfg.droop, ...
            'droopF', cfg.droopF, 'droopV', cfg.droopV, ...
            'Vref', VrefVec, 'vsgOn', cfg.vsg, ...
            'lvrt', cfg.lvrt, 'trip', cfg.trip));
    catch ME
        res0 = empty_result(cfg);
        res0.notes{end+1} = sprintf(['IBR 参数写入失败，已终止该工况（不运行仿真）：%s\n' ...
            '  原因：参数未写入时仿真会沿用旧值/默认值，结果不可用。'], ME.message);
        res0.valid = false;
        res = res0;
        if cfg.verbose, fprintf('[run_ne_case] %s\n', res.notes{end}); end
        return
    end
end

% ---- 负荷阶跃 ----
% cfg.loadStep = [母线 有功增量MW 无功增量Mvar 阶跃时刻s]
if cfg.loadStepActive
    ne_apply_load_step(mdl, cfg.loadStep(1), cfg.loadStep(2), ...
                       cfg.loadStep(3), cfg.loadStep(4));
end

% ---- 故障时刻 ----
if cfg.fault
    tClear = p.fault.tFault + cfg.clearTime;
    set_param(info.blkFault, 'SwitchTimes', sprintf('[%.6f %.6f]', p.fault.tFault, tClear));
end

% ---- 运行 ----
try
    out = sim(mdl, 'ReturnWorkspaceOutputs','on');
catch ME
    res = empty_result(cfg);
    res.notes{end+1} = sprintf('仿真失败（sim 抛出异常）：%s', ME.message);
    res.valid = false;
    if cfg.verbose, fprintf('[run_ne_case] %s\n', res.notes{end}); end
    return
end

% ---- 数据集完整性防护（绝不允许静默 NaN 流入 CSV）----
% 背景：Simulink 在数据集过大/磁盘不足时会把数据写到 tempdir（MAT 记录）；
% 若该盘空间不足，它会**自动删除数据集**，只给一条警告，此后所有
% out.get(...) 返回空、三机转速全 NaN。这里显式检测并**抛异常**（不静默）。
[okDs, diagDs] = local_dataset_ok(out);
if ~okDs
    error('run_ne_case:datasetLost', ...
        ['仿真输出数据集不完整/不可用：%s\n' ...
         '  疑似 tempdir 所在磁盘空间不足，导致 Simulink 自动删除数据集。\n' ...
         '  当前 tempdir = %s（可用 %.2f GB）\n' ...
         '  处置：把 TEMP/TMP 指到可用空间充足的盘后重跑（本项目用 F:，\n' ...
         '  ne_project_setup 会自动在 F:/C: 中挑空间最大的一个；\n' ...
         '  也可在启动 MATLAB 前设置 $env:TEMP/$env:TMP），不要用 NaN 结果继续分析。'], ...
        diagDs, tempdir(), local_free_gb(tempdir()));
end

% ---- 提取指标 ----
res = ne_extract(info, out, cfg);
if ~isempty(notes)
    res.notes = [res.notes(:); notes(:)]';
end
% 防御：任何一步异常都返回结构完整的 invalid 结果，绝不抛裸异常给调用方
% （调用方按 res.valid / res.notes 判断，避免"崩溃被当成没有工况"）。
if isempty(res.t) || numel(res.t) < 10
    res.valid = false;
    res.notes{end+1} = '仿真输出时间向量为空或过短，指标不可用。';
    res.cfg = cfg;
    if cfg.verbose, fprintf('[run_ne_case] %s\n', res.notes{end}); end
    return
end
res.dispatch = redInfo;
res.dispatch.Pne_total_pu = Pne_total;
res.dispatch.penBase = cfg.penBase;
res.dispatch.Pbase_pu = Pbase_pu;
res.baseline = base;
res.cfg = cfg;
% ---- 初始稳态门控 ----
% 把"是否有意扰动"告诉门控：负荷阶跃工况下总量守恒不再适用。
cfg4ss = cfg;
cfg4ss.perturb = cfg.loadStepActive;
[res.valid, res.ssCheck] = ne_steady_check(res, p, cfg4ss);
if ~res.valid
    res.notes{end+1} = sprintf('初始稳态门控未通过：%s', res.ssCheck.reason);
end
if cfg.verbose
    fprintf('[run_ne_case] valid=%d  fNadir=%.4f  maxAngle=%.2f deg\n', ...
        res.valid, res.metrics.fNadir_pu, res.metrics.maxAngleSep_deg);
end
end

% ==================================================================
function vr = baseline_Vref(p, base, buses)
%BASELINE_VREF 取各 IBR 接入母线的**基态电压**作为 Q–V 下垂参考（pu，有效值）。
%   优先用 p.baseline.Vbus_pu（团队口径）；否则用实测缓存 base.Vbus_pu；
%   再否则退回 p.ctrl.Vref（并给出警告）。
vr = nan(1,numel(buses));
Vb = [];
if isfield(p,'baseline') && isfield(p.baseline,'Vbus_pu') && ...
        numel(p.baseline.Vbus_pu) == 6
    Vb = p.baseline.Vbus_pu(:)';
end
if isempty(Vb) && nargin > 1 && isstruct(base) && isfield(base,'Vbus_pu') && ...
        numel(base.Vbus_pu) == 6
    Vb = base.Vbus_pu(:)';
end
if isempty(Vb) || ~any(isfinite(Vb))
    warning('run_ne_case:noBaselineVref', ...
        ['没有可用的基线母线电压，Q–V 下垂参考退回 p.ctrl.Vref = %.3f。\n' ...
         '  注意：若与真实基态（≈0.935 pu）不符，下垂会给出错误的无功指令。'], p.ctrl.Vref);
    vr(:) = p.ctrl.Vref;
    return
end
allBus = [4 5 6 7 8 9];
for k = 1:numel(buses)
    idx = find(allBus == buses(k), 1);
    if ~isempty(idx) && isfinite(Vb(idx))
        vr(k) = Vb(idx);
    else
        vr(k) = p.ctrl.Vref;
    end
end
end

% ==================================================================
function cfg = defaults(cfg)
d = struct('penetration',0, 'penBase','measured', 'bus',8, 'type','pv', ...
           'fault',false, 'clearTime',0.10, 'droop',true, 'vsg',false, ...
           'lvrt',true, 'trip',false, 'loadStep',[], 'qRef',0, ...
           'droopF',[], 'droopV',[], 'vRef',[], 'tEnd',5.0, 'maxStep',1e-3, ...
           'model','', 'allowNoIBR',false, 'verbose',false);
f = fieldnames(d);
for k = 1:numel(f)
    if ~isfield(cfg,f{k}) || isempty(cfg.(f{k}))
        cfg.(f{k}) = d.(f{k});
    end
end
cfg.loadStepActive = ~isempty(cfg.loadStep);
p = ne_parameters();
if isempty(cfg.droopF), cfg.droopF = p.ctrl.droop_f; end
if isempty(cfg.droopV), cfg.droopV = p.ctrl.droop_v; end
if isempty(cfg.vRef),   cfg.vRef   = p.ctrl.Vref;   end
end

% ==================================================================
function [info, notes] = check_dispatch_feasible(p, base, Pne_total, notes)
%CHECK_DISPATCH_FEASIBLE 判定"请求的 IBR 注入是否超过同步机可减容量"。
%
%   本函数**不写任何模型参数** —— 同步机减发由模型顶层 NE_ALLOC_* 负责。
%   它只做可行性判定，供稳态门控与报告使用。
%
%   Pe100_pu 来自 base.Pe_pu，已是 100 MVA 系统基准（= Peo_own × machineMVA/Sbase）。
%   顺序 G3 → G2 → G1（与模型侧 NE_ALLOC_* 一致）。
order  = [3 2 1];
Pe100  = base.Pe_pu(:)';                    % [G1 G2 G3] pu@100MVA
avail  = zeros(1,3);
for k = 1:3
    g = order(k);
    avail(g) = max(Pe100(g), 0);
end
remain = Pne_total;
reduce100 = zeros(1,3);
for k = 1:3
    g = order(k);
    r = min(avail(g), remain);
    reduce100(g) = r;
    remain = remain - r;
end
info = struct('order',order, 'basePe100_pu',Pe100, ...
              'reduce100_pu',reduce100, 'unserved100_pu',remain, ...
              'requested_pu',Pne_total, 'feasible', remain <= 1e-9, ...
              'owner','model:NE_ALLOC_*');
if remain > 1e-9
    info.warning = sprintf(['请求 IBR 出力 %.4f pu 超过同步机可减容量 %.4f pu，' ...
        '有 %.4f pu 无法被减发抵消：该渗透率不可行，工况标记为 invalid。'], ...
        Pne_total, Pne_total-remain, remain);
    notes{end+1} = info.warning;
end
end

% ==================================================================
function ne_apply_load_step(mdl, bus, dP_MW, dQ_Mvar, tStep)
%NE_APPLY_LOAD_STEP 在 tStep 时刻对指定负荷母线施加**负荷阶跃**。
%
%   参数：bus 母线号，dP_MW 有功增量 / MW，dQ_Mvar 无功增量 / Mvar，
%         tStep 阶跃投入时刻 / s
%
%   实现方式（不修改原有负荷块、不修改模型文件）：
%   在该母线上并联一个"附加三相 RLC 负荷"，其功率固定为增量值，用一个
%   **三相断路器**在 tStep 投入（t=0 断开）。这样阶跃是真正的时域事件，
%   且不改动原有负荷块参数。
p = ne_parameters();
idx = p.loads(:,1) == bus;
assert(any(idx), 'run_ne_case:badLoadBus', '负荷母线 %d 不存在', bus);

lname = ne_fault_line_for_bus(bus);
blkLoad = sprintf('%s/NE_LS_Load_Bus%d', mdl, bus);
blkBrk  = sprintf('%s/NE_LS_Brk_Bus%d', mdl, bus);
if getSimulinkBlockHandle(blkLoad) ~= -1
    % 已装配过，只更新时间与功率
    set_param(blkBrk, 'SwitchTimes', num2str(tStep));
    set_param(blkLoad, 'ActivePower', num2str(dP_MW*1e6), ...
                       'InductivePower', num2str(abs(dQ_Mvar)*1e6));
    return
end

add_block('powerlib/Elements/Three-Phase Parallel RLC Load', blkLoad, ...
    'Configuration','Y (grounded)','NominalVoltage','230e3', ...
    'NominalFrequency',num2str(p.fbase), ...
    'ActivePower',num2str(dP_MW*1e6),'InductivePower',num2str(abs(dQ_Mvar)*1e6), ...
    'CapacitivePower','0','LoadType','constant Z', ...
    'Position',[840 200 920 260]);

add_block('powerlib/Elements/Three-Phase Breaker', blkBrk, ...
    'InitialState','open','SwitchTimes',num2str(tStep), ...
    'BreakerResistance','1e-3','Position',[780 200 830 260]);

phL = get_param([mdl '/' lname],'PortHandles');
phB = get_param(blkBrk,'PortHandles');
phD = get_param(blkLoad,'PortHandles');
for q = 1:3
    add_line(mdl, phL.RConn(q), phB.LConn(q), 'autorouting','on');
    add_line(mdl, phB.RConn(q), phD.LConn(q), 'autorouting','on');
end
end

% ==================================================================
function lname = ne_fault_line_for_bus(bus)
%NE_FAULT_LINE_FOR_BUS 一条"右端节点 = bus"的线路名（与 ne_model_prepare 一致）。
switch bus
    case 4, lname = 'Line_9_4';
    case 5, lname = 'Line_4_5';
    case 6, lname = 'Line_5_6';
    case 7, lname = 'Line_6_7';
    case 8, lname = 'Line_7_8';
    case 9, lname = 'Line_8_9';
    otherwise
        error('run_ne_case:badBus','不支持的研究母线：%d', bus);
end
end

% ==================================================================
function res = empty_result(cfg)
res = struct('t',[], 'f',[], 'w',[], 'delta',[], 'Pe',[], 'Qe',[], ...
             'Vbus',[], 'Vterm',[], 'ibr',struct([]), ...
             'buses',[4 5 6 7 8 9], ...
             'metrics',ne_empty_metrics(), 'valid',false, 'notes',{{}}, ...
             'ssCheck',struct('passed',false,'reason','not run'), ...
             'cfg',cfg, 'dispatch',struct([]), 'baseline',struct([]));
end

% ==================================================================
function [ok, diag] = local_dataset_ok(out)
%LOCAL_DATASET_OK 检查仿真输出数据集是否完整（防止 tempdir 磁盘不足导致静默 NaN）
ok = false; diag = '';
try
    w = out.who;
catch ME
    diag = sprintf('无法读取 out.who：%s', ME.message);
    return
end
mustHave = {'tout','G1_m','G2_m','G3_m'};
miss = mustHave(~ismember(mustHave, w));
if ~isempty(miss)
    diag = sprintf('输出缺少变量 %s（共 %d 项）', strjoin(miss,','), numel(w));
    return
end
% 关键量必须是有限实数
try
    t = out.get('tout');
    if isa(t,'timeseries'), t = t.Data; end
    if isempty(t) || any(~isfinite(t(:))), diag = 'tout 为空或含非有限值'; return; end
    for g = 1:3
        mm = out.get(sprintf('G%d_m',g));
        wm = mm.Mechanical.Rotor_speed__wm___pu_;
        if isa(wm,'timeseries'), wm = wm.Data; end
        if isempty(wm) || any(~isfinite(wm(:)))
            diag = sprintf('G%d 转速含空值/非有限值（数据集可能被删除）', g); return
        end
    end
catch ME
    diag = sprintf('读取关键信号失败：%s', ME.message);
    return
end
ok = true;
end

% ==================================================================
function gb = local_free_gb(p)
%LOCAL_FREE_GB 路径所在盘可用空间 / GB（失败返回 NaN）
gb = NaN;
try
    gb = java.io.File(p).getUsableSpace()/1e9;
catch
end
end