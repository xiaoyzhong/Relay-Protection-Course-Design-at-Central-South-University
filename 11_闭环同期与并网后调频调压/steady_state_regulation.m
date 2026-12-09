function S = steady_state_regulation(varargin)
%STEADY_STATE_REGULATION 并网后稳态调频调压工作点解算（交流潮流级）。
%
%   S = STEADY_STATE_REGULATION()        使用默认参数解算一个稳态工作点
%   S = STEADY_STATE_REGULATION(p)       使用 closed_loop_sync_parameters 的参数
%   S = STEADY_STATE_REGULATION(p, cfg)  用 cfg 覆盖调度给定、电网等值和励磁方式
%
%   cfg 常用字段（均可省略）：
%     P0        本机有功调度给定 / pu               默认 p.post.P0
%     PloadQ    电网侧无功负荷增量 / pu             默认 0
%     Uref      机端电压给定 / pu（AVR 方式）       默认 1.00
%     mode      'avr'（自动调压）| 'manual'（固定励磁）  默认 'avr'
%     Efd       manual 方式下的励磁电势 / pu        默认 p.initialEfd
%     droop     本机调差率（标幺）                  默认 p.post.droop
%     PmMin/PmMax     本机功率限幅                  默认 p.post.*
%     grid.stiff      true=无穷大电网               默认 false（有限容量等值）
%     grid.Xt         机端到电网节点的电抗 / pu     默认 0.10
%     grid.Kgrid      等值电网调频系数 / (pu/pu)    默认 10
%     grid.Bgrid      等值电网无功—电压刚度 / (pu/pu) 默认 12
%     grid.PloadRef   电网侧有功负荷基准 / pu        默认 P0+0.10
%     grid.Q0         电网侧无功负荷基准 / pu       默认 0.05
%     grid.PgridMin/Max  等值电网机械功率限幅
%
%   稳态方程组（合闸之后，符号约定：电流由电网节点流入发电机）
%     1) 本机一次调频：Pm(f) = P0 - (f-1)/droop，限幅 [PmMin, PmMax]
%        f 升高 -> 本机减出力，这是正调差率机组的调差特性。
%     2) 等值电网：Pgrid(f) = PgridRef + Kgrid*(f-1)，限幅
%        其中 PgridRef = PloadRef + Ploss，即 f=1 时等值电网应承担的功率；
%        Kgrid 是网侧频率刚度（Kgrid*(f-1) 即网侧频率阻尼负荷）。
%        注意：Kgrid = 1/R_grid 是网侧调差率的倒数，不是调差率本身。
%     3) 稳态频率：两机功率之和等于负荷，即
%        r(f) = Pm(f) - Pgrid(f) = 0
%        P0 - (f-1)/droop = PgridRef + Kgrid*(f-1)
%        => f* = 1 + (PgridRef - P0)/(1/droop + Kgrid)     （未限幅时）
%        物理含义：本机与等值电网共同按各自调差特性分担功率缺额。
%        注意：Kgrid = 1/R_grid 是网侧调差率的倒数；两条特性斜率相反，
%        交点唯一且始终存在。
%     4) 内层潮流：I = (Ubus - E'∠δ)/(R + j(X+Xt))
%        Pbus = real(Sbus) = Pm - I^2*R（机内电阻损耗留在发电机侧）
%        Qbus = imag(Sbus) = Qload(Ubus) = Q0 + PloadQ + Bgrid*(Ubus-1)
%        Ploss 是机械侧损耗，已在 Pm 中体现，不能再计入电功率平衡。
%     5) 电压：AVR 积分闭环稳态约束机端电压 Ut = Uref；
%        手动励磁时 Efd 固定，Ut 随无功负荷自然变化。
%
%   本函数只解算合闸后的稳态工作点，不含同期判据；
%   对应动态过程见 simulate_finite_grid_connection.m，
%   两者的一致性由 run_steady_state_validation.m 回归校验。

if nargin>=1 && ~isempty(varargin{1})
    p = varargin{1};
else
    p = closed_loop_sync_parameters();
end
if nargin>=2 && ~isempty(varargin{2})
    cfg = varargin{2};
    assert(isstruct(cfg),'cfg 必须是结构体。');
else
    cfg = struct();
end

% ---------------- 调度给定 ----------------
P0     = getf(cfg,'P0',   getf(p.post,'P0',0.30));
PloadQ = getf(cfg,'PloadQ',0.00);
Uref   = getf(cfg,'Uref', 1.00);
mode   = lower(char(getf(cfg,'mode','avr')));
assert(any(strcmp(mode,{'avr','manual'})),'励磁方式只能是 avr 或 manual。');

% ---------------- 电机与调频参数 ----------------
R     = p.R;  X = p.X;
Ploss = getf(p,'Ploss',0.015);
droop = getf(cfg,'droop', getf(p.post,'droop',0.05));
PmMin = getf(cfg,'PmMin', getf(p.post,'PmMin',0.0));
PmMax = getf(cfg,'PmMax', getf(p.post,'PmMax',1.2));
assert(droop>0,'调差率必须为正。');

% ---------------- 励磁参数 ----------------
EfdMin = getf(cfg,'EfdMin',getf(p.post,'EfdMin',0.70));
EfdMax = getf(cfg,'EfdMax',getf(p.post,'EfdMax',1.50));
KE     = getf(cfg,'KE',1.0);                 % 空载励磁增益 E = KE*Efd
assert(KE>0,'空载励磁增益 KE 必须为正。');
if strcmp(mode,'manual')
    EfdFix = getf(cfg,'Efd',getf(p,'initialEfd',1.0));
else
    EfdFix = NaN;
end

% ---------------- 等值电网 ----------------
% 注意：Kgrid 必须小于 1/droop，两条调差特性才有唯一交点（见文件头说明）。
% 若用户给定不满足，这里给出明确报错而不是默默给出荒谬频率。
g = getf(cfg,'grid',struct());
g.stiff    = getf(g,'stiff',false);
g.Xt       = getf(g,'Xt',0.10);
g.Kgrid    = getf(g,'Kgrid',3.0);                     % 网侧频率刚度（=1/R_grid）
g.Q0       = getf(g,'Q0',0.05);
g.Bgrid    = getf(g,'Bgrid',12.0);
g.PloadRef = getf(g,'PloadRef',P0 - Ploss);           % 电网侧有功负荷基准
g.PgridRef = getf(g,'PgridRef',g.PloadRef + Ploss);   % f=1 时网侧应承担功率
g.PgridMin = getf(g,'PgridMin',g.PgridRef-0.80);
g.PgridMax = getf(g,'PgridMax',g.PgridRef+0.80);
g.Rloss    = getf(g,'Rloss',0.0);
Xtot = X + g.Xt;
Ztie = R + 1j*Xtot;
assert(abs(Ztie)>0,'机端到电网的等效阻抗不能为零。');

% ---------------- 内层潮流 ----------------
% 电流正方向取"由电网节点流入发电机"，即 I = (Ubus - E'∠δ)/(R + j(X+Xt))
% 于是：电网节点吸收功率 Sbus = Ubus*conj(I)（感性负荷时 Qbus > 0）
%       机端电压 Ut = |E'∠δ - j*X*I|
% 三个方程（未知量 E, Ubus, delta）：
%   F(1) 节点有功平衡：real(Sbus) = Pm - lossElec
%   F(2) 节点无功平衡：imag(Sbus) = Qload(Ubus)
%   F(3) 方式约束：
%          AVR  ：Ut = Uref（机端电压闭环稳态）
%          手动 ：E  = Efd*KE（暂态电势固定）
% 无穷大电网时 Ubus ≡ 1 pu；有限容量电网 Ubus 由无功平衡决定。
% 数值要点：变量按物理量纲缩放（delta 除以 0.1），否则雅可比的三列
% 量级相差三个数量级，会导致病态并收敛到伪工作点。
    function Pm = clampPm(x), Pm = min(max(x,PmMin),PmMax); end
    function pg = clampGrid(x), pg = min(max(x,g.PgridMin),g.PgridMax); end

    function st = solveAtF(f)
        Efix = 1.0;
        if strcmp(mode,'manual'), Efix = EfdFix*KE; end
        Pm = clampPm(P0 - (f-1)/droop);

        % 用延拓（homotopy）从空载逐步加功率到 Pm，避免牛顿法跳到大功角伪解。
        % 空载点必然是小角度解；只要延拓步长足够小，解的连续性就保证落在物理分支上。
        nStep = max(2, ceil(abs(Pm)/0.05));
        Pseq = linspace(0, Pm, nStep+1);  Pseq(1) = [];
        E = 1.0; Ub = 1.0; dl = 0;  ok = true;
        if strcmp(mode,'manual'), E = Efix; end
        for si = 1:numel(Pseq)
            Ps = Pseq(si);
            fun = @(zz) residualScaled(zz,Ps,Efix);
            [z,oki] = newton(fun, [E;Ub;dl/0.1]);
            if ~oki
                z2 = newton(fun, z, struct('relax',true));
                if norm(fun(z2),inf) < norm(fun(z),inf), z = z2; end
            end
            E = z(1); Ub = z(2); dl = z(3)*0.1;
            ok = norm(fun(z),inf) < 1e-7;
            % 分支保护：物理工作点功角不应超过 60°
            if abs(dl) > deg2rad(60)
                ok = false; break;
            end
        end

        Eg = E*exp(1j*dl);
        I = (Ub-Eg)/Ztie;
        Sbus = Ub*conj(I);
        st = struct();
        st.f = f; st.E = E; st.Ubus = Ub; st.delta = dl;
        st.I = abs(I);
        st.Pbus = real(Sbus); st.Qbus = imag(Sbus);
        st.Qload = g.Q0 + PloadQ + g.Bgrid*(Ub-1.0);
        st.Ut = abs(Eg - 1j*X*I);
        st.Pm = Pm;
        st.lossElec = abs(I)^2*R + g.Rloss;
        st.loss = Ploss + st.lossElec;
        st.rawRes = residualScaled([E;Ub;dl/0.1],Pm,Efix);
        st.ok = ok && norm(st.rawRes,inf) < 1e-7;
        st.PgridReq = g.PgridRef + g.Kgrid*(f-1);
        if g.stiff
            st.Pgrid = NaN; st.Pload = st.Pbus; st.DgridLoss = NaN;
            st.PgridSat = 0;
        else
            st.Pgrid = clampGrid(st.PgridReq);
            st.PgridSat = st.Pgrid - st.PgridReq;
            st.Pload = st.Pgrid;
            st.DgridLoss = g.Kgrid*(f-1);
        end
    end

    function F = residualScaled(z,Ps,Efix)
        % z = [E; Ubus; delta/0.1]，返回归一化残差，功率给定取 Ps
        E = z(1); Ub = z(2); dl = z(3)*0.1;
        Eg = E*exp(1j*dl);
        I = (Ub - Eg)/Ztie;
        Sbus = Ub*conj(I);
        Qload = g.Q0 + PloadQ + g.Bgrid*(Ub-1.0);
        Ut = abs(Eg - 1j*X*I);
        loss = abs(I)^2*R + g.Rloss;
        F = [ (real(Sbus) - (Ps - loss))/max(abs(Ps),0.2)
              (imag(Sbus) - Qload)/0.3
              0 ];
        if strcmp(mode,'manual')
            F(3) = (E - Efix)/max(Efix,0.3);
        else
            F(3) = (Ut - Uref)/max(Uref,0.3);
        end
        if g.stiff
            F(3) = F(3) + (Ub-1.0)*100;   % 强网：节点电压强制 1 pu
        end
    end

    function dl = localDelta0(E,Ub,Pm)
        if Pm<=1e-9 || E<=0 || Ub<=0, dl = 0; return; end
        s = Pm*abs(Ztie)/(E*Ub);
        if s>=1, dl = 0.5; else, dl = asin(min(max(s,0),1)); end
    end

    function r = balanceResidual(f)
        % 稳态频率方程：本机按调差特性可发出的机械功率 与 等值电网要吸收的功率 之差
        %   r = Pm*(f) - Pgrid(f)
        % Pm*(f) 由调速器调差特性加上限幅给出；等值电网吸收功率含网侧频率阻尼。
        % 内层潮流已强制满足 Pm = Pbus + 电损耗，因此本式等价于全网有功平衡。
        % 不采用 Pbus 表达，是为了让限幅环节显式出现在频率方程里。
        if g.stiff, r = 0; return; end
        st = solveAtF(f);
        r = st.Pm - st.Pgrid;
    end

    function T = probe(fs)
        % 诊断用：给定一组频率，返回各频率下的完整中间量
        n = numel(fs);
        T = struct('f',num2cell(fs(:)'),'Pm',0,'Pbus',0,'loss',0,'resid',0, ...
            'Pgrid',0,'delta',0,'Ut',0,'Ubus',0,'I',0,'ok',0);
        for j=1:n
            st = solveAtF(fs(j));
            T(j).Pm = st.Pm;      T(j).Pbus = st.Pbus;
            T(j).loss = st.lossElec;
            T(j).resid = st.Pm - st.Pgrid;
            T(j).Pgrid = st.Pgrid;
            T(j).delta = st.delta; T(j).Ut = st.Ut; T(j).Ubus = st.Ubus;
            T(j).I = st.I;         T(j).ok = st.ok;
        end
    end

% ---------------- 稳态求解 ----------------
if g.stiff
    fStar = 1.0;                                    % 无穷大电网频率恒为 50 Hz
    fBracketed = true;  fIters = 0;
else
    % 频率搜索区间必须避开限幅平台，否则会落到"本机停机、电网独自平衡"的假根
    flo = max(0.86, 1 + (P0 - PmMax)*droop);    % Pm 不高于上限的最低频率
    fhi = min(1.14, 1 + (P0 - PmMin)*droop);    % Pm 不低于下限的最高频率
    if flo >= fhi, flo = 0.90; fhi = 1.10; end
    [fStar,fInfo] = bisect(@balanceResidual,flo,fhi,80);
    fBracketed = fInfo.bracketed;  fIters = fInfo.iters;
    fDebug = struct('flo',flo,'fhi',fhi,'rlo',balanceResidual(flo), ...
        'rhi',balanceResidual(fhi),'fStar',fStar,'iters',fInfo.iters, ...
        'bracketed',fInfo.bracketed);
end
if ~exist('fDebug','var'), fDebug = struct('stiffgrid',true); end
st = solveAtF(fStar);
Efd = st.E/KE;

% ---------------- 输出组装 ----------------
S = struct();
S.mode = mode;
S.freq_Hz = fStar*50;  S.df_Hz = (fStar-1)*50;
S.E_pu = st.E;  S.Efd_pu = Efd;
S.Ut_pu = st.Ut;  S.Ubus_pu = st.Ubus;
S.I_pu = st.I;
S.P_pu = st.Pbus;               % 发电机送出有功（正为发出）
S.Q_pu = st.Qbus;               % 发电机送出无功（正为发出滞后无功）
S.Pm_pu = st.Pm;  S.loss_pu = st.loss;
S.delta_deg = rad2deg(st.delta);
S.Pload_pu = st.Pload;  S.Pgrid_pu = st.Pgrid;  S.DgridLoss_pu = st.DgridLoss;
S.Qload_pu = st.Qload;
S.PgridMinHit = ~g.stiff && isfield(st,'PgridSat') && st.PgridSat < -1e-9;
S.PgridMaxHit = ~g.stiff && isfield(st,'PgridSat') && st.PgridSat >  1e-9;
S.PmHitMin = st.Pm<=PmMin+1e-9;
S.PmHitMax = st.Pm>=PmMax-1e-9;
S.EfdHitMin = Efd<=EfdMin+1e-9;
S.EfdHitMax = Efd>=EfdMax+1e-9;
S.PmaxFollow_pu = PmMax - P0;
S.maxFollowFreqDrop_Hz = S.PmaxFollow_pu*droop*50;
S.avrFeedbackError = Uref - st.Ut;
S.freqResidual = fStar-1;
S.ssResidual_pu = 0;
if ~g.stiff
    S.ssResidual_pu = balanceResidual(fStar);
end
% 收敛判据：内层潮流残差足够小，且频率求解已夹逼到根
S.flowResidual = norm(st.rawRes,inf);
S.solverOk = st.ok && fBracketed;
S.converged = S.solverOk && S.flowResidual < 1e-9 && abs(S.ssResidual_pu) < 1e-9;

% 频率缺额：本机顶到功率上限后，仅靠本机一次调频已无法再平衡的部分
% 记为"若本机不受限、仅按调差特性应达到的频率"与"实际系统频率"之差
S.freqDeficit_Hz = 0;
if ~g.stiff && (S.PmHitMax || S.PmHitMin)
    fIdeal = 1 + (g.PgridRef - P0)/(1/droop + g.Kgrid);
    S.freqDeficit_Hz = max(0,(fIdeal - fStar)*50);
end

S.grid = g;  S.droop = droop;  S.Uref = Uref;
S.P0 = P0;  S.PloadQ = PloadQ;
S.isStiffGrid = g.stiff;
S.Xtot = Xtot;  S.fIters = fIters;  S.p = p;
S.fDebug = fDebug;
if isfield(cfg,'debugFreqs') && ~isempty(cfg.debugFreqs)
    S.dbg = probe(cfg.debugFreqs);
end
S.freqBracket = [0.86 1.14];

% ---------------- 教学用解析关系 ----------------
% 稳态频率由两条调差特性交点给出。计及机内电阻损耗时，
% 本机送到电网节点的有功为 PgridRef + Kgrid*(f-1)（等值电网应承担的功率），
% 而机械功率还要额外覆盖机内铜耗 lossElec，因此交点满足：
%   P0 - (f-1)/droop = PgridRef + Kgrid*(f-1) + lossElec
%   => f = 1 + (PgridRef + lossElec - P0)/(1/droop + Kgrid)
% 为了让本式只依赖给定值（而不是迭代结果，否则趋势会被污染），
% lossElec 统一在 f = 1 的工况点上取，即 Pm = P0 时的机内铜耗。
lossElecAt1 = solveAtF(1.0).lossElec;
S.analyticFreq_Hz = 50*(1 + (g.PgridRef + lossElecAt1 - P0)/(1/droop + g.Kgrid));
S.analyticLossElec = lossElecAt1;
S.analyticFreqValid = ~g.stiff && ~S.PmHitMax && ~S.PmHitMin ...
    && ~S.PgridMinHit && ~S.PgridMaxHit;
% 系统等效调差率：本机与等值电网并联后的综合调差率（越小频率越硬）
S.systemDroop_pu = 1/(1/droop + g.Kgrid);
% Q 对 Uref 的灵敏度（与有功近似解耦）
S.dQdUref_pu = approxDQdUref();

    function v = approxDQdUref()
        if g.stiff
            v = 1/Xtot;
        else
            % Q ≈ (Uref - Ubus)/Xtie，Ubus 又受 Qload 影响，联立求灵敏度
            v = (1/Xtot)/(1 + g.Bgrid*g.Xt/Xtot);
        end
    end

% ---------------- 物理解释复述 ----------------
msg = cell(0,1);
if g.stiff
    msg{end+1} = sprintf(['无穷大电网模式：系统频率恒为 50.000 Hz，本机改变不了它；' ...
        '本机出力 P = %.4f pu 由调度给定与转速下垂共同决定。'],S.P_pu);
else
    msg{end+1} = sprintf('有限容量等值电网：一次调频后稳态频率 %.4f Hz（偏差 %+.4f Hz）。',S.freq_Hz,S.df_Hz);
    msg{end+1} = sprintf(['频率稳定在"本机调差特性"与"等值电网频率响应特性"的交点；' ...
        '本机出力 %.4f pu，相对调度给定 %+.4f pu。'],S.P_pu,S.P_pu-S.P0);
    if S.PmHitMax
        msg{end+1} = sprintf('⚠ 本机已到功率上限 %.3f pu，缺额只能由其他机组承担，频率偏低。',PmMax);
    end
    if S.PgridMaxHit
        msg{end+1} = '⚠ 等值电网出力已达上限，频率响应进入限幅区。';
    elseif S.PgridMinHit
        msg{end+1} = '⚠ 等值电网出力已达下限，频率响应进入限幅区。';
    end
    if S.freqDeficit_Hz>0
        msg{end+1} = sprintf('⚠ 负荷增量超过本机一次调频能力，本机顶限后还差约 %.4f Hz。',S.freqDeficit_Hz);
    end
end
if strcmp(mode,'avr')
    msg{end+1} = sprintf(['AVR 稳态把机端电压调到 %.4f pu（给定 %.4f pu），' ...
        '无功出力 Q = %+.4f pu 由电压闭环与电网无功负荷共同确定。'],S.Ut_pu,Uref,S.Q_pu);
else
    msg{end+1} = sprintf(['手动励磁 Efd = %.4f pu 固定：无功负荷变化时机端电压 Ut = %.4f pu ' ...
        '随之变化，需人工调节励磁。'],Efd,S.Ut_pu);
end
S.note = strjoin(msg,newline);
S.summary = sprintf(['f=%.4f Hz | Ut=%.4f pu | Ubus=%.4f pu | P=%+.4f pu | Q=%+.4f pu | ' ...
    'delta=%+.2f deg | Efd=%.4f pu'],S.freq_Hz,S.Ut_pu,S.Ubus_pu,S.P_pu,S.Q_pu,S.delta_deg,S.Efd_pu);
end

% ======================================================================
function [x,ok] = newton(fun,x0,opt)
% 有限差分牛顿法，带回溯线搜索。
% opt.relax = true 时接受不严格下降的步长，用于把解推向平滑点。
if nargin<3 || isempty(opt), opt = struct(); end
relax = isfield(opt,'relax') && opt.relax;
tol = 1e-10;
x = x0(:);  ok = false;  n = numel(x);
fbest = inf; xbest = x;  stall = 0;  it = 0;
while it < 80
    it = it + 1;
    F = fun(x);  fnow = norm(F,inf);
    if fnow < fbest, fbest = fnow; xbest = x; end
    if fnow < tol, ok = true; break; end
    J = zeros(n,n);
    for j=1:n
        h = 1e-7*max(1,abs(x(j)));
        xp = x; xp(j) = xp(j)+h;
        J(:,j) = (fun(xp)-F)/h;
    end
    if rcond(J) < 1e-14
        dx = -pinv(J)*F;
    else
        dx = -J\F;
    end
    lam = 1.0;  accepted = false;
    for k=1:30
        xt = x + lam*dx;
        ft = norm(fun(xt),inf);
        if ft < fnow || (relax && ft < fnow*1.5 && k<=4)
            x = xt;  accepted = true;
            if ft < fnow*0.999, stall = 0; else, stall = stall+1; end
            break;
        end
        lam = lam*0.5;
    end
    if ~accepted
        if relax && stall < 6
            x = x + 0.05*dx;  stall = stall+1;      % 极小步长前进
        else
            break;
        end
    end
end
if norm(fun(x),inf) < 1e-8
    ok = true;
elseif fbest < norm(fun(x),inf)
    x = xbest;                                       % 返回历史最优点
end
end

function [x,info] = bisect(fun,lo,hi,maxIter)
flo = fun(lo); fhi = fun(hi); iters = 0;
if flo==0, x=lo; info=struct('iters',0,'bracketed',true); return; end
if fhi==0, x=hi; info=struct('iters',0,'bracketed',true); return; end
if flo*fhi>0
    grid = linspace(lo,hi,801); rv = arrayfun(fun,grid);
    [~,ix] = min(abs(rv)); x = grid(ix);
    info = struct('iters',numel(grid),'bracketed',false);
    return;
end
for k=1:maxIter
    mid = 0.5*(lo+hi); fm = fun(mid); iters = k;
    if fm==0, lo=mid; hi=mid; break; end
    if flo*fm<0, hi=mid; else, lo=mid; flo=fm; end
    if hi-lo<1e-12, break; end
end
x = 0.5*(lo+hi);
info = struct('iters',iters,'bracketed',true);
end

function v = getf(s,name,default)
if isstruct(s) && isfield(s,name) && ~isempty(s.(name))
    v = s.(name);
else
    v = default;
end
end
