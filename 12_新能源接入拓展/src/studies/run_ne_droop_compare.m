function [T, csvFile, pngFile] = run_ne_droop_compare(varargin)
%RUN_NE_DROOP_COMPARE  三档下垂标定对照（Lead 裁决的最终结果表）。
%
%   [T, csvFile, pngFile] = run_ne_droop_compare()
%   [...] = run_ne_droop_compare('PenList',[0.10 0.20],'Verbose',true)
%
%   ==== 研究动机（量纲核对后的结论）====
%   本工程 IBR 的 P–f 下垂实现是 `ΔP = Δw / R_f`（Δw 已是标幺频率偏差）。
%   取 `R_f = 0.05` 即 `1/R_f = 20`：**1% 频偏 → 0.20 pu 出力**，
%   也就是标准定义的「5% 调差率」（5% 频偏 → 100% 出力）。**增益本身是对的。**
%
%   但实跑发现：在**无 AVR + 恒阻抗负荷（P ∝ V²）+ 基态电压仅 0.935 pu**
%   的系统里，标准 5% 调差率参与一次调频会经「电压—负荷」通道形成**正反馈**：
%       频率↓ → 下垂多注入有功 → 电压↑ → 恒阻抗负荷↑ → 频率↓ → …
%   最终停在一个**低频 + 过电压 + 大负荷**的非线性平衡点（不是数值发散：
%   按 P₀V² 估算的负荷与实测发电同量级）。
%
%   **核心结论**：调频下垂必须与**电压控制协调投入**，不能只有 P–f。
%   本函数用三档对照把这个结论定量化：
%     A 档  droop_f=0.05, droop_v=0       标准调频（暴露正反馈）
%     B 档  droop_f=0.05, droop_v=0.05    协调控制（Vref = 母线基态），预期压回 ΔV
%     C 档  droop_f=0.20, droop_v=0       弱调频对照
%
%   ==== 输出 ====
%   CSV: results/08_下垂标定对照/ne_droop_compare.csv（含 valid 分列规则）
%   PNG: .../ne_droop_compare.png（ΔV、max|Δw|、fNadir 三子图 × 两渗透率）

ip = inputParser;
addParameter(ip,'PenList',[0.10 0.20],@(x)isnumeric(x));
addParameter(ip,'Bus',8,@(x)isnumeric(x)&&isscalar(x));
addParameter(ip,'tEnd',5.0,@(x)isnumeric(x)&&isscalar(x));
addParameter(ip,'Verbose',true,@(x)islogical(x)||ismember(x,[0 1]));
parse(ip,varargin{:});
o = ip.Results;
p = ne_parameters();

% 基线母线电压（有效值 pu），用于 ΔV 与 B 档 Vref
base = ne_baseline_measured([]);
Vbase = base.Vbus_pu;

% 三档定义：名称, droop_f, droop_v, 是否用母线基态作 Vref
archs = { 'A_std5pct_dv0',   0.05, 0.00, false; ...
          'B_coord_dv005',    0.05, 0.05, true;  ...
          'C_weak20pct_dv0',  0.20, 0.00, false };

spec = ne_ibr_spec();
ibrOK = isfile(spec.file) && ne_ibr_interface(spec.model).available;
if ~ibrOK
    warning('run_ne_droop_compare:noIBR','新能源模型不可用：%s', ...
        ne_ibr_interface(spec.model).reason);
end

ne_model_reset('IEEE9_NE_Phasor');
ne_model_reset('IEEE9_NE_Phasor_VRE');

subdir = '08_下垂标定对照';
rows = {}; curves = struct('name',{},'pen',{},'t',{},'f',{},'Vb',{});
if o.Verbose
    fprintf('run_ne_droop_compare: %d 档 x %d 渗透率\n', size(archs,1), numel(o.PenList));
end
for ai = 1:size(archs,1)
    aname = archs{ai,1}; df = archs{ai,2}; dv = archs{ai,3}; useBaseVref = archs{ai,4};
    for pen = o.PenList(:)'
        cfg = struct('penetration',pen, 'bus',o.Bus, 'tEnd',o.tEnd, ...
                     'droop',true, 'droopF',df, 'droopV',dv, 'allowNoIBR',true);
        if useBaseVref
            cfg.vRef = base_Vref_for(p, Vbase, spec.buses);
        end
        r = run_ne_case(cfg);
        m = r.metrics;
        if isempty(r.t)
            Vnow = nan(1,6); dV = nan(1,6); dVmax = NaN;
        else
            iE = r.t >= r.t(end)-0.3;
            Vnow = mean(r.Vbus(iE,:),1,'omitnan');
            dV   = Vnow - Vbase;
            dVmax= max(abs(dV),[],'omitnan');
        end
        rows(end+1,:) = { aname, df, dv, useBaseVref, pen, r.dispatch.Pne_total_pu, ...
            m.pSync_pu, m.pIbr_pu, m.pGen_pu, ...
            m.fNadir_pu, m.fNadir_Hz, m.fSteady_pu, m.fSteadyDev_pu, ...
            r.ssCheck.maxSpeedDev_pu, r.ssCheck.maxSpeedSpread_pu, ...
            dVmax, dV(1),dV(2),dV(3),dV(4),dV(5),dV(6), ...
            Vnow(1),Vnow(2),Vnow(3),Vnow(4),Vnow(5),Vnow(6), ...
            m.maxAngleSep_deg, double(r.valid), m.verdict, ...
            strjoin(r.notes,' | ') }; %#ok<AGROW>
        if ~isempty(r.t)
            curves(end+1) = struct('name',aname,'pen',pen,'t',r.t,'f',r.f,'Vb',r.Vbus); %#ok<AGROW>
        end
        if o.Verbose
            fprintf(['  %-16s pen=%.2f : Pne=%.4f Psync=%.4f Pibr=%.4f | ' ...
                'max|dw|=%.3e max|dV|=%.4f fNadir=%.5f | %s%s\n'], ...
                aname, pen, r.dispatch.Pne_total_pu, m.pSync_pu, m.pIbr_pu, ...
                r.ssCheck.maxSpeedDev_pu, dVmax, m.fNadir_pu, m.verdict, ...
                tern(r.valid,'',' [INVALID]'));
        end
    end
end

T = cell2table(rows,'VariableNames', ...
    {'arch','droop_f','droop_v','vref_baseline','penetration','Pne_total_pu', ...
     'Psync_pu','Pibr_pu','Pgen_total_pu', ...
     'fNadir_pu','fNadir_Hz','fSteady_pu','fSteadyDev_pu', ...
     'maxAbsDw_pu','maxSpeedSpread_pu','maxAbsDV_pu', ...
     'dV_Bus4','dV_Bus5','dV_Bus6','dV_Bus7','dV_Bus8','dV_Bus9', ...
     'V_Bus4','V_Bus5','V_Bus6','V_Bus7','V_Bus8','V_Bus9', ...
     'maxAngleSep_deg','valid','verdict','notes'});

% 只有 valid==1 进主 CSV；非法行单列（团队统一规则）
validN = ne_col(T,'valid');
Tvalid = T(logical(validN),:);
Tinvalid = T(~logical(validN),:);
csvFile = ne_write_csv(Tvalid, subdir, 'ne_droop_compare');
if ~isempty(Tinvalid)
    ne_write_csv(Tinvalid, subdir, 'ne_droop_compare_invalid');
end
if isempty(Tvalid)
    warning('run_ne_droop_compare:noValidRows', ...
        ['三档对照中没有任何工况通过稳态门控（主 CSV 只有表头）。' ...
         '这本身是结论：标准调频下垂在该系统里无法收敛到合格稳态。']);
    pngFile = '';
else
    pngFile = plot_compare(curves, Tvalid, subdir);
end
if o.Verbose
    fprintf('\n主 CSV（仅 valid）：%s\n', csvFile);
    if ~isempty(pngFile), fprintf('PNG：%s\n', pngFile); end
    if ~isempty(Tinvalid)
        fprintf('未通过门控 %d 行 -> ne_droop_compare_invalid.csv\n', height(Tinvalid));
    end
end
end

% ==================================================================
function vr = base_Vref_for(p, Vbase, buses)
%BASE_VREF_FOR 取各接入母线的基态电压作为 Q–V 下垂参考（pu，有效值）。
allBus = [4 5 6 7 8 9];
vr = nan(1,numel(buses));
for k = 1:numel(buses)
    idx = find(allBus == buses(k),1);
    if ~isempty(idx) && numel(Vbase) >= idx && isfinite(Vbase(idx))
        vr(k) = Vbase(idx);
    else
        vr(k) = p.ctrl.Vref;
    end
end
end

% ==================================================================
function pngFile = plot_compare(curves, T, subdir)
f = ne_figure('下垂标定对照');
names = unique(T.arch,'stable');
mk = {'o-','s-','^-'};
pens = unique(ne_col(T,'penetration'));

% 子图1：max|ΔV| vs 渗透率
ax1 = subplot(1,3,1); hold(ax1,'on'); grid(ax1,'on');
for i = 1:numel(names)
    sel = strcmp(T.arch, names{i});
    xv = ne_col(T,'penetration'); xv = xv(sel);
    yv = ne_col(T,'maxAbsDV_pu'); yv = yv(sel);
    [xv,io] = sort(xv);
    plot(ax1, xv, yv(io), mk{min(i,numel(mk))}, 'LineWidth',1.6, 'MarkerSize',7, ...
        'DisplayName', strrep(names{i},'_','\_'));
end
xlabel(ax1,'渗透率'); ylabel(ax1,'max|\DeltaV| / pu');
title(ax1,'稳态电压偏离基态'); legend(ax1,'Location','best');

% 子图2：max|Δw| vs 渗透率
ax2 = subplot(1,3,2); hold(ax2,'on'); grid(ax2,'on');
for i = 1:numel(names)
    sel = strcmp(T.arch, names{i});
    xv = ne_col(T,'penetration'); xv = xv(sel);
    yv = ne_col(T,'maxAbsDw_pu'); yv = yv(sel);
    [xv,io] = sort(xv);
    semilogy(ax2, xv, max(yv(io),1e-12), mk{min(i,numel(mk))}, 'LineWidth',1.6, 'MarkerSize',7, ...
        'DisplayName', strrep(names{i},'_','\_'));
end
yline(ax2, 5e-3, 'r--', 'LineWidth',1.2, 'DisplayName','门限 5e-3');
xlabel(ax2,'渗透率'); ylabel(ax2,'max|w-1| / pu');
title(ax2,'稳态频率偏差'); legend(ax2,'Location','best');

% 子图3：频率曲线（每档每渗透率一条）
ax3 = subplot(1,3,3); hold(ax3,'on'); grid(ax3,'on');
for i = 1:numel(names)
    for j = 1:numel(pens)
        idx = find(strcmp({curves.name},names{i}) & [curves.pen]==pens(j),1);
        if isempty(idx), continue; end
        plot(ax3, curves(idx).t, curves(idx).f, mk{min(i,numel(mk))}, 'LineWidth',1.2, ...
            'DisplayName', sprintf('%s pen=%.2f', strrep(names{i},'_','\_'), pens(j)));
    end
end
xlabel(ax3,'时间 / s'); ylabel(ax3,'系统频率 / pu');
title(ax3,'系统频率（G2 平衡机转速）'); legend(ax3,'Location','best','FontSize',7);

sgtitle('三档下垂标定对照：A 标准5%调频 / B 协调控制 / C 弱调频');
pngFile = fullfile(ne_results_dir(subdir),'ne_droop_compare.png');
exportgraphics(f, pngFile, 'Resolution',180);
close(f);
end

function s = tern(c,a,b)
if c, s=a; else, s=b; end
end
