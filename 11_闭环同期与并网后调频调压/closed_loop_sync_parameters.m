function p=closed_loop_sync_parameters()
% 基准和同步机机电暂态参数
p.f0=50; p.wb=2*pi*p.f0;
p.Sbase_MVA=10; p.Vbase_kV=10.5;
p.H=3.5; p.D=2.0; p.R=0.015; p.X=0.40;
p.Tdo=0.60; p.Ploss=0.015;

% 仿真和初态
p.dt=1e-3; p.tEnd=16;
p.initialVoltage=0.90;
p.initialFrequency=49.6;
p.initialPhaseDeg=-25;
p.initialPm=p.Ploss;
p.initialEfd=p.initialVoltage;

% 实际测量同期条件
p.sync.Umax=0.05;
p.sync.fmax=0.10;
p.sync.phimaxDeg=5.0;
p.sync.holdTime=0.15;

% 并网前调速、追相和励磁
p.pre.KphaseHzPerDeg=0.008;
p.pre.phaseFreqLimitHz=0.20;
p.pre.KpSpeed=25; p.pre.KiSpeed=6;
p.pre.PmMin=0; p.pre.PmMax=0.35; p.pre.Tgov=0.20;
p.pre.KpVoltage=3.0; p.pre.KiVoltage=2.0;
p.pre.EfdMin=0.6; p.pre.EfdMax=1.5; p.pre.Texc=0.12;

% 并网后有功/无功给定和控制
p.post.P0=0.30; p.post.Pstep=0.60; p.post.tPstep=10.0;
p.post.Q0=0.00; p.post.Qstep=0.20; p.post.tQstep=12.0;
p.post.KpP=0; p.post.KiP=0; p.post.droop=0.05;
p.post.PmMin=0; p.post.PmMax=1.20; p.post.Tgov=0.35;
p.post.KpQ=0.5; p.post.KiQ=0.2; p.post.Kv=0.25;
p.post.EfdMin=0.7; p.post.EfdMax=1.5; p.post.Texc=0.20;

% 等值电网（有限容量）参数：并网后系统频率不再是恒定 50 Hz，而由本机一次调频
% 与等值电网频率响应共同决定。PgridRef=PloadRef+Ploss，f=1 时网侧应承担的功率。
p.grid.Xt=0.10;          % 机端到电网节点的电抗 / pu
p.grid.Kgrid=3.0;        % 网侧频率刚度（=1/R_grid）/ (pu/pu)
p.grid.Bgrid=12.0;       % 网侧无功-电压刚度 / (pu/pu)
p.grid.Q0=0.05;          % 网侧无功负荷基准 / pu
p.grid.PloadRef=p.post.P0-p.Ploss;   % 网侧有功负荷基准 / pu
p.grid.PloadQ=0.0;       % 网侧无功负荷增量 / pu
p.grid.Hg=8.0;           % 等值电网转动惯量 / s
p.grid.Dg=0.0;           % 等值电网阻尼系数（频率阻尼由 Kgrid 提供，避免稳态偏置）
p.grid.stiff=false;      % true=无穷大电网（频率锁定）

% 调速器/原动机参数（有限容量动态模型用）
p.gov.nRef=p.f0;         % 转速给定（同步器）/ Hz
p.gov.droop=p.post.droop;% 调差率
p.gov.Tgov=0.10;         % 调速器时间常数 / s（减小以抑制机电振荡相位滞后）
p.gov.KpSpeed=25;        % 并网前调速比例增益
p.gov.PmPreMin=-0.35;    % 并网前允许负功率（制动），否则机器无法减速（追相必需）
p.gov.PmPreMax=0.35;
p.gov.PmMin=0.0; p.gov.PmMax=1.20;

% 励磁系统参数（有限容量动态模型用）
p.exc.mode='avr';        % 'avr' 自动调压 | 'manual' 手动固定励磁
p.exc.Uref=1.00;         % 机端电压给定 / pu
p.exc.EfdFix=1.00;       % 手动方式励磁电势 / pu
p.exc.KpV=3.0; p.exc.KiV=1.5;
p.exc.Texc=0.12;         % 励磁时间常数 / s
p.exc.EfdMin=0.60; p.exc.EfdMax=1.50;

p.enableSpeedControl=true;
p.enableExcitationControl=true;
p.enableAutoClose=true;
end
