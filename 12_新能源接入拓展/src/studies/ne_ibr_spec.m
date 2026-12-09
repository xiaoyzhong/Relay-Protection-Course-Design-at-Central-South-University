function spec = ne_ibr_spec()
%NE_IBR_SPEC  新能源（逆变型电源, IBR）模型的**参数接口契约**。
%
%   本工程的研究脚本不直接硬编码 VRE 模型的内部结构，而是通过这份契约访问它。
%   建模脚本（src/build/build_ne_vre_model.m，由建模同学负责）只要满足契约，
%   研究脚本无需修改即可运行。
%
%   ================== 契约内容 ==================
%   1) 模型文件名：models/IEEE9_NE_Phasor_VRE.slx
%      在基线模型 IEEE9_NE_Phasor.slx 基础上增加 3 个 IBR 接入点，
%      分别位于 Bus5 / Bus6 / Bus8。
%
%   2) 每个接入点 <bus> ∈ {5,6,8} 必须提供下列**常数块**（Simulink Constant），
%      路径为 <mdl>/NE_IBR<bus>_<Param>，Value 为 ASCII 数值字符串：
%         NE_IBR<bus>_Enable    1 = 投入，0 = 退出（默认 1）
%         NE_IBR<bus>_P_ref     有功给定 / MW       （注入电网为正）
%         NE_IBR<bus>_Q_ref     无功给定 / Mvar     （注入电网为正）
%         NE_IBR<bus>_droop_f   有功—频率下垂系数 R_f（pu）  0 = 下垂退出
%         NE_IBR<bus>_droop_v   无功—电压下垂系数 R_v（pu）  0 = 下垂退出
%         NE_IBR<bus>_Vref      电压参考 / pu
%         NE_IBR<bus>_fref      频率参考 / Hz
%         NE_IBR<bus>_Ilim      电流限幅 / pu（相对该 IBR 自身容量）
%         NE_IBR<bus>_Sbase     该 IBR 自身容量基准 / VA
%         NE_IBR<bus>_LVRT      1 = LVRT 无功优先/不脱网；0 = 低压直接脱网
%         NE_IBR<bus>_Trip      1 = 强制脱网（研究中用于对比"脱网"工况）
%         NE_IBR<bus>_VSG       1 = 投入虚拟同步机惯量支撑；0 = 退出
%         NE_IBR<bus>_Hvsg      虚拟惯量常数 / s
%         NE_IBR<bus>_Dvsg      虚拟阻尼系数 / pu
%
%   3) 每个接入点必须把下列量记录到工作区（To Workspace, SaveFormat=Timeseries）：
%         NE_IBR<bus>_P     IBR 有功出力 / pu（相对 Sbase，或按 Sbase 折算后为 MW）
%         NE_IBR<bus>_Q     IBR 无功出力 / pu
%         NE_IBR<bus>_I     IBR 电流幅值 / pu（用于判定是否触及限流）
%         NE_IBR<bus>_V     IBR 并网点电压幅值 / pu
%      若某信号缺失，研究脚本按 NaN 处理并在结果中记录缺失项，不中断运行。
%
%   4) 模型必须保留基线模型的全部结构（G1/G2/G3、CB_G1、Line_*、Load_Bus*、
%      powergui），否则基线对比与故障/电压量测装配会失败。
%
%   5) 研究脚本会在**内存中**把 Bus5 三相短路块挂到 Line_4_5.RConn 上，
%      并在 6 条 230 kV 母线上挂三相 V-I 量测块（NE_VI_Bus*）。
%      建模脚本不要使用 NE_ 前缀，避免命名冲突。
%
%   ==== 接口状态 ====
%   截至本文件编写时 models/IEEE9_NE_Phasor_VRE.slx **尚不存在**。
%   因此下列 available=false，研究脚本会以**清晰的报错/降级**处理，
%   绝不会把"模型缺失"当成"结果为零"混入 CSV。
%   ==============================================================

spec = struct();
spec.model      = 'IEEE9_NE_Phasor_VRE';
spec.buses      = [5 6 8];
spec.file       = ne_model_file(spec.model);
spec.available  = isfile(spec.file) && bdIsLoadedSafe(spec.model);

% 参数块命名模板（sprintf 模板，%d = 母线号）
spec.parTemplate = struct( ...
    'Enable','NE_IBR%d_Enable', 'Pref','NE_IBR%d_P_ref', 'Qref','NE_IBR%d_Q_ref', ...
    'droopF','NE_IBR%d_droop_f', 'droopV','NE_IBR%d_droop_v', ...
    'Vref','NE_IBR%d_Vref', 'fref','NE_IBR%d_fref', 'Ilim','NE_IBR%d_Ilim', ...
    'Sbase','NE_IBR%d_Sbase', 'LVRT','NE_IBR%d_LVRT', 'Trip','NE_IBR%d_Trip', ...
    'VSG','NE_IBR%d_VSG', 'Hvsg','NE_IBR%d_Hvsg', 'Dvsg','NE_IBR%d_Dvsg');

% 记录变量命名模板
spec.logTemplate = struct( ...
    'P','NE_IBR%d_P', 'Q','NE_IBR%d_Q', 'I','NE_IBR%d_I', 'V','NE_IBR%d_V');
end

function tf = bdIsLoadedSafe(mdl)
try
    tf = bdIsLoaded(mdl);
catch
    tf = false;
end
end
