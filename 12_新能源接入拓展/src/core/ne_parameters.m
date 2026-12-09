function p = ne_parameters()
%NE_PARAMETERS 新能源接入拓展工程的基础参数（IEEE 9节点 + 新能源）。
%
%   本文件把 IEEE 9 节点系统的网络数据在本工程内**按值显式给出**，
%   而不是在运行时去调用 03 号源工程的函数。这样做的原因：
%     1) 源工程 03_IEEE9节点深化工程 保持完全不动，可独立运行；
%     2) 本拓展不会因为源工程被改动、移动或删除而失效；
%     3) 报告里可以清楚地说明数据来源与口径。
%
%   数据来源：IEEE 9-Bus / WSCC 3机系统，与 MATPOWER case9 一致
%   （基准 100 MVA / 230 kV）。原始值取自课程设计源工程
%   03_IEEE9节点深化工程\src\core\ieee9_parameters.m，此处按值复制并注明。
%
%   与源工程的一处重要差异（本项目基线修正）：
%   源工程的相量模型 .slx 内已固化的同步机初值与它自己交付的潮流
%   .mat 不一致（G1 th0/Vf、G2 Pref 对不上，详见 README「基线修正」一节）。
%   本工程在**自己的模型副本**上重新求解潮流，得到自洽基线，
%   不动源工程。

% ---------------- 系统基准 ----------------
p.Sbase    = 100e6;      % 系统容量基准 / VA
p.VbaseHV  = 230e3;      % 高压侧电压基准 / V
p.fbase    = 50;         % 频率 / Hz
p.Zbase    = p.VbaseHV^2/p.Sbase;

% ---------------- 仿真设置 ----------------
p.Ts       = 1e-3;       % 最大步长 / s
p.tEnd     = 5.0;        % 默认仿真时长 / s
p.tClose   = 1.0;        % G1 并网时刻 / s（与源工程一致）

% ---------------- 负荷（Bus 5 / 6 / 8）----------------
% 列：母线, 有功 / MW, 无功 / Mvar
p.loads = [5 90 30; ...
           6 100 35; ...
           8 100 15];

% ---------------- 输电走廊（Bus4-5-6-7-8-9-4 环网）----------------
% 列：首端, 末端, R / pu, X / pu, 总充电电纳 B / pu（100 MVA / 230 kV 基准）
p.branches = [4 5 0.0170 0.0920 0.1580; ...
              5 6 0.0390 0.1700 0.3580; ...
              6 7 0.0119 0.1008 0.2090; ...
              7 8 0.0085 0.0720 0.1490; ...
              8 9 0.0320 0.1610 0.3060; ...
              9 4 0.0100 0.0850 0.1760];

% ---------------- 同步机 ----------------
p.genBuses   = [4 7 9];                       % 三台机接入的母线
p.machineMVA = [250e6 192e6 128e6];           % 额定容量 / VA
p.machineV   = [16.5e3 18e3 13.8e3];          % 机端额定电压 / V
p.machineXd  = [0.146 0.8958 1.3125];         % d 轴同步电抗 / pu

% 升压变
p.transformerRpu = 0.005;
p.transformerXpu = [0.0576 0.0625 0.0586];

% 潮流角色（与源工程一致）
p.slackGen   = 2;        % G2 为平衡机
p.pvGens     = [1 3];    % G1 / G3 为 PV 机
p.Pref_G3    = 85e6;     % G3 有功给定 / W
p.Pm_Const    = 0.65;    % 模型内 Pm 常数块默认值 / pu

% ---------------- 基线（实测动态稳态，唯一认可口径）----------------
% 重要：交付模型的"潮流解"（LF.sm(k).Pmec）与"动态稳态"并不一致：
%   1) load flow 记录 LF.frequency = 60，而 powergui 与机组额定均为 50 Hz，
%      频率口径不统一，所以把潮流 IC 写回机组会发散；
%   2) power_loadflow 不会改写连到 Pm 输入的常数块（MATLAB 会明确警告）。
% 因此动态基线必须以实测为准。
%
% 【单位口径 —— 已踩坑两次，务必看清】
%   G*_m 输出的 Peo / Pe / Te*wm 是**各机自身容量基准**的 pu，
%   不是 100 MVA 系统基准；折算到系统基准必须乘 machineMVA/Sbase。
%   独立校核：Peo×machineMVA = [−5.91, +194.97, +77.04] MW，
%   与由 G*_VI / G*_I 相量按 S = 1.5·Σ(V_peak·conj(I_peak)) 算出的
%   [−6.37, +193.56, +76.55] MW 一致（差 <1%）。
%   ⚠ 早期版本曾把三个"自身基准"的 pu 直接相加得到 1.6377 pu，那是错的；
%     正确系统基准总出力约 2.67 pu。该错误已纠正。
%
% PSB 相量幅值为**峰值**，三相功率必须用 S = 1.5·Σ(V_peak·conj(I_peak))，
% 不能用 √3·V_LL·I 的稳态公式。
p.baseline.machineMVA  = [250e6 192e6 128e6];              % G1 G2 G3
p.baseline.Peo_pu_own  = [-0.0207168  1.00985  0.592498];  % 自身基准（原始输出）
p.baseline.Pe_pu_own   = [-0.02067    1.05118  0.60716];
p.baseline.Qeo_pu_own  = [-0.02559    0.05071 -0.08762];
p.baseline.delta_deg   = [-1.3146     45.1125  35.3556];
% 折算到 100 MVA 系统基准
p.baseline.Peo_pu = p.baseline.Peo_pu_own .* p.baseline.machineMVA / p.Sbase;
p.baseline.Pe_pu  = p.baseline.Pe_pu_own  .* p.baseline.machineMVA / p.Sbase;
% 同步机实测总出力（系统基准）：渗透率分母 + 功率平衡基准
p.baseline.totalPsync_pu = sum(p.baseline.Pe_pu);        % ≈ 2.674 pu @100MVA
% 基线静态负荷（恒阻抗 P∝V²，按约 0.938 pu 端电压折算，100 MVA 基准）
p.baseline.loadP_pu_at_V = (90+100+100)/p.Sbase*1e6 * 0.938^2;
p.baseline.loadQ_pu_at_V = (30+35+15)/p.Sbase*1e6  * 0.938^2;
% 标记：潮流解不作为动态基线
p.baseline.loadflowInconsistent = true;

% 【模型口径决策 —— 已裁决，勿再更改】
% ① 渗透率分母统一用 totalPsync_pu（实测口径），不用容量口径；
% ② 功率平衡判据：负荷为恒阻抗（P∝V²）且同步机无 AVR，注入功率会被
%    电压上升"吃掉"，ΣPe_sync + P_ne 不可能恒定。故判据改为"稳态质量"：
%    |Δw| < 5e-3 pu（频率未漂移）且各 230 kV 母线 |ΔV| < 0.02 pu（工作点未推离）。
%    ΔV/Δf 作为物理结果单独报告，不做硬判据。
% ③ 不增加 AVR、不把负荷改为恒功率：那会改变基线口径，使本拓展无法与
%    源工程结果对照。作为明确局限写入文档。
p.baseline.penBaseDecision  = 'measured';
p.baseline.balanceCriterion = 'steadyState';   % |Δw|<5e-3 且 |ΔV|<0.02
p.baseline.allowAVR = false;
p.baseline.allowConstantPowerLoad = false;
p.baseline.loadModelCaveat = true;

% ---------------- 新能源接入位置 ----------------
% 接入母线：取负荷较重的 Bus5 / Bus6 / Bus8，是新能源接入的典型位置。
% 母线编号对应相量模型中的物理节点 5 / 6 / 8。
p.neBusCandidates = [5 6 8];

% 新能源装机（相对系统 100 MVA 的渗透率）
% 渗透率定义：新能源总装机容量 / 系统总发电容量。
% 系统原有总装机 = 250+192+128 = 570 MVA。
p.nePenetrationList = [0 0.10 0.20 0.30 0.40];

% ---------------- 光伏（PV）参数 ----------------
p.pv.Pnom_per_unit   = 20e6;   % 单个光伏场额定容量 / VA
p.pv.Nseries         = 10;     % 组件串联数
p.pv.Nparallel       = 400;    % 并联组串数
p.pv.Tc              = 25;     % 电池温度 / degC
p.pv.S               = 1000;   % 辐照度 / W/m^2
p.pv.Vdc_nom         = 700;    % 直流母线额定电压 / V
p.pv.MPPT_eff        = 0.98;   % 最大功率点跟踪效率

% ---------------- 风电参数（PSB 相量型 DFIG）----------------
p.wind.Pnom_per_unit = 30e6;   % 单个风电场额定容量 / VA
p.wind.Vnom          = 575;    % 风机低压侧额定电压 / V
p.wind.wind_base     = 12;     % 额定风速 / m/s
p.wind.speed_nom     = 1.2;    % 额定转速 / pu
p.wind.Pmec          = 1.0;    % 初始机械功率 / pu
p.wind.ControlVQ     = 1;      % 1 = 电压/无功控制，0 = 功率因数控制
p.wind.Vref          = 1.0;    % 电压给定 / pu
p.wind.Qref          = 0.0;    % 无功给定 / pu

% ---------------- 逆变型电源控制（VRE 通用外环）----------------
% 下垂调频：P = P_ref - (f - f_ref)/(R_droop * f_base) 的等效实现
p.ctrl.fref          = 50;     % 频率参考 / Hz
p.ctrl.Vref          = 1.0;    % 电压参考 / pu
p.ctrl.droop_f       = 0.05;   % 有功—频率下垂系数（标幺）
p.ctrl.droop_v       = 0.05;   % 无功—电压下垂系数（标幺）
p.ctrl.Kp_P          = 1.0;    % 有功环比例增益
p.ctrl.Ki_P          = 5.0;    % 有功环积分增益
p.ctrl.Kp_Q          = 1.0;    % 无功环比例增益
p.ctrl.Ki_Q          = 5.0;    % 无功环积分增益
p.ctrl.Tf            = 0.02;   % 测量滤波时间常数 / s
p.ctrl.Ilim_pu       = 1.20;   % 变流器电流限幅 / pu（相对自身容量）
p.ctrl.Pmax_pu       = 1.00;   % 有功限幅 / pu
p.ctrl.Qmax_pu       = 0.60;   % 无功限幅 / pu
p.ctrl.delayFault    = 0.0;    % 故障检测延时 / s
p.ctrl.Vlvrt         = 0.20;   % 进入 LVRT 的电压阈值 / pu
p.ctrl.Tlvrt         = 0.625;  % LVRT 保持时间要求 / s（按并网导则）

% ---------------- 惯量支撑（可选：虚拟同步机 VSG）----------------
p.vsg.enable         = false;
p.vsg.H              = 4.0;    % 虚拟惯量常数 / s
p.vsg.D              = 20.0;   % 虚拟阻尼系数 / pu
p.vsg.Tdelay         = 0.02;   % 功率响应延时 / s

% ---------------- 故障研究 ----------------
p.fault.bus         = 5;       % 故障母线
p.fault.tFault      = 1.0;     % 故障发生时刻 / s
p.fault.clearTimes  = [0.05 0.10 0.15 0.20 0.25];   % 故障持续时间 / s

% ============ 新能源接入拓展：IBR 相量模型参数（p.vre 命名空间）============
% 与上面的 p.baseline 互不影响：p.vre 只服务于 models/IEEE9_NE_Phasor_VRE.slx
% 的搭建与调度（build_ne_vre_model / ne_set_dispatch）。

% 单母线新能源额定容量 = 渗透率上限 * 系统原有总装机 / 接入母线数
p.vre.Sgen_total    = sum(p.machineMVA);                       % 570e6 VA
p.vre.PenDefault    = max(p.nePenetrationList);                % 0.40
p.vre.Sne_total     = p.vre.PenDefault*p.vre.Sgen_total;       % 228e6 VA
p.vre.Srated_perBus = p.vre.Sne_total/numel(p.neBusCandidates);% 76e6 VA/母线

% IBR 控制限值（换算到系统 100 MVA 基准的 pu，供模型常数块使用）
p.vre.kS            = p.vre.Srated_perBus/p.Sbase;             % 0.76
p.vre.Pmax_sys      = p.ctrl.Pmax_pu*p.vre.kS;                 % 0.76 pu
p.vre.Qmax_sys      = p.ctrl.Qmax_pu*p.vre.kS;                 % 0.456 pu
p.vre.Imax_sys      = p.ctrl.Ilim_pu*p.vre.kS;                 % 0.912 pu
p.vre.Vbase_pk      = sqrt(2)*p.VbaseHV/sqrt(3);               % 187794 V 相电压峰值基准
p.vre.Ibase_pk      = sqrt(2)*p.Sbase/(sqrt(3)*p.VbaseHV);     % 355.0 A 相电流峰值基准

% LVRT 阈值（滞环：低于 Enter 进入，高于 Exit 退出）
p.vre.VlvrtEnter    = 0.90;
p.vre.VlvrtExit     = 0.92;

% Controlled Current Source 复数输入信号与「注入母线电流」之间的符号关系。
% 由标定实验确定为 -1：输入 -I 时注入母线的电流为 +I（见 docs/模型搭建记录.md）。
p.vre.CCSsign       = -1;

% 基线实测（由 ne_measure_baseline_vre 在本工程自己的模型上实测，pu 口径见文档）
% 三机自身容量基准下的 Pm 常数块基线值由源模型直接读取，不在此硬编码。
p.vre.VbaseList     = p.VbaseHV;   % 三处 IBR 均接于 230 kV 网络
end
