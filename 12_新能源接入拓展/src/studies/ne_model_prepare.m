function info = ne_model_prepare(cfg)
%NE_MODEL_PREPARE  把模型装配成"研究就绪"状态（内存中，永不 save_system）。
%
%   info = ne_model_prepare(cfg)
%
%   cfg 字段（全部可选，缺省见下方 ne_fill）：
%     model     'IEEE9_NE_Phasor' | 'IEEE9_NE_Phasor_VRE'   （默认基线）
%     tEnd      仿真终止时间 / s                              （默认 5.0）
%     maxStep   最大步长 / s                                  （默认 1e-3）
%     fault     true 时在 p.fault.bus 接入三相短路           （默认 false）
%     voltage   true 时在 6 条 230 kV 母线接入电压量测        （默认 true）
%     loadFlow  true 时在内存中重解潮流（仅用于对比，见下）   （默认 false）
%
%   返回 info 结构：model / file / p / buses / blkFault / vBlk / vLog /
%                   ibr / notes
%
%   ==== 为什么默认不重解潮流（关键，必须写进报告）====
%   实测（MATLAB R2022b，多次独立运行）：
%     1) 交付的 IEEE9_NE_Phasor.slx 内机组初值（th0/Vf）与它自己交付的潮流解
%        ne_baseline_loadflow.mat 不一致：把潮流解写回 InitialConditions 后
%        动态仿真发散（G1 转速 → −5.5 pu，端电压 → 0.31 pu）。
%     2) 沿用交付初值时仿真稳定，但稳态工作点为端电压 ≈1.35–1.37 pu、
%        G1≈−0.021 / G2≈1.051 / G3≈0.607 pu（总发电 ≈1.64 pu@100MVA），
%        而非潮流解的 ≈1.0 pu 与 2.16/0.873 pu。
%     3) power_loadflow(mdl,'solve') 会警告 "cannot set automatically the
%        initial condition of the signal connected to the Pm input"，
%        即它只更新返回结构，不修改 G*_Pm 常数块，因此在内存中重解潮流
%        对动态仿真的工作点没有任何影响。
%   因此本工程把"交付模型在自身初值下收敛到的稳态"定义为基线口径，并把与
%   潮流 .mat 的差异作为明确的模型边界声明，而不是掩盖它。
%
%   本函数不写入任何文件；源工程目录始终只读。

if nargin < 1, cfg = struct(); end
cfg = fill_defaults(cfg);

root = ne_project_root();
addpath(fullfile(root,'src','core'), fullfile(root,'src','baseline'), fullfile(root,'src','studies'));

p    = ne_parameters();
mdl  = char(cfg.model);
file = ne_model_file(mdl);
assert(isfile(file), 'ne_model_prepare:modelMissing', ...
    ['模型文件不存在：%s\n' ...
     '  基线模型：先运行 ne_copy_baseline_model（从源工程只读复制）。\n' ...
     '  新能源模型：需先由建模脚本生成 IEEE9_NE_Phasor_VRE.slx。'], file);

% ---- 装载模型 ----
% 注意：**不**在这里无条件 close+load。装配块（故障/量测/负荷阶跃）是幂等
% 添加的，重复调用不会重复添加；而无条件重载会把调用方刚刚设置好的
% 故障时刻、负荷阶跃等全部清掉（曾导致故障工况实际跑成无故障工况）。
% 需要"干净重载"时请显式调用 ne_model_reset。
if ~bdIsLoaded(mdl)
    load_system(file);
end

% ---- 求解器与基准 ----
set_param(mdl, 'StopTime', num2str(cfg.tEnd), 'MaxStep', num2str(cfg.maxStep));
set_param([mdl '/powergui'], 'frequency', num2str(p.fbase), 'Pbase', num2str(p.Sbase));

% ---- 潮流角色（与 ne_initialize_baseline 保持一致）----
set_param([mdl '/G1'],'BusType','PV',   'Pref','0');
set_param([mdl '/G2'],'BusType','swing','Pref','0');
set_param([mdl '/G3'],'BusType','PV',   'Pref',num2str(p.Pref_G3));

% ---- G1 断路器：研究期间常闭，避免与并网事件叠加 ----
set_param([mdl '/CB_G1'],'InitialState','closed','SwitchTimes','[10 11]');

% ---- 可选：内存中重解潮流（只影响 LF 返回结构，不改变动态工作点）----
if cfg.loadFlow
    LF = power_loadflow(mdl,'solve');
    if ~isfield(LF,'status') || LF.status ~= 1
        warning('ne_model_prepare:lfNotConverged','潮流求解失败：status=%s', string(LF.status));
    end
end

% ---- 可选：Bus5 三相短路 ----
blkFault = '';
if cfg.fault
    blkFault = attach_fault(mdl, p.fault.bus, p.fault.tFault);
end

% ---- 可选：230 kV 母线电压量测 ----
vBlk = struct(); vLog = struct();
if cfg.voltage
    [vBlk, vLog] = attach_bus_voltages(mdl);
end

% ---- IBR（新能源）接口 ----
ibr = ne_ibr_interface(mdl);

info = struct('model',mdl, 'file',file, 'p',p, ...
              'buses',[4 5 6 7 8 9], 'blkFault',blkFault, ...
              'vBlk',vBlk, 'vLog',vLog, 'ibr',ibr, 'haveIBR',ibr.available);
end
% ==================================================================
function cfg = fill_defaults(cfg)
d = struct('model','IEEE9_NE_Phasor','tEnd',5.0,'maxStep',1e-3, ...
           'fault',false,'voltage',true,'loadFlow',false);
f = fieldnames(d);
for k = 1:numel(f)
    if ~isfield(cfg,f{k}) || isempty(cfg.(f{k}))
        cfg.(f{k}) = d.(f{k});
    end
end
end

% ==================================================================
function blk = attach_fault(mdl, bus, tFault) %#ok<INUSD>
%ATTACH_FAULT 在指定 230 kV 母线接入三相短路（做法与源工程暂态稳定模型一致：
% 把三相故障块接到该母线所属线路的端点上）。
blk = sprintf('%s/NE_Fault_Bus%d', mdl, bus);
if getSimulinkBlockHandle(blk) ~= -1
    return
end
% 母线 -> 用它作为"线路右端节点"的那条线路
lname = fault_line_for_bus(bus);
assert(~isempty(lname), 'ne_model_prepare:noLine', '找不到母线 %d 的接线线路', bus);
add_block('powerlib/Elements/Three-Phase Fault', blk, ...
    'InitialStates','0','FaultA','on','FaultB','on','FaultC','on','GroundFault','on', ...
    'SwitchTimes','[1.0 1.05]','FaultResistance','0.01','GroundResistance','0.01', ...
    'Position',[940 980 1010 1060]);
phL = get_param([mdl '/' lname],'PortHandles');
phF = get_param(blk,'PortHandles');
for q = 1:3
    add_line(mdl, phL.RConn(q), phF.LConn(q), 'autorouting','on');
end
end

% ==================================================================
function lname = fault_line_for_bus(bus)
%FAULT_LINE_FOR_BUS 选择一条"右端节点 = bus"的线路，用于在该母线挂接故障/量测。
switch bus
    case 4, lname = 'Line_9_4';
    case 5, lname = 'Line_4_5';
    case 6, lname = 'Line_5_6';
    case 7, lname = 'Line_6_7';
    case 8, lname = 'Line_7_8';
    case 9, lname = 'Line_8_9';
    otherwise, lname = '';
end
end

% ==================================================================
function [vBlk, vLog] = attach_bus_voltages(mdl)
%ATTACH_BUS_VOLTAGES 在 6 条 230 kV 母线上各接入一个三相 V-I 量测块，
% 电压/电流写入工作区变量 NE_v_<bus> / NE_i_<bus>（Timeseries，复数相量）。
vBlk = struct(); vLog = struct();
for bus = [4 5 6 7 8 9]
    lname = fault_line_for_bus(bus);
    blk = sprintf('%s/NE_VI_Bus%d', mdl, bus);
    if getSimulinkBlockHandle(blk) == -1
        add_block('powerlib/Measurements/Three-Phase V-I Measurement', blk, ...
            'VoltageMeasurement','phase-to-ground','CurrentMeasurement','yes', ...
            'Vbase','230e3','OutputType','Complex', ...
            'Position',[500 40+70*mod(bus,4) 580 90+70*mod(bus,4)]);
        phL = get_param([mdl '/' lname],'PortHandles');
        phV = get_param(blk,'PortHandles');
        for q = 1:3
            add_line(mdl, phL.RConn(q), phV.LConn(q), 'autorouting','on');
        end
        names = {sprintf('NE_v_%d',bus), sprintf('NE_i_%d',bus)};
        for q = 1:2
            tw = sprintf('%s/NE_VI_Bus%d_o%d', mdl, bus, q);
            add_block('simulink/Sinks/To Workspace', tw, 'VariableName', names{q}, ...
                'SaveFormat','Timeseries', ...
                'Position',[620 40+70*mod(bus,4)+30*q 720 60+70*mod(bus,4)+30*q]);
            pht = get_param(tw,'PortHandles');
            add_line(mdl, phV.Outport(q), pht.Inport(1), 'autorouting','on');
        end
    end
    vBlk.(sprintf('b%d',bus)) = blk;
    vLog.(sprintf('b%d',bus)) = struct('v',sprintf('NE_v_%d',bus),'i',sprintf('NE_i_%d',bus));
end
end
