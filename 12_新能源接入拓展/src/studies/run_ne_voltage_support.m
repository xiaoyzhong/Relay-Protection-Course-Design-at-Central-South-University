function [T, csvFile, pngFile] = run_ne_voltage_support(varargin)
%RUN_NE_VOLTAGE_SUPPORT  无功—电压（Q–V）支撑研究。
%
%   [T, csvFile, pngFile] = run_ne_voltage_support()
%   [...] = run_ne_voltage_support('Bus',8,'DroopVList',[0 0.02 0.05 0.10],'Verbose',true)
%
%   ==== 研究内容 ====
%   扫描 IBR 的**无功—电压下垂系数 R_v**（p.ctrl.droop_v 的倍数）与**电压参考
%   给定 V_ref**，记录稳态下 6 条 230 kV 母线的电压分布与 IBR 无功出力。
%   另外包含一个**吸收无功**算例（qRef < 0），验证 IBR 既能发无功也能吸无功。
%
%   扫描组合（默认）：
%     1) R_v = 0（下垂退出），V_ref = p.ctrl.Vref        —— 基准形态
%     2) R_v = 0.02 / 0.05 / 0.10，V_ref = p.ctrl.Vref
%     3) R_v = 0.05，V_ref = 1.00 / 1.02 / 1.04（抬高电压给定）
%     4) R_v = 0.05，qRef = -0.10 pu（IBR 吸收无功）
%   每一行结果都带 valid 标志（未通过初始稳态门控的工况不进趋势图）。
%
%   ==== 输出 ====
%   CSV: results/05_无功调压与电压支撑/ne_voltage_support.csv
%       列：case, droopV, vRef, qRef_pu, Vbus4..Vbus9_pu, Vmin/Vmax/Vmean,
%           ibrQ_pu, fSteady_pu, valid, verdict
%   PNG: .../ne_voltage_support_profile.png   各算例的 6 母线电压分布
%   PNG: .../ne_voltage_support_trend.png     Vmin/Vmax vs 下垂系数

ip = inputParser;
addParameter(ip,'Bus',8,@(x)isnumeric(x)&&isscalar(x));
addParameter(ip,'Penetration',0.20,@(x)isnumeric(x)&&isscalar(x));
addParameter(ip,'DroopVList',[],@(x)isnumeric(x));
addParameter(ip,'VrefList',[],@(x)isnumeric(x));
addParameter(ip,'tEnd',5.0,@(x)isnumeric(x)&&isscalar(x));
addParameter(ip,'Verbose',true,@(x)islogical(x)||ismember(x,[0 1]));
parse(ip,varargin{:});
o = ip.Results;
p = ne_parameters();

spec = ne_ibr_spec();
ibrOK = isfile(spec.file) && ne_ibr_interface(spec.model).available;
if ~isempty(o.DroopVList), dv = o.DroopVList; else, dv = [0 0.02 0.05 0.10]; end
if ~isempty(o.VrefList),  vr = o.VrefList;  else, vr = p.ctrl.Vref; end
if ~ibrOK
    warning('run_ne_voltage_support:noIBR', ...
        ['新能源模型不可用（%s），本函数将只跑"无 IBR"参考算例。\n  原因：%s'], ...
        spec.file, ne_ibr_interface(spec.model).reason);
end

% 组装算例表：{名称, 是否用IBR, droopV, vRef, qRef}
% 关键：useIBR=false 的算例必须保持 penetration=0，否则会跑成一个
% "同步机减发但 IBR 出力为 0"的不合法工况（既不是无 IBR，也不是有 IBR）。
cases = {};
if ibrOK
    cases(end+1,:) = {'noIBR', false, 0, p.ctrl.Vref, 0};
    for k = 1:numel(dv)
        cases(end+1,:) = {sprintf('droopV_%.3f',dv(k)), true, dv(k), p.ctrl.Vref, 0}; %#ok<AGROW>
    end
    for k = 1:numel(vr)
        cases(end+1,:) = {sprintf('Vref_%.3f',vr(k)), true, p.ctrl.droop_v, vr(k), 0}; %#ok<AGROW>
    end
    cases(end+1,:) = {'Q_absorb_0p10', true, p.ctrl.droop_v, p.ctrl.Vref, -0.10};
else
    cases(end+1,:) = {'noIBR', false, 0, p.ctrl.Vref, 0};
end

subdir = '05_无功调压与电压支撑';
rows = {}; prof = [];
% 从磁盘干净模型开始（避免上次运行的内存装配块污染本次结果）
ne_model_reset('IEEE9_NE_Phasor');
ne_model_reset('IEEE9_NE_Phasor_VRE');
if o.Verbose
    fprintf('run_ne_voltage_support: %d 个算例\n', size(cases,1));
end
% 每个算例独立跑：单个算例失败不应中断整轮（分项独立原则）
for ci = 1:size(cases,1)
    cname = cases{ci,1}; useIBR = cases{ci,2};
    dV = cases{ci,3}; vR = cases{ci,4}; qR = cases{ci,5};
    cfg = struct('penetration',0, 'droopV',dV, 'vRef',vR, 'qRef',qR, ...
                 'droop',true, 'tEnd',o.tEnd, 'allowNoIBR',true, 'bus',o.Bus);
    if useIBR, cfg.penetration = o.Penetration; end
    r = run_ne_case(cfg);
    if isempty(r.t)
        Vb = nan(1,6);
    else
        iE = r.t >= r.t(end)-0.3;
        Vb = mean(r.Vbus(iE,:),1,'omitnan');
    end
    m = r.metrics;
    note = strjoin(r.notes,' | ');
    if isempty(note), note = 'ok'; end
    rows(end+1,:) = { cname, dV, vR, qR, Vb(1),Vb(2),Vb(3),Vb(4),Vb(5),Vb(6), ...
        min(Vb), max(Vb), mean(Vb,'omitnan'), m.ibrSteadyQ_pu, m.fSteady_pu, ...
        double(r.valid), m.verdict, note }; %#ok<AGROW>
    prof(end+1,:) = Vb; %#ok<AGROW>
    if o.Verbose
        fprintf('  %-16s Rv=%.3f Vref=%.3f Qref=%+.2f : V=[%s] Q_ibr=%+.4f %s%s\n', ...
            cname, dV, vR, qR, num2str(Vb,'%.4f '), m.ibrSteadyQ_pu, ...
            m.verdict, tern(r.valid,'',' [INVALID]'));
    end
end

T = cell2table(rows,'VariableNames', ...
    {'case','droopV','vRef','qRef_pu','Vbus4_pu','Vbus5_pu','Vbus6_pu', ...
     'Vbus7_pu','Vbus8_pu','Vbus9_pu','Vmin_pu','Vmax_pu','Vmean_pu', ...
     'ibrQ_pu','fSteady_pu','valid','verdict','notes'});

% ==== 只有 valid==1 的行进主趋势 CSV（团队统一规则）====
% prof 也必须同步过滤，否则 PNG 会把非法算例画进电压分布图。
validN = ne_col(T,'valid');
Tvalid   = T(logical(validN), :);
Tinvalid = T(~logical(validN), :);
profValid = prof(logical(validN), :);
csvFile = ne_write_csv(Tvalid, subdir, 'ne_voltage_support');
if ~isempty(Tinvalid)
    ne_write_csv(Tinvalid, subdir, 'ne_voltage_support_invalid');
    warning('run_ne_voltage_support:invalidRows', ...
        '有 %d/%d 个算例未通过稳态门控，已写入 ne_voltage_support_invalid.csv', ...
        height(Tinvalid), height(T));
end
if isempty(Tvalid)
    warning('run_ne_voltage_support:noValidRows', ...
        '没有任何算例通过初始稳态门控：主 CSV 只有表头，这是阶段性结果，不是"通过"。');
    pngFile = '';
else
    pngFile = plot_profile(profValid, Tvalid, subdir);
end
plot_trend(Tvalid, subdir, ibrOK);

if o.Verbose
    fprintf('\n结果文件：\n  %s\n  %s\n', csvFile, pngFile);
end
end

% ==================================================================
function pngFile = plot_profile(prof, T, subdir)
f = ne_figure('电压分布');
buses = [4 5 6 7 8 9];
hold on; grid on;
mk = {'o-','s-','^-','d-','v-','>-','<-','p-'};
for k = 1:size(prof,1)
    plot(buses, prof(k,:), mk{min(k,numel(mk))}, 'LineWidth',1.5, ...
        'MarkerSize',7, 'DisplayName', strrep(T.case{k},'_','\_'));
end
yline(1.0,'k:','LineWidth',1.1,'DisplayName','1.0 pu');
% 注意：Vmin_pu 是"每个算例一个标量"，长度 = 算例数，与 6 条母线不对应，
% 不能直接 plot(buses, T.Vmin_pu)（会报"向量长度必须相同"）。
xlabel('230 kV 母线号'); ylabel('稳态母线电压 / pu');
title('无功—电压支撑：6 条 230 kV 母线电压分布');
xticks(buses); legend('Location','eastoutside');
pngFile = fullfile(ne_results_dir(subdir),'ne_voltage_support_profile.png');
exportgraphics(f, pngFile, 'Resolution',180);
close(f);
end

% ==================================================================
function plot_trend(T, subdir, ibrOK)
if ~ibrOK, return; end
S = T(T.valid & T.droopV >= 0 & abs(T.qRef_pu) < 1e-9 & abs(T.vRef - 1.0) < 0.005, :);
if isempty(S), return; end
[u,~,g] = unique(S.droopV);
vmin = accumarray(g, S.Vmin_pu, [], @mean);
vmax = accumarray(g, S.Vmax_pu, [], @mean);
vmea = accumarray(g, S.Vmean_pu, [], @mean);
f = ne_figure('电压趋势');
plot(u, vmin, 'o-','LineWidth',1.6); hold on; grid on;
plot(u, vmea, 's-','LineWidth',1.6);
plot(u, vmax, '^-','LineWidth',1.6);
xlabel('无功—电压下垂系数 R_v / pu'); ylabel('稳态母线电压 / pu');
title('母线电压随 Q–V 下垂系数变化（V_{ref} = 1.0 pu）');
legend('V_{min}','V_{mean}','V_{max}','Location','best');
pngFile = fullfile(ne_results_dir(subdir),'ne_voltage_support_trend.png');
exportgraphics(f, pngFile, 'Resolution',180);
close(f);
end

function s = tern(c,a,b)
if c, s=a; else, s=b; end
end
