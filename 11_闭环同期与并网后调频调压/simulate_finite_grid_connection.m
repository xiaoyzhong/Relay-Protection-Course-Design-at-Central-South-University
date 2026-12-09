function r = simulate_finite_grid_connection(p, cfg)
%SIMULATE_FINITE_GRID_CONNECTION 有限容量等值电网下并网全过程动态仿真。
%
%   r = SIMULATE_FINITE_GRID_CONNECTION()        使用默认参数
%   r = SIMULATE_FINITE_GRID_CONNECTION(p)       指定参数
%   r = SIMULATE_FINITE_GRID_CONNECTION(p, cfg)  指定运行给定
%
%   与 simulate_closed_loop_sync.m 的区别：并网后系统频率不再是恒定 50 Hz，
%   而由"本机一次调频"与"等值电网频率响应"共同决定，因此本函数才能真正演示
%   并网后的调频过程；机端电压由励磁决定，可演示调压与无功。
%
%   状态量（7 个，见 finite_grid_step.m）：
%     delta, omega_m, E, Pm, Efd, omega_g, vInt
%
%   cfg 常用字段：
%     nRef        调速器转速给定 / Hz（并网后据此取 P0=(nRef/f0-1)/droop）
%     droop       调差率
%     Uref        机端电压给定 / pu（AVR）
%     mode        'avr' | 'manual'
%     EfdFix      手动励磁电势 / pu
%     enableAutoClose  同期条件满足并保持 holdTime 后自动合闸（默认 true）
%     tClose      强制合闸时刻 / s（用于演示非同期合闸；设 NaN 关闭）
%     dt, tEnd    步长与结束时间
%     grid        等值电网字段覆盖（Xt/Kgrid/Bgrid/PloadRef/PloadQ/Hg/Dg/stiff ...）
%
%   与 steady_state_regulation.m 的稳态工作点一致：稳态时 Pm = Pgrid，
%   系统频率落在本机调差特性与等值电网频率响应的交点。

if nargin<1 || isempty(p), p = closed_loop_sync_parameters(); end
if nargin<2 || isempty(cfg), cfg = struct(); end

% ---------------- 控制给定覆盖 ----------------
p = applyField(p,'gov','nRef', cfg);
p = applyField(p,'gov','droop',cfg);
p = applyField(p,'gov','PmMin',cfg);
p = applyField(p,'gov','PmMax',cfg);
p = applyField(p,'exc','Uref', cfg);
p = applyField(p,'exc','mode', cfg);
p = applyField(p,'exc','EfdFix',cfg);

g = finite_grid_config(p, getf(cfg,'grid',struct()));

dt      = getf(cfg,'dt', p.dt);
tEnd    = getf(cfg,'tEnd', p.tEnd);
tClose  = getf(cfg,'tClose', NaN);
enAuto  = getf(cfg,'enableAutoClose', true);
f0 = p.f0;

% ---------------- 时间与记录 ----------------
t = (0:dt:tEnd)';  n = numel(t);
fields = {'delta','omega_m','E','Pm','Efd','omega_g','vInt', ...
          'Pe','Qe','I','Ut','Qload','Pgrid', ...
          'du','df','dphi','permit','hold','closeCmd'};
for k=1:numel(fields), r.(fields{k}) = zeros(n,1); end
r.t = t;

% ---------------- 初态 ----------------
x = [deg2rad(p.initialPhaseDeg);
     p.initialFrequency/p.f0;
     p.initialVoltage;
     0;
     p.initialEfd;
     1.0;
     0];
closed = false; closeTime = NaN; holdTimer = 0;
closePermit = false; closeInSync = true;

% ---------------- 主循环 ----------------
for k=1:n
    tk = t(k);
    [~,ctrl] = finite_grid_step(p,g,x,closed);
    el = ctrl.el;

    du   = x(3) - 1;
    df   = (x(2) - 1)*f0;
    dphi = wrap180(rad2deg(x(1)));
    permit = abs(du)<=p.sync.Umax && abs(df)<=p.sync.fmax && abs(dphi)<=p.sync.phimaxDeg;
    if ~closed && permit, holdTimer = holdTimer + dt; else, holdTimer = 0; end

    closeNow = false; isSync = true;
    if ~closed && enAuto && holdTimer>=p.sync.holdTime
        closeNow = true;  isSync = true;
    end
    if ~closed && isfinite(tClose) && tk>=tClose
        closeNow = true;  isSync = permit;   % 强制合闸，可能非同期
    end
    if closeNow
        closed = true; closeTime = tk; closePermit = permit; closeInSync = isSync;
    end

    r.delta(k)=x(1); r.omega_m(k)=x(2); r.E(k)=x(3); r.Pm(k)=x(4);
    r.Efd(k)=x(5); r.omega_g(k)=x(6); r.vInt(k)=x(7);
    r.Pe(k)=el.Pbus; r.Qe(k)=el.Qe; r.I(k)=el.I; r.Ut(k)=el.Ut;
    r.Qload(k)=el.Qload; r.Pgrid(k)=el.Pgrid;
    r.du(k)=du; r.df(k)=df; r.dphi(k)=dphi;
    r.permit(k)=permit; r.hold(k)=holdTimer; r.closeCmd(k)=closed;

    if k<n
        rk = @(xx) finite_grid_step(p,g,xx,closed);
        k1 = rk(x); k2 = rk(x+dt/2*k1); k3 = rk(x+dt/2*k2); k4 = rk(x+dt*k3);
        x = x + dt/6*(k1+2*k2+2*k3+k4);
        x(3) = min(max(x(3),0.30),2.00);
    end
end

r.closed = isfinite(closeTime);
r.closeTime = closeTime;
r.closePermit = closePermit;
r.closeInSync = closeInSync;
r.params = p;
r.cfg = cfg;
r.grid = g;
r.metrics = localMetrics(r,p,g,f0);
end

% ======================================================================
function m = localMetrics(r,p,g,f0)
m = struct();
m.Closed = r.closed;
m.CloseTime_s = r.closeTime;
m.CloseInSync = r.closeInSync;
m.MaxCurrent_pu = max(r.I);
if r.closed
    ix = find(r.closeCmd>0,1);
    m.CloseDeltaU_pu   = r.du(ix);
    m.CloseDeltaF_Hz   = r.df(ix);
    m.CloseDeltaPhi_deg= r.dphi(ix);
    jj = min(ix+1, numel(r.t));            % 合闸后第一个含电流的采样
    m.CloseCurrent_pu  = r.I(jj);
    m.PeakCurrent_pu   = max(r.I(jj:end));
    m.OutOfSync = abs(m.CloseDeltaPhi_deg) > p.sync.phimaxDeg || ...
                  abs(m.CloseDeltaF_Hz) > p.sync.fmax || ...
                  abs(m.CloseDeltaU_pu) > p.sync.Umax;
else
    m.CloseDeltaU_pu = NaN; m.CloseDeltaF_Hz = NaN; m.CloseDeltaPhi_deg = NaN;
    m.CloseCurrent_pu = NaN; m.PeakCurrent_pu = NaN; m.OutOfSync = false;
end
m.FinalP_pu = r.Pe(end);
m.FinalQ_pu = r.Qe(end);
m.FinalUt_pu = r.Ut(end);
m.FinalPm_pu = r.Pm(end);
m.FinalEfd_pu = r.Efd(end);
m.FinalFreq_Hz = r.omega_m(end)*f0;
m.FinalGridFreq_Hz = r.omega_g(end)*f0;
m.FinalDelta_deg = rad2deg(r.delta(end));
m.FinalPgrid_pu = r.Pgrid(end);
m.InrushRatio = NaN;
if r.closed
    base = max(abs(r.Pe(end)), 0.05);
    m.InrushRatio = m.PeakCurrent_pu / base;
end
% 末段是否稳定（最后 5 s 的峰峰值）
nn = numel(r.t);
w = min(nn, max(2, round(5/(r.t(2)-r.t(1)))));
ixs = (nn-w+1):nn;
m.SettleP2P_P_pu = max(r.Pe(ixs)) - min(r.Pe(ixs));
m.SettleP2P_f_Hz = (max(r.omega_m(ixs)) - min(r.omega_m(ixs)))*f0;
m.Settled = m.SettleP2P_P_pu < 1e-3;
end

function p = applyField(p, group, name, cfg)
if isstruct(cfg) && isfield(cfg,name) && ~isempty(cfg.(name))
    p.(group).(name) = cfg.(name);
end
end

function v = getf(s,name,default)
if isstruct(s) && isfield(s,name) && ~isempty(s.(name))
    v = s.(name);
else
    v = default;
end
end

function y = wrap180(x), y = mod(x+180,360)-180; end
