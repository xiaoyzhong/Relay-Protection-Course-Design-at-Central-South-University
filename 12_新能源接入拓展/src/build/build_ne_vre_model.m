function info = build_ne_vre_model(varargin)
%BUILD_NE_VRE_MODEL  在基线相量模型上搭建「逆变型新能源（IBR/VRE）接入」模型。
%
%   info = BUILD_NE_VRE_MODEL()
%   info = BUILD_NE_VRE_MODEL('SourceModel','IEEE9_NE_Phasor', ...
%                             'TargetModel','IEEE9_NE_Phasor_VRE','Verbose',true)
%
%   产物：models/IEEE9_NE_Phasor_VRE.slx = 基线模型副本 + Bus5/6/8 三处 IBR。
%   基线模型 IEEE9_NE_Phasor.slx 与源工程 03_IEEE9节点深化工程 全程**只读**，
%   函数返回前会复核源模型 checksum（必须仍为 C67C596616F66D2F8E84FA0145DC5F33）。
%
%   参数接口遵循 src/studies/ne_ibr_spec.m 的正式契约：
%   每个接入点 <bus> ∈ {5,6,8} 在**模型顶层**提供 14 个 Constant 参数块
%     NE_IBR<bus>_Enable  _P_ref(MW)  _Q_ref(Mvar)  _droop_f(pu,0=退出)
%     _droop_v(pu,0=退出)  _Vref(pu)  _fref(Hz)  _Ilim(pu 自身容量)
%     _Sbase(VA)  _LVRT(1=无功优先不脱网)  _Trip(1=强制脱网)  _VSG  _Hvsg  _Dvsg
%   并记录（To Workspace / Timeseries）
%     NE_IBR<bus>_P  有功出力 / pu（100 MVA 系统基准）
%     NE_IBR<bus>_Q  无功出力 / pu（100 MVA 系统基准）
%     NE_IBR<bus>_I  电流幅值 / pu（**该 IBR 自身容量基准**，与 _Ilim 同口径）
%     NE_IBR<bus>_V  并网点正序电压幅值 / pu
%   另有辅助记录 NE_IBR<bus>_f（Hz）、NE_IBR<bus>_LVRT（0..1 保持量）、
%   NE_w_G1/2/3、NE_delta_G1/2/3、NE_VG1/2/3。
%
%   ------------------------------------------------------------------
%   建模选择：为什么用「受控电流源」表示逆变型电源
%   ------------------------------------------------------------------
%   1) 本模型 powergui 为 Phasor（相量）仿真：全网在 powergui.frequency=50 Hz
%      单一频率下求解，状态量是基波相量，不存在瞬时波形。
%   2) 跟网型（grid-following）逆变器在基波尺度上就是一个**受控电流源**：
%      外环给出 (P,Q) 指令，内环电流环带宽远高于工频，相量尺度上可等效为
%      「电流指令立即跟踪」。故用受控电流源注入 I = conj(S/V)。
%   3) 实测标定（见 docs/模型搭建记录.md）：
%        - PSB `Controlled Current Source` 在 Phasor 模式**输入必须是复数**
%          （实数输入报 Complex signal mismatch 编译错误）；
%        - 复数输入即「相量电流」，单位 A（峰值）；PSB 相量幅值为**峰值**
%          （230 kV 源实测 Va = 187794 V = sqrt(2)*230e3/sqrt(3)）；
%        - Amplitude/Phase 参数在稳态不参与（仅 Initialize='on' 供潮流初始化）；
%        - 实测 CM(LConn 朝 CCS, RConn 朝母线) 测得的注入电流 = -输入，
%          故统一乘 p.vre.CCSsign = -1 输出给 CCS。
%   4) 三相电流由 3 个单相 Controlled Current Source 星形接地合成——PSB 基本库
%      没有「三相受控电流源」；星形接地与网络（Yg-Yg 变压器、接地负荷）参考一致。
%   5) 参数块与算法全部平铺在**模型顶层**（不做掩码子系统）：契约要求参数块在
%      顶层，平铺可避免掩码子系统端口映射在程序化搭建时的不稳定行为。
%
%   ------------------------------------------------------------------
%   控制结构（每处 IBR 一组顶层块，前缀 IBR<bus>_）
%   ------------------------------------------------------------------
%     f   = 50 * w_filtered      （w 取 G2 平衡机转子转速 pu，相量模式下的系统频率）
%     P   = P_ref - (f-fref)/(R_f*fbase) * kS * EnFS        （一次调频下垂）
%           - Hvsg * dw/dt * kS * EnFS * VSG                （简化虚拟惯量项）
%           限幅 [0, Pmax]，LVRT 期间按 Tlvrt 速率平滑回零
%     Q   = Q_ref - (|V1|-Vref)/R_v * kS                    （Q-V 下垂调压）
%           限幅 [-Qmax, Qmax]
%     I   = conj((P+jQ)/V1) * lim                            （复数运算，pu，峰值口径）
%     电流限幅：先按「无功优先」分配电流预算 |S| <= Imax*|V|，再对 |I| 做硬限幅
%               min(1, Imax/|I|) * I（双重保障，Imax = Ilim * Sbase/Sbase_sys）
%     LVRT：|V1| < Vlvrt_on 进入（滞环退出 Vlvrt_off）；LVRT=1 期间 P 指令置零、
%           无功优先，并以 Tlvrt 速率平滑恢复有功，**不脱网**；
%           LVRT=0 时低于阈值直接脱网（I=0）；Trip=1 强制脱网。
%     使能：NE_IBR<bus>_Enable（单资源）x NE_IBR_En（总投退）
%     调频投退：NE_FreqSupport_En（全局下垂/惯量投退）
%
%   ------------------------------------------------------------------
%   已知局限
%   ------------------------------------------------------------------
%   1) 相量模式单一频率：IBR 的「频率测量」取自 G2 转子转速，不是本地 PLL。
%   2) 相量模式稳态频率恒为 50 Hz，下垂/惯量只提供**暂态**支撑，不产生稳态
%      频率偏差（转子必须保持同步）。
%   3) 未建 AVR：三台机 Vf 为固化常数（基线特性，230 kV 侧电压偏低），不修正。
%   4) I 为工频正序受控电流，不含负序/谐波/直流分量；变流器内部动态（直流电压、
%      锁相环）未建模。脱网用「电流置零」近似，不是真实开关动作。
%   5) P/Q 记录为 100 MVA 系统基准 pu；I 记录为该 IBR 自身容量基准 pu
%      （与 _Ilim 同口径）。注意同步机 G*_m 的 Pe/Peo 是**机组自身容量基准**
%      pu，两者不能直接相加，详见 docs/模型搭建记录.md。
%
%   见 docs/模型搭建记录.md。本文件所有注释只用 ASCII 引号。

ip = inputParser;
addParameter(ip,'SourceModel','IEEE9_NE_Phasor',@(x)ischar(x)||isstring(x));
addParameter(ip,'TargetModel','IEEE9_NE_Phasor_VRE',@(x)ischar(x)||isstring(x));
addParameter(ip,'Verbose',true,@(x)islogical(x)||ismember(x,[0 1]));
addParameter(ip,'SetStopTime',true,@(x)islogical(x)||ismember(x,[0 1]));
parse(ip,varargin{:});
srcMdl = char(ip.Results.SourceModel);
tgtMdl = char(ip.Results.TargetModel);
verb   = logical(ip.Results.Verbose);

p = ne_parameters();
srcFile = ne_model_file(srcMdl);
tgtFile = ne_model_file(tgtMdl);

% ---------------- 0) 只读校验 ----------------
assert(isfile(srcFile),'基线模型不存在：%s',srcFile);
md5Before = Simulink.getFileChecksum(srcFile);
srcProjFile = fullfile(ne_source_root(),'models', ...
    'IEEE9_SynchronousGridConnection_Phasor.slx');
REF_MD5 = 'C67C596616F66D2F8E84FA0145DC5F33';
if isfile(srcProjFile)
    got = Simulink.getFileChecksum(srcProjFile);
    assert(strcmpi(got,REF_MD5), ...
        '源工程模型 checksum 已变化（%s），已中止。', got);
end

% ---------------- 1) 复制基线 -> 目标 ----------------
if bdIsLoaded(tgtMdl), close_system(tgtMdl,0); end
if isfile(tgtFile), delete(tgtFile); end
if bdIsLoaded(srcMdl), close_system(srcMdl,0); end   % 只卸载，不保存
copyfile(srcFile,tgtFile);

load_system(srcMdl);
PmBase = zeros(1,3);
for g=1:3
    PmBase(g) = str2double(get_param([srcMdl sprintf('/G%d_Pm',g)],'Value'));
end
close_system(srcMdl,0);

% ---------------- 2) 打开目标并搭建 ----------------
load_system(tgtFile);
mdl = tgtMdl;

% ---- 2.1 顶层全局开关（契约之外的辅助开关，不重名）----
ab(mdl,'simulink/Sources/Constant','NE_IBR_En','Value','1', ...
    'Position',P(60,1700,70,30));
ab(mdl,'simulink/Sources/Constant','NE_FreqSupport_En','Value','1', ...
    'Position',P(60,1760,80,30));
for g=1:3
    ab(mdl,'simulink/Sources/Constant',sprintf('NE_DISP_PmBase_G%d',g), ...
        'Value',num2str(PmBase(g),'%.10g'),'Position',P(60,1820+(g-1)*32,90,26));
end

% ---- 2.2 三台机转速 / 角度 / 机端电压取样 ----
for g=1:3
    ab(mdl,'simulink/Signal Routing/Bus Selector',sprintf('NE_WSEL_G%d',g), ...
        'OutputSignals','Mechanical.Rotor speed  wm  (pu)', ...
        'Position',P(900,1600+(g-1)*60,70,40));
    ab(mdl,'simulink/Sinks/To Workspace',sprintf('NE_w_G%d',g), ...
        'VariableName',sprintf('NE_w_G%d',g),'SaveFormat','Timeseries', ...
        'Position',P(1000,1600+(g-1)*60,120,30));
    lk(mdl,sprintf('G%d',g),1,sprintf('NE_WSEL_G%d',g),1);
    lk(mdl,sprintf('NE_WSEL_G%d',g),1,sprintf('NE_w_G%d',g),1);

    ab(mdl,'simulink/Signal Routing/Bus Selector',sprintf('NE_ASEL_G%d',g), ...
        'OutputSignals','Load angle   delta  (deg)', ...
        'Position',P(900,1790+(g-1)*60,70,40));
    ab(mdl,'simulink/Sinks/To Workspace',sprintf('NE_delta_G%d',g), ...
        'VariableName',sprintf('NE_delta_G%d',g),'SaveFormat','Timeseries', ...
        'Position',P(1000,1790+(g-1)*60,120,30));
    lk(mdl,sprintf('G%d',g),1,sprintf('NE_ASEL_G%d',g),1);
    lk(mdl,sprintf('NE_ASEL_G%d',g),1,sprintf('NE_delta_G%d',g),1);

    ab(mdl,'simulink/Math Operations/Abs',sprintf('NE_VGabs_G%d',g), ...
        'Position',P(760,1600+(g-1)*60,40,40));
    ab(mdl,'simulink/Sinks/To Workspace',sprintf('NE_VG%d',g), ...
        'VariableName',sprintf('NE_VG%d',g),'SaveFormat','Timeseries', ...
        'Position',P(810,1600+(g-1)*60,110,30));
    lk(mdl,sprintf('G%d_VI',g),1,sprintf('NE_VGabs_G%d',g),1);
    lk(mdl,sprintf('NE_VGabs_G%d',g),1,sprintf('NE_VG%d',g),1);
end

% ---- 2.3 三处 IBR ----
buses = p.neBusCandidates(:)';
VnomPuLF = [0.9382 0.9406 0.9616];   % 基线动态稳态正序电压（本工程实测），仅作记忆/滤波初值
for i=1:numel(buses)
    b = buses(i);
    C = vre_cfg(p,b,VnomPuLF(i));
    y0 = 2100 + (i-1)*1150;
    build_one_ibr(mdl,p,b,C,y0);
end

% ---- 2.4 调度守恒补偿（IBR 增发多少、同步机就减发多少）----
build_dispatch_compensation(mdl,p);

% ---- 2.5 仿真设置 ----
if ip.Results.SetStopTime
    set_param(mdl,'SolverType','Variable-step','Solver','ode23tb', ...
        'MaxStep',num2str(p.Ts),'StopTime',num2str(p.tEnd));
end
save_system(mdl);

% ---------------- 3) 只读校验：源模型指纹必须不变 ----------------
md5After = Simulink.getFileChecksum(srcFile);
if ~strcmp(md5Before,md5After)
    error('build_ne_vre_model:sourceChanged', ...
        '基线模型在搭建过程中被改动，已中止。before=%s after=%s', ...
        md5Before, md5After);
end
if isfile(srcProjFile)
    got2 = Simulink.getFileChecksum(srcProjFile);
    assert(strcmpi(got2,REF_MD5), ...
        '源工程模型 checksum 在搭建后发生变化（%s），已中止。', got2);
end

blkTotal = numel(find_system(mdl,'SearchDepth',1,'Type','Block'));
info = struct();
info.sourceModel = srcMdl;
info.sourceFile  = srcFile;
info.sourceChecksum = md5Before;
info.sourceProjectChecksum = REF_MD5;
info.targetModel = tgtMdl;
info.targetFile  = tgtFile;
info.targetChecksum = Simulink.getFileChecksum(tgtFile);
info.topLevelBlocks = blkTotal;
info.ibrBuses = buses;

if verb
    fprintf('VRE 模型已生成（基线模型只读，checksum 未变）：\n');
    fprintf('  基线: %s\n        %s\n', srcFile, md5Before);
    fprintf('  目标: %s\n        %s\n', tgtFile, info.targetChecksum);
    fprintf('  顶层模块数 = %d（基线 56 + 新增 %d）\n', blkTotal, blkTotal-56);
    fprintf('  IBR 接入母线: %s\n', mat2str(buses));
    fprintf('  参数: Sbase/母线=%.4g VA  Ilim=%.3g(自身pu)  Vbase_pk=%.6g V\n', ...
        p.vre.Srated_perBus, p.ctrl.Ilim_pu, p.vre.Vbase_pk);
end
end
% ======================================================================
% ============================ 局部函数 ================================
% ======================================================================
function pos = P(x,y,w,h)
pos = [x y x+w y+h];
end
function ab(sys,lib,name,varargin)
add_block(lib,[sys '/' name],varargin{:});
end
function lk(sys,a,ap,b,bp)
% 连接 sys 内两个模块的信号端口（源 Outport，目标 Inport）。
% 说明 1：掩码/子系统内部的端口句柄不适用于 add_line，统一用相对路径名。
% 说明 2：程序化密集搭建时 Simulink 偶发把新建输入端口误判为「已被连接」
%         （LineHandles 指向无效的陈旧 line 句柄），导致 add_line 报
%         「目标端口被多个信号驱动」。本工程每个输入端口只连一次，连接前先
%         清掉该端口上的陈旧线即可，属安全操作。
lh = get_param([sys '/' b],'LineHandles');
if numel(lh.Inport) >= bp && lh.Inport(bp) > 0
    try
        delete_line(lh.Inport(bp));
    catch
    end
end
add_line(sys,sprintf('%s/%d',a,ap),sprintf('%s/%d',b,bp),'autorouting','on');
end
% ----------------------------------------------------------------------
function C = vre_cfg(p,b,VnomPu)
% 单个 IBR 的配置（控制量统一用系统 100 MVA 基准的 pu）
C = struct();
C.bus      = b;
C.Vref     = p.ctrl.Vref;
C.fref     = p.ctrl.fref;
C.Rd       = p.ctrl.droop_f;
C.Rdv      = p.ctrl.droop_v;
C.Tfilt    = p.ctrl.Tf;
C.Ilim     = p.ctrl.Ilim_pu;
C.PmaxPu   = p.ctrl.Pmax_pu;
C.QmaxPu   = p.ctrl.Qmax_pu;
C.Sbase    = p.vre.Srated_perBus;
C.Von      = p.vre.VlvrtEnter;
C.Voff     = p.vre.VlvrtExit;
C.Tlvrt    = p.ctrl.Tlvrt;
C.kS       = C.Sbase/p.Sbase;            % 自身容量 / 系统容量
C.Vbase_pk = p.vre.Vbase_pk;
C.Ibase_pk = p.vre.Ibase_pk;
C.kP       = C.kS/C.Rd;                  % dP/dw 增益（pu per pu）
C.kQ       = C.kS/C.Rdv;                 % dQ/dV 增益
C.VnomPu   = VnomPu;
C.VnomPk   = VnomPu*p.vre.Vbase_pk;
C.Td       = C.Tfilt;                    % 虚拟惯量用「脏微分」滤波时间常数
C.sign     = p.vre.CCSsign;
end
% ----------------------------------------------------------------------
function build_one_ibr(mdl,p,b,C,y0)
% 一处 IBR：14 个顶层参数常数块 + 3 电压表 + 3 受控电流源 + 3 电流表
% + 1 接地 + 平铺控制算法（前缀 IBR<bus>_）
lab = {'a','b','c'};
tag = sprintf('IBR%d_',b);
anchor = sprintf('Load_Bus%d',b);
pa = get_param([mdl '/' anchor],'PortHandles');

% ---- 契约参数块（顶层，ASCII 数值字符串）----
pars = {
 'Enable',   '1',                'IBR enable 1/0'
 'P_ref',    '0',                'P ref / MW'
 'Q_ref',    '0',                'Q ref / Mvar'
 'droop_f',  '0',                'P-f droop R (pu), 0 = off'
 'droop_v',  '0',                'Q-V droop R (pu), 0 = off'
 'Vref',     num2str(C.Vref)     'V ref / pu'
 'fref',     num2str(C.fref)     'f ref / Hz'
 'Ilim',     num2str(C.Ilim)     'current limit / own pu'
 'Sbase',    num2str(C.Sbase,'%.10g')  'own rating / VA'
 'LVRT',     '1',                '1 = LVRT reactive priority, 0 = trip'
 'Trip',     '0',                '1 = forced trip'
 'VSG',      '0',                '1 = virtual inertia support'
 'Hvsg',     num2str(p.vsg.H)    'virtual inertia H / s'
 'Dvsg',     num2str(p.vsg.D)    'virtual damping D / pu'
};
for k=1:size(pars,1)
    blk = sprintf('NE_IBR%d_%s',b,pars{k,1});
    ab(mdl,'simulink/Sources/Constant',blk,'Value',pars{k,2}, ...
        'Position',P(60, y0 + (k-1)*32, 90, 26));
end

% ---- 物理部分 ----
ab(mdl,'powerlib/Elements/Ground',sprintf('IBR%d_GND',b), ...
    'Position',P(360,y0+330,40,40));
pg = get_param([mdl sprintf('/IBR%d_GND',b)],'PortHandles');
for k=1:3
    ab(mdl,'powerlib/Measurements/Voltage Measurement',sprintf('IBR%d_VM_%s',b,lab{k}), ...
        'OutputType','Complex','Position',P(140,y0+(k-1)*70,40,30));
    pv = get_param([mdl sprintf('/IBR%d_VM_%s',b,lab{k})],'PortHandles');
    add_line(mdl,pv.LConn(1),pa.LConn(k),'autorouting','on');
    add_line(mdl,pv.LConn(2),pg.LConn(1),'autorouting','on');

    ab(mdl,'powerlib/Electrical Sources/Controlled Current Source', ...
        sprintf('IBR%d_CCS_%s',b,lab{k}), ...
        'Initialize','off','Source_Type','AC','Amplitude','0','Phase','0', ...
        'Frequency',num2str(p.fbase),'Measurements','None', ...
        'Position',P(520,y0+(k-1)*70,70,40));
    pc = get_param([mdl sprintf('/IBR%d_CCS_%s',b,lab{k})],'PortHandles');

    ab(mdl,'powerlib/Measurements/Current Measurement', ...
        sprintf('IBR%d_CM_%s',b,lab{k}),'Position',P(420,y0+(k-1)*70,40,30));
    pm = get_param([mdl sprintf('/IBR%d_CM_%s',b,lab{k})],'PortHandles');
    add_line(mdl,pc.LConn(1),pm.LConn(1),'autorouting','on');
    add_line(mdl,pm.RConn(1),pa.LConn(k),'autorouting','on');
    add_line(mdl,pc.RConn(1),pg.LConn(1),'autorouting','on');
end

% ---- 平铺控制算法 ----
build_ctrl_flat(mdl,p,b,C,tag,y0+120);
end
% ----------------------------------------------------------------------
function build_ctrl_flat(mdl,p,b,C,tag,y0)
% 一处 IBR 的控制算法：全部平铺在模型顶层，块名前缀 tag（= IBR<bus>_）。
% 参数来自顶层契约常数块 NE_IBR<bus>_*，由本函数的最后一段统一连线。
n   = @(s) [tag s];
x0  = 760;                      % 控制区起始 x（物理部分在 x<700）
R   = @(i) y0 + (i-1)*48;       % 第 i 行 y
abv = @(lib,nm,varargin) ab(mdl,lib,[tag nm],varargin{:});
lkv = @(a,ap,bb,bp) lk(mdl,[tag a],ap,[tag bb],bp);
lkx = @(a,ap,bb,bp) lk(mdl,a,ap,[tag bb],bp);        % 源在 tag 之外
vpk = sprintf('1/%.10g',C.Vbase_pk);

%% ---- 内部常数 ----
abv('simulink/Sources/Constant','kA',   'Value','-0.5+0.8660254i',  'Position',P(x0,R(1),80,30));
abv('simulink/Sources/Constant','kA2',  'Value','-0.5-0.8660254i',  'Position',P(x0,R(2),80,30));
abv('simulink/Sources/Constant','kOne', 'Value','1',                'Position',P(x0,R(3),40,30));
abv('simulink/Sources/Constant','kZero','Value','0',                'Position',P(x0,R(4),40,30));
abv('simulink/Sources/Constant','kEps', 'Value','1e-6',             'Position',P(x0,R(5),50,30));
abv('simulink/Sources/Constant','kPmaxPu','Value',num2str(C.PmaxPu),'Position',P(x0,R(6),60,30));
abv('simulink/Sources/Constant','kQmaxPu','Value',num2str(C.QmaxPu),'Position',P(x0,R(7),60,30));

%% ---- 参数换算 ----
abv('simulink/Math Operations/Gain','gPref','Gain','0.01','Position',P(x0+90,R(1),50,30));
abv('simulink/Math Operations/Gain','gQref','Gain','0.01','Position',P(x0+90,R(2),50,30));
abv('simulink/Math Operations/Gain','gS',   'Gain','1e-8','Position',P(x0+90,R(3),50,30));
abv('simulink/Math Operations/Product','prImax','Inputs','2','Position',P(x0+170,R(1),50,36));
abv('simulink/Math Operations/Product','prPmax','Inputs','2','Position',P(x0+170,R(3),50,36));
abv('simulink/Math Operations/Product','prQmax','Inputs','2','Position',P(x0+170,R(5),50,36));
lkx(sprintf('NE_IBR%d_Ilim',b),1,'prImax',1);   lkv('gS',1,'prImax',2);
lkv('kPmaxPu',1,'prPmax',1);                    lkv('gS',1,'prPmax',2);
lkv('kQmaxPu',1,'prQmax',1);                    lkv('gS',1,'prQmax',2);

%% ---- 电压记忆 + 正序电压 ----
Vnom_c = C.VnomPk*(cos(1e-3)+1i*sin(1e-3));
lab3   = {'a','b','c'};
icV    = {Vnom_c, Vnom_c*(-0.5-0.8660254i), Vnom_c*(-0.5+0.8660254i)};
for k=1:3
    abv('simulink/Discrete/Memory',['mem_' lab3{k}], ...
        'InitialCondition',sprintf('%.10g%+.10gi',real(icV{k}),imag(icV{k})), ...
        'Position',P(x0+240,R(k),44,30));
    lkx(sprintf('IBR%d_VM_%s',b,lab3{k}),1,['mem_' lab3{k}],1);
end
abv('simulink/Math Operations/Product','pr_aVb','Inputs','2','Position',P(x0+310,R(1),50,36));
abv('simulink/Math Operations/Product','pr_a2Vc','Inputs','2','Position',P(x0+310,R(2),50,36));
abv('simulink/Math Operations/Sum','sum_V1','Inputs','+++','Position',P(x0+380,R(1),40,84));
abv('simulink/Math Operations/Gain','g_V1_3','Gain','1/3','Position',P(x0+440,R(1),50,36));
abv('simulink/Math Operations/Math Function','mf_mag2','Operator','magnitude^2','Position',P(x0+510,R(1),60,36));
abv('simulink/Math Operations/Math Function','mf_absV','Operator','sqrt','Position',P(x0+590,R(1),60,36));
abv('simulink/Math Operations/Gain','g_Vpu','Gain',vpk,'Position',P(x0+510,R(2),90,36));
abv('simulink/Math Operations/Gain','g_Vpmag','Gain',vpk,'Position',P(x0+670,R(1),90,36));
abv('simulink/Math Operations/Math Function','mf_Vpu2','Operator','magnitude^2','Position',P(x0+620,R(2),60,36));
abv('simulink/Discontinuities/Saturation','sat_V2','LowerLimit','1e-6','UpperLimit','inf','Position',P(x0+690,R(2),50,36));
lkv('mem_b',1,'pr_aVb',1);   lkv('kA',1,'pr_aVb',2);
lkv('mem_c',1,'pr_a2Vc',1);  lkv('kA2',1,'pr_a2Vc',2);
lkv('mem_a',1,'sum_V1',1);   lkv('pr_aVb',1,'sum_V1',2);  lkv('pr_a2Vc',1,'sum_V1',3);
lkv('sum_V1',1,'g_V1_3',1);
lkv('g_V1_3',1,'mf_mag2',1); lkv('mf_mag2',1,'mf_absV',1);
lkv('g_V1_3',1,'g_Vpu',1);   lkv('mf_absV',1,'g_Vpmag',1);
lkv('g_Vpu',1,'mf_Vpu2',1);  lkv('mf_Vpu2',1,'sat_V2',1);

%% ---- 一阶测量滤波（积分器实现；输出为状态，无直接馈通）----
abv('simulink/Math Operations/Sum','sum_Vf','Inputs','+-','Position',P(x0+240,R(4),40,36));
abv('simulink/Math Operations/Gain','gVf_k','Gain',num2str(1/C.Tfilt),'Position',P(x0+160,R(5),60,30));
abv('simulink/Continuous/Integrator','int_Vf','InitialCondition',num2str(C.VnomPu),'Position',P(x0+160,R(4),40,36));
abv('simulink/Math Operations/Sum','sum_wf','Inputs','+-','Position',P(x0+240,R(6),40,36));
abv('simulink/Math Operations/Gain','gwf_k','Gain',num2str(1/C.Tfilt),'Position',P(x0+160,R(7),60,30));
abv('simulink/Continuous/Integrator','int_wf','InitialCondition','1','Position',P(x0+160,R(6),40,36));
abv('simulink/Math Operations/Gain','g_fHz','Gain',num2str(p.fbase),'Position',P(x0+310,R(6),60,36));
lkv('g_Vpmag',1,'sum_Vf',1); lkv('int_Vf',1,'sum_Vf',2);
lkv('sum_Vf',1,'gVf_k',1);   lkv('gVf_k',1,'int_Vf',1);
lkx('NE_WSEL_G2',1,'sum_wf',1);
lkv('int_wf',1,'sum_wf',2);
lkv('sum_wf',1,'gwf_k',1);   lkv('gwf_k',1,'int_wf',1);
lkv('int_wf',1,'g_fHz',1);

%% ---- 有功外环：下垂 + 简化 VSG（惯量 + 阻尼）----
abv('simulink/Math Operations/Sum','sum_df','Inputs','+-','Position',P(x0+390,R(6),40,36));
abv('simulink/Math Operations/Gain','g_Pd','Gain',num2str(-C.kS/p.fbase),'Position',P(x0+440,R(6),70,36));
abv('simulink/Math Operations/MinMax','mm_RfSafe','Function','max','Inputs','2','Position',P(x0+530,R(6),50,36));
abv('simulink/Logic and Bit Operations/Relational Operator','rel_RfOn','Operator','>','Position',P(x0+530,R(7),50,30));
abv('simulink/Math Operations/Product','pr_Pd_on','Inputs','*/','Position',P(x0+600,R(6),50,36));
abv('simulink/Math Operations/Product','pr_PdMask','Inputs','2','Position',P(x0+670,R(6),50,36));
abv('simulink/Math Operations/Product','pr_PdFS','Inputs','2','Position',P(x0+740,R(6),50,36));
lkx(sprintf('NE_IBR%d_fref',b),1,'sum_df',2);
lkv('g_fHz',1,'sum_df',1);
lkv('sum_df',1,'g_Pd',1);
lkv('mm_RfSafe',1,'pr_Pd_on',2); lkv('g_Pd',1,'pr_Pd_on',1);
lkv('pr_Pd_on',1,'pr_PdMask',1); lkv('rel_RfOn',1,'pr_PdMask',2);
lkv('pr_PdMask',1,'pr_PdFS',1);  lkx('NE_FreqSupport_En',1,'pr_PdFS',2);
% 惯量项 -Hvsg*dw/dt*kS*EnFS*VSG
abv('simulink/Math Operations/Sum','sum_dd','Inputs','+-','Position',P(x0+390,R(8),40,36));
abv('simulink/Math Operations/Gain','g_dd','Gain',num2str(1/C.Td),'Position',P(x0+440,R(8),60,36));
abv('simulink/Continuous/Integrator','int_dd','InitialCondition','1','Position',P(x0+510,R(8),40,36));
abv('simulink/Math Operations/Product','pr_vsgH','Inputs','2','Position',P(x0+570,R(8),50,36));
abv('simulink/Math Operations/Gain','g_vsgK','Gain',num2str(-C.kS),'Position',P(x0+640,R(8),60,36));
abv('simulink/Math Operations/Product','pr_vsgFS','Inputs','2','Position',P(x0+720,R(8),50,36));
abv('simulink/Logic and Bit Operations/Relational Operator','rel_vsgOn','Operator','>','Position',P(x0+720,R(9),50,30));
abv('simulink/Math Operations/Product','pr_vsgMask','Inputs','2','Position',P(x0+790,R(8),50,36));
lkv('int_wf',1,'sum_dd',1);   lkv('int_dd',1,'sum_dd',2);
lkv('sum_dd',1,'g_dd',1);     lkv('g_dd',1,'int_dd',1);
lkv('g_dd',1,'pr_vsgH',1);    lkx(sprintf('NE_IBR%d_Hvsg',b),1,'pr_vsgH',2);
lkv('pr_vsgH',1,'g_vsgK',1);
lkv('g_vsgK',1,'pr_vsgFS',1); lkx('NE_FreqSupport_En',1,'pr_vsgFS',2);
lkv('pr_vsgFS',1,'pr_vsgMask',1); lkv('rel_vsgOn',1,'pr_vsgMask',2);
% VSG 阻尼项 -Dvsg*dw*kS*EnFS*VSG（在下垂基础上叠加）
abv('simulink/Math Operations/Product','pr_Dvsg','Inputs','2','Position',P(x0+860,R(8),50,36));
abv('simulink/Math Operations/Product','pr_DvsgFS','Inputs','2','Position',P(x0+930,R(8),50,36));
abv('simulink/Math Operations/Product','pr_DvsgMask','Inputs','2','Position',P(x0+1000,R(8),50,36));
lkv('g_Pd',1,'pr_Dvsg',1);    lkx(sprintf('NE_IBR%d_Dvsg',b),1,'pr_Dvsg',2);
lkv('pr_Dvsg',1,'pr_DvsgFS',1); lkx('NE_FreqSupport_En',1,'pr_DvsgFS',2);
lkv('pr_DvsgFS',1,'pr_DvsgMask',1); lkv('rel_vsgOn',1,'pr_DvsgMask',2);

%% ---- 有功合成与限幅 ----
abv('simulink/Math Operations/Sum','sum_Praw','Inputs','++++','Position',P(x0+1110,R(6),40,84));
abv('simulink/Math Operations/MinMax','mm_Pmax','Function','min','Inputs','2','Position',P(x0+1160,R(6),50,36));
abv('simulink/Math Operations/MinMax','mm_P0','Function','max','Inputs','2','Position',P(x0+1220,R(6),50,36));
lkv('gPref',1,'sum_Praw',1); lkv('pr_PdFS',1,'sum_Praw',2);
lkv('pr_vsgMask',1,'sum_Praw',3); lkv('pr_DvsgMask',1,'sum_Praw',4);
lkv('sum_Praw',1,'mm_Pmax',1); lkv('prPmax',1,'mm_Pmax',2);
lkv('mm_Pmax',1,'mm_P0',1);    lkv('kZero',1,'mm_P0',2);

%% ---- 无功外环 ----
abv('simulink/Math Operations/Sum','sum_dV','Inputs','+-','Position',P(x0+390,R(10),40,36));
abv('simulink/Math Operations/Gain','g_Qd','Gain',num2str(-C.kS),'Position',P(x0+440,R(10),60,36));
abv('simulink/Math Operations/MinMax','mm_RvSafe','Function','max','Inputs','2','Position',P(x0+510,R(10),50,36));
abv('simulink/Logic and Bit Operations/Relational Operator','rel_RvOn','Operator','>','Position',P(x0+510,R(11),50,30));
abv('simulink/Math Operations/Product','pr_Qd_on','Inputs','*/','Position',P(x0+570,R(10),50,36));
abv('simulink/Math Operations/Product','pr_QdMask','Inputs','2','Position',P(x0+630,R(10),50,36));
abv('simulink/Math Operations/Sum','sum_Qraw','Inputs','+-','Position',P(x0+690,R(10),40,36));
abv('simulink/Math Operations/MinMax','mm_Qmax','Function','min','Inputs','2','Position',P(x0+740,R(10),50,36));
abv('simulink/Math Operations/Gain','g_negQmax','Gain','-1','Position',P(x0+740,R(11),50,30));
abv('simulink/Math Operations/MinMax','mm_Qmin','Function','max','Inputs','2','Position',P(x0+800,R(10),50,36));
lkx(sprintf('NE_IBR%d_Vref',b),1,'sum_dV',2);
lkv('int_Vf',1,'sum_dV',1);  lkv('sum_dV',1,'g_Qd',1);
lkv('mm_RvSafe',1,'pr_Qd_on',2); lkv('g_Qd',1,'pr_Qd_on',1);
lkv('pr_Qd_on',1,'pr_QdMask',1); lkv('rel_RvOn',1,'pr_QdMask',2);
lkv('gQref',1,'sum_Qraw',1);  lkv('pr_QdMask',1,'sum_Qraw',2);
lkv('sum_Qraw',1,'mm_Qmax',1); lkv('prQmax',1,'mm_Qmax',2);
lkv('prQmax',1,'g_negQmax',1);
lkv('mm_Qmax',1,'mm_Qmin',1); lkv('g_negQmax',1,'mm_Qmin',2);

%% ---- LVRT 与脱网 ----
abv('simulink/Discontinuities/Relay','relay_V', ...
    'OnSwitchValue',num2str(C.Voff),'OffSwitchValue',num2str(C.Von), ...
    'OnOutputValue','1','OffOutputValue','0','Position',P(x0+390,R(12),50,36));
abv('simulink/Math Operations/Sum','lowV','Inputs','+-','Position',P(x0+450,R(12),40,36));
abv('simulink/Math Operations/Sum','gNoLVRT','Inputs','+-','Position',P(x0+450,R(13),40,30));
abv('simulink/Math Operations/Product','pr_lowVtrip','Inputs','2','Position',P(x0+500,R(12),50,36));
abv('simulink/Math Operations/MinMax','mm_trip','Function','max','Inputs','2','Position',P(x0+560,R(12),50,36));
abv('simulink/Math Operations/Sum','gate','Inputs','+-','Position',P(x0+620,R(12),40,36));
abv('simulink/Discontinuities/Rate Limiter','ratelim', ...
    'RisingSlewLimit','1e6','FallingSlewLimit',num2str(-1/C.Tlvrt), ...
    'InitialCondition','0','Position',P(x0+500,R(13),60,36));
abv('simulink/Math Operations/Sum','Pg','Inputs','+-','Position',P(x0+570,R(13),40,36));
abv('simulink/Math Operations/Product','pr_Pgate','Inputs','2','Position',P(x0+620,R(13),50,36));
lkv('int_Vf',1,'relay_V',1);
lkv('kOne',1,'lowV',1);      lkv('relay_V',1,'lowV',2);
lkv('kOne',1,'gNoLVRT',1);   lkx(sprintf('NE_IBR%d_LVRT',b),1,'gNoLVRT',2);
lkv('lowV',1,'pr_lowVtrip',1); lkv('gNoLVRT',1,'pr_lowVtrip',2);
lkv('pr_lowVtrip',1,'mm_trip',1); lkx(sprintf('NE_IBR%d_Trip',b),1,'mm_trip',2);
lkv('kOne',1,'gate',1);      lkv('mm_trip',1,'gate',2);
lkv('lowV',1,'ratelim',1);
lkv('kOne',1,'Pg',1);        lkv('ratelim',1,'Pg',2);
lkv('mm_P0',1,'pr_Pgate',1); lkv('Pg',1,'pr_Pgate',2);

%% ---- 无功优先电流预算 ----
abv('simulink/Math Operations/Abs','abs_Q','Position',P(x0+860,R(10),40,30));
abv('simulink/Math Operations/Product','pr_ImaxV','Inputs','2','Position',P(x0+860,R(12),50,36));
abv('simulink/Math Operations/MinMax','mm_Qg','Function','min','Inputs','2','Position',P(x0+920,R(10),50,36));
abv('simulink/Math Operations/Sign','sgn_Q','Position',P(x0+920,R(9),40,30));
abv('simulink/Math Operations/Product','pr_Qfin','Inputs','2','Position',P(x0+980,R(10),50,36));
abv('simulink/Math Operations/Math Function','mf_Q2','Operator','square','Position',P(x0+920,R(12),60,36));
abv('simulink/Math Operations/Math Function','mf_bud2','Operator','square','Position',P(x0+920,R(13),60,36));
abv('simulink/Math Operations/Sum','sum_Pav','Inputs','+-','Position',P(x0+990,R(12),40,60));
abv('simulink/Discontinuities/Saturation','sat_Pav','LowerLimit','0','UpperLimit','inf','Position',P(x0+1040,R(12),50,36));
abv('simulink/Math Operations/Math Function','mf_Pavail','Operator','sqrt','Position',P(x0+1100,R(12),60,36));
abv('simulink/Math Operations/Abs','abs_P','Position',P(x0+860,R(13),40,30));
abv('simulink/Math Operations/MinMax','mm_Pg','Function','min','Inputs','2','Position',P(x0+980,R(13),50,36));
abv('simulink/Math Operations/Sign','sgn_P','Position',P(x0+990,R(14),40,30));
abv('simulink/Math Operations/Product','pr_Pfin','Inputs','2','Position',P(x0+1040,R(13),50,36));
lkv('mm_Qmin',1,'abs_Q',1);
lkv('prImax',1,'pr_ImaxV',1); lkv('int_Vf',1,'pr_ImaxV',2);
lkv('abs_Q',1,'mm_Qg',1);     lkv('pr_ImaxV',1,'mm_Qg',2);
lkv('mm_Qmin',1,'sgn_Q',1);
lkv('sgn_Q',1,'pr_Qfin',1);   lkv('mm_Qg',1,'pr_Qfin',2);
lkv('pr_Qfin',1,'mf_Q2',1);
lkv('pr_ImaxV',1,'mf_bud2',1);
lkv('mf_bud2',1,'sum_Pav',1); lkv('mf_Q2',1,'sum_Pav',2);
lkv('sum_Pav',1,'sat_Pav',1); lkv('sat_Pav',1,'mf_Pavail',1);
lkv('pr_Pgate',1,'abs_P',1);
lkv('abs_P',1,'mm_Pg',1);     lkv('mf_Pavail',1,'mm_Pg',2);
lkv('pr_Pgate',1,'sgn_P',1);
lkv('sgn_P',1,'pr_Pfin',1);   lkv('mm_Pg',1,'pr_Pfin',2);

%% ---- 电流相量 I = conj(S/V) = (P - jQ)*V/|V|^2 ----
abv('simulink/Math Operations/Gain','g_negQ','Gain','-1','Position',P(x0+980,R(9),50,30));
abv('simulink/Math Operations/Real-Imag to Complex','r2c_S','Input','Real and imag','Position',P(x0+1100,R(10),70,56));
abv('simulink/Math Operations/Product','pr_SV','Inputs','2','Position',P(x0+1180,R(10),50,36));
abv('simulink/Math Operations/Product','dv_I','Inputs','*/','Position',P(x0+1240,R(10),50,36));
abv('simulink/Math Operations/Abs','mf_Iabs','Position',P(x0+1240,R(9),40,30));
abv('simulink/Math Operations/MinMax','mm_IabsSafe','Function','max','Inputs','2','Position',P(x0+1240,R(8),50,30));
lkv('mf_Iabs',1,'mm_IabsSafe',1); lkv('kEps',1,'mm_IabsSafe',2);
abv('simulink/Math Operations/Product','dv_k','Inputs','*/','Position',P(x0+1300,R(9),50,36));
abv('simulink/Math Operations/MinMax','mm_k','Function','min','Inputs','2','Position',P(x0+1360,R(9),50,36));
abv('simulink/Math Operations/Product','pr_Icl','Inputs','2','Position',P(x0+1420,R(10),50,36));
lkv('pr_Qfin',1,'g_negQ',1);
lkv('pr_Pfin',1,'r2c_S',1);   lkv('g_negQ',1,'r2c_S',2);
lkv('r2c_S',1,'pr_SV',1);     lkv('g_Vpu',1,'pr_SV',2);
lkv('pr_SV',1,'dv_I',1);      lkv('sat_V2',1,'dv_I',2);
lkv('dv_I',1,'mf_Iabs',1);
lkv('prImax',1,'dv_k',1);     lkv('mm_IabsSafe',1,'dv_k',2);
lkv('kOne',1,'mm_k',1);       lkv('dv_k',1,'mm_k',2);
lkv('dv_I',1,'pr_Icl',1);     lkv('mm_k',1,'pr_Icl',2);

%% ---- 使能 + 脱网门 + 符号 + 三相旋转 ----
abv('simulink/Math Operations/Product','pr_EnTot','Inputs','2','Position',P(x0+1360,R(12),50,36));
abv('simulink/Math Operations/Product','pr_Ien','Inputs','2','Position',P(x0+1420,R(12),50,36));
abv('simulink/Math Operations/Product','pr_Igate','Inputs','2','Position',P(x0+1480,R(12),50,36));
abv('simulink/Math Operations/Gain','g_sign','Gain',num2str(C.sign*C.Ibase_pk),'Position',P(x0+1540,R(12),50,36));
abv('simulink/Math Operations/Product','pr_Ib','Inputs','2','Position',P(x0+1600,R(13),50,36));
abv('simulink/Math Operations/Product','pr_Ic','Inputs','2','Position',P(x0+1600,R(14),50,36));
lkx(sprintf('NE_IBR%d_Enable',b),1,'pr_EnTot',1); lkx('NE_IBR_En',1,'pr_EnTot',2);
lkv('pr_Icl',1,'pr_Ien',1);   lkv('pr_EnTot',1,'pr_Ien',2);
lkv('pr_Ien',1,'pr_Igate',1); lkv('gate',1,'pr_Igate',2);
lkv('pr_Igate',1,'g_sign',1);
lkv('g_sign',1,'pr_Ib',1);    lkv('kA2',1,'pr_Ib',2);
lkv('g_sign',1,'pr_Ic',1);    lkv('kA',1,'pr_Ic',2);
lkraw = @(a,ap,bb,bp) lk(mdl,a,ap,bb,bp);
lkraw([tag 'g_sign'],1,sprintf('IBR%d_CCS_a',b),1);
lkraw([tag 'pr_Ib'],1,sprintf('IBR%d_CCS_b',b),1);
lkraw([tag 'pr_Ic'],1,sprintf('IBR%d_CCS_c',b),1);

%% ---- 契约参数块与全局开关接入（统一在此连线）----
lkx(sprintf('NE_IBR%d_P_ref',b),1,'gPref',1);
lkx(sprintf('NE_IBR%d_Q_ref',b),1,'gQref',1);
lkx(sprintf('NE_IBR%d_Sbase',b),1,'gS',1);
lkx(sprintf('NE_IBR%d_Ilim',b),1,'prImax',1);
lkx(sprintf('NE_IBR%d_droop_f',b),1,'mm_RfSafe',1);
lkv('kEps',1,'mm_RfSafe',2);
lkx(sprintf('NE_IBR%d_droop_f',b),1,'rel_RfOn',1);
lkv('kZero',1,'rel_RfOn',2);
lkx(sprintf('NE_IBR%d_droop_v',b),1,'mm_RvSafe',1);
lkv('kEps',1,'mm_RvSafe',2);
lkx(sprintf('NE_IBR%d_droop_v',b),1,'rel_RvOn',1);
lkv('kZero',1,'rel_RvOn',2);
lkx(sprintf('NE_IBR%d_VSG',b),1,'rel_vsgOn',1);
lkv('kZero',1,'rel_vsgOn',2);

%% ---- 量测与记录 ----
abv('simulink/Math Operations/Product','pr_maIb','Inputs','2','Position',P(x0+390,R(14),50,36));
abv('simulink/Math Operations/Product','pr_ma2Ic','Inputs','2','Position',P(x0+390,R(15),50,36));
abv('simulink/Math Operations/Sum','sum_I1','Inputs','+++','Position',P(x0+460,R(14),40,84));
abv('simulink/Math Operations/Gain','g_I1','Gain',sprintf('1/(3*%.10g)',C.Ibase_pk),'Position',P(x0+520,R(14),120,36));
abv('simulink/Math Operations/Math Function','mf_conjI1','Operator','conj','Position',P(x0+660,R(14),60,36));
abv('simulink/Math Operations/Product','pr_Smeas','Inputs','2','Position',P(x0+740,R(14),50,36));
abv('simulink/Math Operations/Complex to Real-Imag','c2r_Sm','Output','Real and imag','Position',P(x0+810,R(14),70,50));
abv('simulink/Math Operations/Abs','mf_absI1','Position',P(x0+660,R(15),40,30));
abv('simulink/Math Operations/Product','dv_Iown','Inputs','*/','Position',P(x0+720,R(15),50,36));
abv('simulink/Math Operations/Gain','g_Iown','Gain','1e8','Position',P(x0+780,R(15),50,36));
lkx(sprintf('IBR%d_CM_a',b),1,'sum_I1',1);
lkx(sprintf('IBR%d_CM_b',b),1,'pr_maIb',1);  lkv('kA',1,'pr_maIb',2);
lkx(sprintf('IBR%d_CM_c',b),1,'pr_ma2Ic',1); lkv('kA2',1,'pr_ma2Ic',2);
lkv('pr_maIb',1,'sum_I1',2);  lkv('pr_ma2Ic',1,'sum_I1',3);
lkv('sum_I1',1,'g_I1',1);
lkv('g_I1',1,'mf_conjI1',1);
lkv('g_Vpu',1,'pr_Smeas',1);  lkv('mf_conjI1',1,'pr_Smeas',2);
lkv('pr_Smeas',1,'c2r_Sm',1);
lkv('g_I1',1,'mf_absI1',1);
lkv('mf_absI1',1,'dv_Iown',1); lkx(sprintf('NE_IBR%d_Sbase',b),1,'dv_Iown',2);
lkv('dv_Iown',1,'g_Iown',1);
tw = { 'NE_IBR%d_P',   'c2r_Sm',1
       'NE_IBR%d_Q',   'c2r_Sm',2
       'NE_IBR%d_I',   'g_Iown',1
       'NE_IBR%d_V',   'g_Vpmag',1
       'NE_IBR%d_f',   'g_fHz',1
       'NE_IBR%d_LVRT','ratelim',1
       'NE_IBR%d_Pcmd','pr_Pfin',1
       'NE_IBR%d_Qcmd','pr_Qfin',1 };
for k=1:size(tw,1)
    nm  = sprintf(tw{k,1},b);
    blk = ['tw_' nm];
    abv('simulink/Sinks/To Workspace',blk,'VariableName',nm, ...
        'SaveFormat','Timeseries','Position',P(x0+900,R(15+k),150,28));
    lkv(tw{k,2},tw{k,3},blk,1);
end
end


% ----------------------------------------------------------------------
function build_dispatch_compensation(mdl,p)
%BUILD_DISPATCH_COMPENSATION  模型侧「调度守恒」：IBR 增发多少，同步机就减发多少。
%
%   为什么放在模型里：研究脚本 run_ne_case 的 dispatch_machines 会改写 G*_Pm，
%   但它无法处理「G3 减到 0 之后剩余量没有转给下一台机」的情况，而且脚本与模型
%   各做一半会造成重复减发。本函数把守恒逻辑收敛到**模型**里，且与脚本兼容：
%
%     需要减发总量   = Σ NE_IBR<bus>_P_ref / 100      （系统 pu）
%     脚本已减发量   = Σ (NE_DISP_PmBase_G{k} - G{k}_Pm) * machineMVA{k}/Sbase
%     模型还需减发量 = max(需要 - 已减发, 0)          （只补差额，绝不重复减发）
%     按 G3 -> G2 -> G1 分配，每台机不超过其当前机械功率；
%     结果以「自身容量基准 pu」叠加到 PmSum_G{k} 的第 3 个（负号）输入端。
%
%   P_ref = 0（交付默认）时补偿量恒为 0，基线工况完全不受影响。
%   单位链：G*_Pm 是机组自身容量 pu；P_ref 是 MW（= 100 MVA 基准 pu x 100）。

A = @(lib,nm,varargin) ab(mdl,lib,nm,varargin{:});
L = @(a,ap,b,bp) lk(mdl,a,ap,b,bp);
mv = p.machineMVA/p.Sbase;              % 机组容量 / 系统容量
iv = 1./mv;                             % 系统 pu -> 自身容量 pu

% 1) IBR 总给定（系统 pu）
A('simulink/Math Operations/Sum','NE_ALLOC_PsumA','Inputs','++','Position',P(60,2400,40,50));
A('simulink/Math Operations/Sum','NE_ALLOC_PsumB','Inputs','++','Position',P(120,2400,40,50));
A('simulink/Math Operations/Gain','NE_ALLOC_Pibr','Gain','0.01','Position',P(180,2410,60,30));
L('NE_IBR5_P_ref',1,'NE_ALLOC_PsumA',1);
L('NE_IBR6_P_ref',1,'NE_ALLOC_PsumA',2);
L('NE_IBR8_P_ref',1,'NE_ALLOC_PsumB',1);
L('NE_ALLOC_PsumA',1,'NE_ALLOC_PsumB',2);
L('NE_ALLOC_PsumB',1,'NE_ALLOC_Pibr',1);

% 2) 脚本已减发量（系统 pu）
A('simulink/Math Operations/Sum','NE_ALLOC_scriptRed','Inputs','+++','Position',P(320,2480,40,90));
for g=1:3
    A('simulink/Math Operations/Sum',sprintf('NE_ALLOC_dPm%d',g),'Inputs','+-','Position',P(180,2450+g*30,40,30));
    A('simulink/Math Operations/Gain',sprintf('NE_ALLOC_dPmSys%d',g), ...
        'Gain',num2str(mv(g),'%.10g'),'Position',P(240,2450+g*30,70,30));
    L(sprintf('NE_DISP_PmBase_G%d',g),1,sprintf('NE_ALLOC_dPm%d',g),1);
    L(sprintf('G%d_Pm',g),1,sprintf('NE_ALLOC_dPm%d',g),2);
    L(sprintf('NE_ALLOC_dPm%d',g),1,sprintf('NE_ALLOC_dPmSys%d',g),1);
    L(sprintf('NE_ALLOC_dPmSys%d',g),1,'NE_ALLOC_scriptRed',g);
end

% 3) 还需减发量 = max(Pibr - scriptRed, 0)
A('simulink/Sources/Constant','NE_ALLOC_zero','Value','0','Position',P(320,2600,40,30));
A('simulink/Math Operations/Sum','NE_ALLOC_gap','Inputs','+-','Position',P(390,2400,40,40));
A('simulink/Math Operations/MinMax','NE_ALLOC_need','Function','max','Inputs','2','Position',P(450,2400,50,40));
L('NE_ALLOC_Pibr',1,'NE_ALLOC_gap',1);
L('NE_ALLOC_scriptRed',1,'NE_ALLOC_gap',2);
L('NE_ALLOC_gap',1,'NE_ALLOC_need',1);
L('NE_ALLOC_zero',1,'NE_ALLOC_need',2);

% 4) 各机当前可减容量（系统 pu）
for g=1:3
    A('simulink/Math Operations/Gain',sprintf('NE_ALLOC_avail%d',g), ...
        'Gain',num2str(mv(g),'%.10g'),'Position',P(390,2450+g*30,70,30));
    L(sprintf('G%d_Pm',g),1,sprintf('NE_ALLOC_avail%d',g),1);
end

% 5) G3 -> G2 -> G1 依次分配
%    t3 = min(need, avail3) ; r3 = max(need-avail3,0)
%    t2 = min(r3, avail2)   ; r2 = max(r3-avail2,0)
%    t1 = min(r2, avail1)
alloc = {3,'NE_ALLOC_need','NE_ALLOC_avail3'; 2,'NE_ALLOC_r3','NE_ALLOC_avail2'; 1,'NE_ALLOC_r2','NE_ALLOC_avail1'};
for k=1:3
    g = alloc{k,1};
    A('simulink/Math Operations/MinMax',sprintf('NE_ALLOC_take%d',g), ...
        'Function','min','Inputs','2','Position',P(520,2400+k*30,50,30));
    L(alloc{k,2},1,sprintf('NE_ALLOC_take%d',g),1);
    L(alloc{k,3},1,sprintf('NE_ALLOC_take%d',g),2);
    if g>1
        A('simulink/Math Operations/Sum',sprintf('NE_ALLOC_rem%d',g),'Inputs','+-','Position',P(520,2560-k*30,40,30));
        A('simulink/Math Operations/MinMax',sprintf('NE_ALLOC_r%d',g), ...
            'Function','max','Inputs','2','Position',P(580,2560-k*30,50,30));
        L(alloc{k,2},1,sprintf('NE_ALLOC_rem%d',g),1);
        L(alloc{k,3},1,sprintf('NE_ALLOC_rem%d',g),2);
        L(sprintf('NE_ALLOC_rem%d',g),1,sprintf('NE_ALLOC_r%d',g),1);
        L('NE_ALLOC_zero',1,sprintf('NE_ALLOC_r%d',g),2);
    end
end

% 6) 换算回自身容量 pu，叠加到 PmSum（第 3 个输入取负）
for g=1:3
    A('simulink/Math Operations/Gain',sprintf('NE_ALLOC_dPmOwn%d',g), ...
        'Gain',num2str(iv(g),'%.10g'),'Position',P(600,2400+g*30,70,30));
    L(sprintf('NE_ALLOC_take%d',g),1,sprintf('NE_ALLOC_dPmOwn%d',g),1);
    set_param([mdl sprintf('/PmSum_G%d',g)],'Inputs','++-');
    L(sprintf('NE_ALLOC_dPmOwn%d',g),1,sprintf('PmSum_G%d',g),3);
end
end
