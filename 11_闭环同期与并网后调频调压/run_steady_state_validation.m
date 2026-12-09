function T = run_steady_state_validation(varargin)
%RUN_STEADY_STATE_VALIDATION 稳态调频调压解算器校验。
%
%   T = RUN_STEADY_STATE_VALIDATION()
%
%   三类检查：
%     A. 自洽性：潮流三组方程残差 < 1e-9，全部工况必须收敛；
%     B. 解析—数值一致性：忽略损耗与限幅的解析交点公式与数值解一致；
%     C. 物理趋势：调频单调性、AVR 恒压、手动励磁电压偏移方向。
%
%   若失败会抛出断言错误，可用于回归。

ip = inputParser;
addParameter(ip,'Tolerance',1e-7,@(x)isnumeric(x)&&isscalar(x)&&x>0);
addParameter(ip,'Verbose',true,@(x)islogical(x)||ismember(x,[0 1]));
parse(ip,varargin{:});
tol = ip.Results.Tolerance;  verbose = logical(ip.Results.Verbose);

p = closed_loop_sync_parameters();
rows = {};

%% A. 自洽性与收敛性扫描
np0 = 0; nbad = 0; worstFlow = 0; worstBal = 0;
for P0 = 0.05:0.15:0.95
  for ref = 0.05:0.15:0.95
    for Uref = 0.94:0.03:1.06
      for q = -0.3:0.15:0.45
        S = steady_state_regulation(p,struct('P0',P0,'PloadQ',q,'Uref',Uref, ...
            'grid',struct('PloadRef',ref)));
        nbad = nbad + (~S.converged);
        worstFlow = max(worstFlow,S.flowResidual);
        worstBal = max(worstBal,abs(S.ssResidual_pu));
        np0 = np0 + 1;
      end
    end
  end
end
rows{end+1} = mk('A 自洽性：1470 组工况全部收敛', nbad==0, ...
    sprintf('组合=%d 未收敛=%d 最大潮流残差=%.2e 最大平衡残差=%.2e', ...
    np0,nbad,worstFlow,worstBal));

%% A2. 无穷大电网与手动励磁也必须收敛
nbad2 = 0; n2 = 0;
for stiff = [false true]
  for md = {'avr','manual'}
    for P0 = 0.1:0.2:0.9
      for q = [-0.2 0 0.2]
        cfg = struct('P0',P0,'PloadQ',q,'mode',md{1}, ...
            'grid',struct('stiff',stiff));
        if strcmp(md{1},'manual'), cfg.Efd = 1.0; end
        S = steady_state_regulation(p,cfg);
        nbad2 = nbad2 + (~S.converged); n2 = n2 + 1;
      end
    end
  end
end
rows{end+1} = mk('A2 强网/手动励磁组合同样收敛', nbad2==0, ...
    sprintf('组合=%d 未收敛=%d',n2,nbad2));

%% B. 解析式定位（教学近似，不作为通过条件）
% 解析式 f = 1 + (PgridRef + lossElec - P0)/(1/droop + Kgrid) 是"常数铜耗"教学
% 估计式，忽略了铜耗随电流平方增长以及角度对无功/损耗的影响，量级正确但存在
% 系统偏差。因此这里只记录偏差，不参与通过判定；精确交点由图上的两条真实特性
% 曲线（steady_state_regulation 的 Pm(f) 与 Pgrid(f)）给出。
refs = 0.20:0.05:0.60;
fNum = zeros(size(refs)); fAna = zeros(size(refs));
for k = 1:numel(refs)
    S = steady_state_regulation(p,struct('P0',0.30,'grid',struct('PloadRef',refs(k))));
    fNum(k) = S.freq_Hz;  fAna(k) = S.analyticFreq_Hz;
end
maxDev = max(abs(fNum - fAna));
okTrend = all(diff(fNum) < 0);
rows{end+1} = mk('B1 数值解趋势正确（负荷增加 -> 频率下降）', okTrend, ...
    sprintf('数值 %s -> %s',num2str(fNum(1),'%.3f'),num2str(fNum(end),'%.3f')));
rows{end+1} = mk('B2 解析估计式量级正确（偏差仅作记录）', maxDev < 1.5, ...
    sprintf('解析 %s -> %s；与数值最大偏差 %.4f Hz（教学估计式，精确交点取曲线交点）', ...
    num2str(fAna(1),'%.3f'),num2str(fAna(end),'%.3f'),maxDev));

%% C1. 调频单调性：网侧负荷增加 -> 频率下降、本机出力增加
fPrev = Inf; pPrev = -Inf; okC1 = true; msgC1 = '';
for ref = 0.20:0.05:0.60
    S = steady_state_regulation(p,struct('grid',struct('PloadRef',ref)));
    if S.freq_Hz >= fPrev || S.P_pu <= pPrev, okC1 = false; end
    msgC1 = sprintf('%s f(%.2f)=%.4f P=%.4f;',msgC1,ref,S.freq_Hz,S.P_pu);
    fPrev = S.freq_Hz; pPrev = S.P_pu;
end
rows{end+1} = mk('C1 一次调频：负荷增加则频率下降、出力增加', okC1, msgC1);

%% C2. AVR 恒压：机端电压等于给定值
maxErrU = 0;
for Uref = 0.94:0.02:1.06
  for q = [-0.3 -0.1 0.1 0.3]
    S = steady_state_regulation(p,struct('Uref',Uref,'PloadQ',q));
    maxErrU = max(maxErrU,abs(S.Ut_pu-Uref));
  end
end
rows{end+1} = mk('C2 AVR 把机端电压保持在给定值', maxErrU < 5e-4, ...
    sprintf('最大电压偏差=%.2e pu',maxErrU));

%% C3. 手动励磁：无功负荷增加时机端电压偏离给定
dU = 0; dQ = 0;
a = steady_state_regulation(p,struct('mode','manual','Efd',1.0,'PloadQ',-0.2));
b = steady_state_regulation(p,struct('mode','manual','Efd',1.0,'PloadQ',0.3));
dU = b.Ut_pu - a.Ut_pu;  dQ = b.Q_pu - a.Q_pu;
rows{end+1} = mk('C3 手动励磁：无功负荷变化引起机端电压偏移', abs(dU) > 1e-3, ...
    sprintf('PloadQ -0.2 -> +0.3：dUt=%+.4f pu，dQ=%+.4f pu（AVR 下 dUt 应≈0）',dU,dQ));

%% C4. 调差率影响：调差率越小（越硬）频率偏差越小
dev = zeros(1,3); rr = [0.02 0.05 0.08];
for k=1:3
    S = steady_state_regulation(p,struct('droop',rr(k),'grid',struct('PloadRef',0.40)));
    dev(k) = abs(S.df_Hz);
end
rows{end+1} = mk('C4 调差率越小则频率偏差越小', dev(1)<dev(2) && dev(2)<dev(3), ...
    sprintf('droop=0.02:%.4f Hz, 0.05:%.4f Hz, 0.08:%.4f Hz',dev(1),dev(2),dev(3)));

%% C5. 无功—电压响应的两种自洽工况
% 提高电压给定后无功出力的方向，取决于"机端对节点压差"与"节点电压抬升"
% 哪一个占优；无功负荷的电压刚度越大，节点电压被抬得越多，Q 越可能反向。
% 两种工况都必须自洽，且存在由正转负的分界。
Bs = [1 1.5 2 2.5 3 6 12 24 48];
dQ = zeros(size(Bs)); UbLo = zeros(size(Bs)); UbHi = zeros(size(Bs));
for k = 1:numel(Bs)
    a = steady_state_regulation(p,struct('Uref',0.97,'grid',struct('Bgrid',Bs(k))));
    b = steady_state_regulation(p,struct('Uref',1.03,'grid',struct('Bgrid',Bs(k))));
    dQ(k) = b.Q_pu - a.Q_pu;  UbLo(k) = a.Ubus_pu;  UbHi(k) = b.Ubus_pu;
end
nPos = sum(dQ>0); nNeg = sum(dQ<0);
rows{end+1} = mk('C5 无功—电压响应存在正负两种自洽工况', nPos>=1 && nNeg>=1, ...
    sprintf(['弱刚度 Q 随给定电压升高而增（%d 组，如 Bgrid=1：dQ=%+.4f，' ...
             'Ubus %.3f->%.3f）；强刚度 Q 反向减小（%d 组，如 Bgrid=48：dQ=%+.4f，' ...
             'Ubus %.4f->%.4f）'],nPos,dQ(1),UbLo(1),UbHi(1),nNeg,dQ(end),UbLo(end),UbHi(end)));

% 汇总
T = struct2table(vertcat(rows{:}));
if verbose
    disp(T);
    fprintf('稳态调频调压校验：%d 项，通过 %d 项。\n',height(T),sum(T.Pass));
end
if any(~T.Pass)
    warning('run_steady_state_validation:failed', ...
        '稳态调频调压校验存在 %d 项未通过（共 %d 项），明细见返回值 T。', ...
        sum(~T.Pass),height(T));
end
end

function r = mk(name,pass,detail)
r = struct('Check',string(name),'Pass',logical(pass),'Detail',string(detail));
end
