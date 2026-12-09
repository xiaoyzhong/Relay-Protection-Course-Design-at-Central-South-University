function [P_load_pu, Q_load_pu] = ne_load_estimate(p, Vbus_pu, buses)
%NE_LOAD_ESTIMATE  由实测母线电压估计负荷有功/无功（相量模型的负荷是
%   三相对称 **恒阻抗** 负荷：`LoadType = constant Z`，功率按 V^2 折算）。
%
%   [P_load, Q_load] = ne_load_estimate(p, Vbus_pu, buses)
%
%   输入：
%     Vbus_pu  n x numel(buses) 的 230 kV 母线线电压幅值 / pu
%     buses    与 Vbus_pu 列对应的母线号
%   输出：n x 1 的 P/Q 估计值 / pu（100 MVA 基准）
%
%   计算式：对每个负荷母线 b，P_b = P_b0 * V_b^2，Q_b = Q_b0 * V_b^2，
%   其中 P_b0/Q_b0 为 p.loads 给出的额定值（pu@100MVA），V_b 取实测电压。
%   这条式子是"恒阻抗负荷"的定义式，可直接从 p.loads + 实测电压复算。

n = size(Vbus_pu,1);
P_load_pu = zeros(n,1);
Q_load_pu = zeros(n,1);
for k = 1:numel(buses)
    b = buses(k);
    % p.loads 的列：(1) 母线号 (2) 有功 / W (3) 无功 / var
    idx = find(p.loads(:,1) == b, 1);
    if isempty(idx), continue; end
    P0 = p.loads(idx,2)/p.Sbase;
    Q0 = p.loads(idx,3)/p.Sbase;
    V  = Vbus_pu(:,k);
    V(~isfinite(V)) = NaN;
    P_load_pu = P_load_pu + P0 * V.^2;
    Q_load_pu = Q_load_pu + Q0 * V.^2;
end
end
