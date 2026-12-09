function T = run_dynamic_stability_check(varargin)
%RUN_DYNAMIC_STABILITY_CHECK 有限容量等值电网动态模型的稳定性与稳态收敛校验。
%
%   T = RUN_DYNAMIC_STABILITY_CHECK()
%
%   取代旧版"未通过校验"的口径。对一组代表性工况：
%     1) 时域仿真（tClose 提前合闸），检查末段稳定（功率峰峰值 < 1e-3 pu）；
%     2) 在稳定工作点对 7 状态模型数值线性化，要求全部特征值实部为负；
%     3) 动态稳态频率与 steady_state_regulation 的解析工作点一致（|Δf| < FreqTol）。
%
%   参数：
%     'Verbose'  是否打印结果表（默认 true）
%     'EigTol'   特征值实部上界（默认 -1e-4）
%     'FreqTol'  频率一致性容差 / Hz（默认 5e-3）

ip = inputParser;
addParameter(ip,'Verbose',true,@(x)islogical(x)||ismember(x,[0 1]));
addParameter(ip,'EigTol',-1e-4,@(x)isnumeric(x)&&isscalar(x));
addParameter(ip,'FreqTol',5e-3,@(x)isnumeric(x)&&isscalar(x));
parse(ip,varargin{:});
verbose = logical(ip.Results.Verbose);
eigTol = ip.Results.EigTol;
freqTol = ip.Results.FreqTol;

p0 = closed_loop_sync_parameters();
% 稳定性校验关注并网后的机电暂态，故从"已同步"初态起步、极短延时后合闸，
% 避免把非同期合闸的冲击混入稳定性判定（那属于另一类校验）。
p0.initialPhaseDeg = 0;
p0.initialFrequency = p0.f0;
p0.initialVoltage = 1.0;

C = {};
C{end+1} = mkCase('默认 P0=0.30',            0.30, 0.30-p0.Ploss, 0.05, 1.00,'avr');
C{end+1} = mkCase('重载 P0=0.80',            0.80, 0.80-p0.Ploss, 0.05, 1.00,'avr');
C{end+1} = mkCase('轻载 P0=0.10',            0.10, 0.10-p0.Ploss, 0.05, 1.00,'avr');
C{end+1} = mkCase('硬调差 droop=0.02',       0.50, 0.50-p0.Ploss, 0.02, 1.00,'avr');
C{end+1} = mkCase('负荷偏重 PloadRef=0.60',  0.30, 0.60-p0.Ploss, 0.05, 1.00,'avr');
C{end+1} = mkCase('高电压给定 Uref=1.05',    0.40, 0.40-p0.Ploss, 0.05, 1.05,'avr');
C{end+1} = mkCase('手动励磁',                0.40, 0.40-p0.Ploss, 0.05, 1.00,'manual');

rows = {};
for c=1:numel(C)
    cs = C{c};
    nRef = p0.f0*(1 + cs.droop*cs.P0);
    cfg = struct('nRef',nRef,'droop',cs.droop,'Uref',cs.Uref,'mode',cs.mode, ...
        'tClose',0.02,'enableAutoClose',false,'tEnd',60,'dt',0.005, ...
        'grid',struct('PloadRef',cs.PloadRef));
    r = simulate_finite_grid_connection(p0,cfg);

    settled = r.metrics.Settled;

    % 稳态工作点（末态）
    xstar = [r.delta(end); r.omega_m(end); r.E(end); r.Pm(end); ...
             r.Efd(end); r.omega_g(end); r.vInt(end)];

    % 数值线性化
    g = finite_grid_config(p0, struct('PloadRef',cs.PloadRef));
    f = @(xx) finite_grid_step(p0,g,xx,true);
    A = zeros(7);
    for j=1:7
        e = zeros(7,1); e(j)=1; h=1e-6;
        A(:,j) = (f(xstar+h*e) - f(xstar-h*e))/(2*h);
    end
    if strcmpi(cs.mode,'manual'), idx = 1:6; else, idx = 1:7; end
    ev = eig(A(idx,idx));
    maxReal = max(real(ev));

    % 与解析稳态比较频率
    cfgSS = struct('P0',cs.P0,'droop',cs.droop,'mode',cs.mode, ...
        'grid',struct('PloadRef',cs.PloadRef));
    if strcmpi(cs.mode,'manual'), cfgSS.Efd = p0.exc.EfdFix; end
    S = steady_state_regulation(p0,cfgSS);
    dfMatch = abs(r.metrics.FinalFreq_Hz - S.freq_Hz);

    pass = settled && (maxReal < eigTol) && (dfMatch < freqTol);
    rows{end+1} = mkRow(cs.Name, pass, settled, maxReal, ...
        r.metrics.FinalFreq_Hz, S.freq_Hz, dfMatch);
end

T = struct2table(vertcat(rows{:}));
if verbose
    disp(T);
    fprintf('有限容量动态稳定性校验：%d 项，通过 %d 项。\n',height(T),sum(T.Pass));
end
if any(~T.Pass)
    warning('run_dynamic_stability_check:failed', ...
        '有限容量动态稳定性校验存在 %d 项未通过（共 %d 项），明细见返回值 T。', ...
        sum(~T.Pass),height(T));
end
end

function c = mkCase(name,P0,PloadRef,droop,Uref,mode)
c = struct('Name',string(name),'P0',P0,'PloadRef',PloadRef, ...
    'droop',droop,'Uref',Uref,'mode',mode);
end

function r = mkRow(name,pass,settled,maxReal,fDyn,fSS,dfMatch)
r = struct('Check',string(name),'Pass',logical(pass),'Settled',logical(settled), ...
    'MaxEigReal',maxReal,'FreqDyn_Hz',fDyn,'FreqSS_Hz',fSS,'FreqDiff_Hz',dfMatch);
end
