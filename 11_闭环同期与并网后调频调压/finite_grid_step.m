function [dx, ctrl] = finite_grid_step(p, g, x, closed)
%FINITE_GRID_STEP 有限容量等值电网"并网全过程"7 状态导数（供 RK4 使用）。
%
%   [dx, ctrl] = FINITE_GRID_STEP(p, g, x, closed)
%
%   x = [delta; omega_m; E; Pm; Efd; omega_g; vInt]
%     delta   本机相对电网节点的功角 / rad（即同步表所指示的相角差）
%     omega_m 本机转速 / pu
%     E       暂态电势 / pu
%     Pm      机械（气隙）功率 / pu
%     Efd     励磁电势 / pu
%     omega_g 等值电网转速 / pu
%     vInt    AVR 电压积分器状态
%
%   控制器按 closed 与 p.gov / p.exc 从状态直接给出，不进状态量：
%     并网前：调速器把频率拉向 nRef；励磁比例调节把机端电压拉向 Uref。
%     并网后：调速器为纯下垂 Pm = P0 - (omega_m-1)/droop，P0 由转速给定 nRef 决定；
%             励磁在 AVR 下为电压 PI，在 manual 下固定为 EfdFix。
%
%   功率与符号约定：
%     电流由发电机流向电网节点，I = (E'∠delta - Ubus)/(R + j(X+Xt))；
%     气隙功率 Sgen = E'∠delta * conj(I)，取 PeGap = real(Sgen) 驱动转子与等值电网。
%     稳态时 PeGap = Pm = Pgrid，因此动态稳态与 steady_state_regulation.m 的解析
%     工作点一致（频率残差 ~1e-11，见 run_dynamic_stability_check.m）。
%     注意 delta > 0 对应发电，与 steady_state_regulation.m 输出的功角符号相反
%     （该解析解算器采用"电流流入发电机"的约定）。
%     等值电网按"随频率增载的负荷"处理（Pgrid 随 omega_g 上升而增大），
%     故 domega_g 中 PeGap 为正、Pgrid 为负；若反号会把负荷当发电机，导致正反馈发散。

delta = x(1); omega_m = x(2); E = x(3); Pm = x(4); Efd = x(5);
omega_g = x(6); vInt = x(7);

el = fgElectrical(delta, E, omega_g, closed);
[c, dvInt] = fgControl(el, omega_m, vInt, closed);

ddelta   = p.wb * (omega_m - omega_g);
% 阻尼绕组转矩正比于"滑差"（相对电网转速），稳态 omega_m=omega_g 时为零，
% 不会在频率偏移工况引入虚假稳态偏置。断路器打开时无电磁耦合，故无此项。
if closed
    domega_m = (Pm - el.PeGap - p.D*(omega_m-omega_g)) / (2*p.H);
else
    domega_m = Pm / (2*p.H);        % 孤立运行：只由调速器/原动机决定转速
end
dE       = (Efd - E) / p.Tdo;
dPm      = (c.pmCmd - Pm) / p.gov.Tgov;
dEfd     = (c.efdCmd - Efd) / p.exc.Texc;
if closed
    % 等值电网视为"随频率增载的负荷"（与 steady_state_regulation 的
    % Pgrid(f)=PgridRef+Kgrid(f-1) 一致）：并网功率 PeGap 驱动电网，负荷 Pgrid 阻尼。
    % 稳态 PeGap=Pgrid，与解析工作点一致，且不产生正反馈。
    domega_g = (el.PeGap - el.Pgrid - g.Dg*(omega_g-1)) / (2*g.Hg);
else
    domega_g = 0;
end

dx = [ddelta; domega_m; dE; dPm; dEfd; domega_g; dvInt];

if nargout > 1
    ctrl = c;
    ctrl.el = el;
end

% ------------------------------------------------------------------
    function el = fgElectrical(delta, E, omega_g, closed)
        el = struct('PeGap',0,'Pbus',0,'Qe',0,'I',0,'Ut',E, ...
            'Qload', g.Q0 + g.PloadQ, 'Pgrid',0,'lossElec',0);
        if ~closed, return; end
        Xtot = p.X + g.Xt;
        if Xtot <= 0, Xtot = 1e-6; end
        Zt = p.R + 1j*Xtot;
        Eg = E * exp(1j*delta);
        Iflow = (Eg - 1.0) / Zt;      % 由发电机流出至电网节点
        Sgen  = Eg * conj(Iflow);     % 发电机气隙功率（稳态时等于 Pm 与电网负荷）
        el.PeGap = real(Sgen);        % 驱动转子/等值电网的有功
        el.Pbus  = real(Sgen);        % 显示用有功（正=发出）
        el.Qe    = imag(Sgen);        % 显示用无功（正=过励发出感性无功）
        el.I    = abs(Iflow);
        el.Ut   = abs(Eg - 1j*p.X*Iflow);     % 机端电压
        el.lossElec = abs(Iflow)^2 * p.R;
        el.Pgrid    = min(max(g.PgridRef + g.Kgrid*(omega_g-1), ...
                              g.PgridMin), g.PgridMax);
    end

    function [c, dvInt] = fgControl(el, omega_m, vInt, closed)
        if ~closed
            speedError = p.gov.nRef/p.f0 - omega_m;
            pmCmd  = p.gov.KpSpeed * speedError;
            pmCmd  = min(max(pmCmd, p.gov.PmPreMin), p.gov.PmPreMax);
            efdCmd = p.exc.Uref + p.exc.KpV*(p.exc.Uref - el.Ut);
            dvInt  = 0;
            P0 = NaN;
        else
            P0 = (p.gov.nRef/p.f0 - 1) / p.gov.droop;
            pmCmd = P0 - (omega_m-1) / p.gov.droop;
            pmCmd = min(max(pmCmd, p.gov.PmMin), p.gov.PmMax);
            if strcmp(p.exc.mode,'manual')
                efdCmd = p.exc.EfdFix;
                dvInt = 0;
            else
                vErr = p.exc.Uref - el.Ut;
                efdCmd = p.exc.Uref + p.exc.KpV*vErr + p.exc.KiV*vInt;
                dvInt = vErr;
            end
        end
        efdCmd = min(max(efdCmd, p.exc.EfdMin), p.exc.EfdMax);
        c = struct('pmCmd',pmCmd,'efdCmd',efdCmd,'P0',P0);
    end
end
