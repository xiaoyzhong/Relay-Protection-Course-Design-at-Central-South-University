function [T, csvFile, pngFile] = run_ne_penetration_scan(varargin)
%RUN_NE_PENETRATION_SCAN  渗透率 × 接入位置扫描。
%
%   [T, csvFile, pngFile] = run_ne_penetration_scan()
%   [...] = run_ne_penetration_scan('Verbose',true,'ClearTime',0.10)
%
%   ==== 渗透率如何落实（必须写清）====
%   渗透率**只用守恒口径**（团队统一决定，见 ne_parameters.m 与文档）：
%       P_ne_total = penetration * P_sync_baseline_measured
%   其中 P_sync_baseline_measured = 1.6377 pu@100 MVA（= p.baseline.totalPsync_pu，
%   实测动态稳态三机总出力：G1 −0.0207、G2 +1.0512、G3 +0.6072）。
%   然后同步机按 **G3 → G2 → G1** 优先减发等量有功，使
%       ΣP_sync + P_ne ≈ 基线 ΣP_sync
%   从而保证存在稳态（否则只注入不减发会让系统持续加速，"频率最低点/稳态
%   频率偏差/CCT"这些指标全部失去意义）。装机口径（渗透率 × 570 MVA）只在
%   文档里给出对照，**不进入本扫描**。
%
%   ==== 研究内容 ====
%   对每个接入母线（p.neBusCandidates = [5 6 8]）× 每个渗透率
%   （p.nePenetrationList = [0 .10 .20 .30 .40]），在固定故障
%   （Bus5 三相短路，持续时间 ClearTime，默认 0.10 s）下记录：
%     最大功角差 maxAngleSep、频率最低点 fNadir、稳态电压 Vbus（6 条母线）、
%     稳态频率、IBR 出力、以及初始稳态门控是否通过（valid）。
%
%   ==== 输出 ====
%   CSV: results/06_渗透率与接入位置/ne_penetration_scan.csv
%   PNG: .../ne_penetration_scan_trend.png   三张子图：maxAngleSep / fNadir /
%        Vmean 随渗透率变化（每个接入母线一条曲线）
%   说明：潮流不收敛/仿真失败/未通过稳态门控的工况一律 valid=0 且 notes 里
%   写明原因，绝不以 0 值或 NaN 静默混入趋势。

ip = inputParser;
addParameter(ip,'ClearTime',0.10,@(x)isnumeric(x)&&isscalar(x));
addParameter(ip,'Bus',5,@(x)isnumeric(x)&&isscalar(x));   % 故障母线
addParameter(ip,'Type','pv',@(x)ischar(x)||isstring(x));
addParameter(ip,'tEnd',4.0,@(x)isnumeric(x)&&isscalar(x));
addParameter(ip,'Verbose',true,@(x)islogical(x)||ismember(x,[0 1]));
parse(ip,varargin{:});
o = ip.Results;
p = ne_parameters();

spec = ne_ibr_spec();
ibrOK = isfile(spec.file) && ne_ibr_interface(spec.model).available;
if ~ibrOK
    warning('run_ne_penetration_scan:noIBR', ...
        ['新能源模型不可用（%s）。\n  原因：%s\n' ...
         '  本扫描的所有渗透率 > 0 工况都会被标记为 invalid 并写入 CSV（不静默跳过）。'], ...
        spec.file, ne_ibr_interface(spec.model).reason);
end

subdir = '06_渗透率与接入位置';
rows = {};
% 从磁盘干净模型开始（避免上次运行的内存装配块污染本次结果）
ne_model_reset('IEEE9_NE_Phasor');
ne_model_reset('IEEE9_NE_Phasor_VRE');
if o.Verbose
    fprintf('run_ne_penetration_scan: %d 接入母线 x %d 渗透率, 故障 Bus%d 持续 %.3f s\n', ...
        numel(p.neBusCandidates), numel(p.nePenetrationList), o.Bus, o.ClearTime);
end
for bus = p.neBusCandidates
    for pen = p.nePenetrationList
        cfg = struct('penetration',pen, 'bus',bus, 'type',char(o.Type), ...
                     'fault',true, 'clearTime',o.ClearTime, 'tEnd',o.tEnd, ...
                     'allowNoIBR',true, 'droop',true);
        r = run_ne_case(cfg);
        m = r.metrics;
        % 防御：run_ne_case 可能因为模型缺失等原因返回空结果（t=[]），
        % 此时不能索引 r.t(end)，必须把 invalid 与原因写进 CSV，
        % 而不是让整个扫描崩掉（崩溃会让"缺失被当成没有结果"）。
        if isempty(r.t)
            Vb = nan(1,6);
        else
            iE = r.t >= r.t(end)-0.3;
            if isempty(r.Vbus)
                Vb = nan(1,6);
            else
                Vb = mean(r.Vbus(iE,:),1,'omitnan');
            end
        end
        notes = strjoin(r.notes,' | ');
        if isempty(notes), notes = 'ok'; end
        rows(end+1,:) = { bus, pen, pen*p.baseline.totalPsync_pu, ...
            m.maxAngleSep_deg, m.fNadir_pu, m.fNadir_Hz, m.fSteadyDev_pu, ...
            Vb(1),Vb(2),Vb(3),Vb(4),Vb(5),Vb(6), ...
            mean(Vb,'omitnan'), min(Vb), max(Vb), ...
            m.pIbr_pu, m.pSync_pu, m.pGen_pu, ...
            double(r.valid), m.verdict, notes }; %#ok<AGROW>
        if o.Verbose
            fprintf('  Bus%d pen=%.2f (Pne=%.4f pu) : maxAngle=%7.2f deg  fNadir=%.5f pu  Vmean=%.4f  %s%s\n', ...
                bus, pen, pen*p.baseline.totalPsync_pu, m.maxAngleSep_deg, ...
                m.fNadir_pu, mean(Vb,'omitnan'), m.verdict, ...
                tern(r.valid,'',' [INVALID]'));
            if ~r.valid
                fprintf('      -> %s\n', notes);
            end
        end
    end
end

T = cell2table(rows,'VariableNames', ...
    {'bus','penetration','Pne_total_pu','maxAngleSep_deg','fNadir_pu','fNadir_Hz', ...
     'fSteadyDev_pu','Vbus4_pu','Vbus5_pu','Vbus6_pu','Vbus7_pu','Vbus8_pu','Vbus9_pu', ...
     'Vmean_pu','Vmin_pu','Vmax_pu','Pibr_pu','Psync_pu','Pgen_total_pu', ...
     'valid','verdict','notes'});

% ==== 只有 valid==1 的行进主趋势 CSV（团队统一规则）====
% 未通过的工况单独写 *_invalid.csv，并在文档里报告数量与原因；
% 有效行为 0 时主 CSV 只有表头，不伪造行、不把空结果包装成通过。
validNum = ne_col(T,'valid');
Tvalid   = T(logical(validNum), :);
Tinvalid = T(~logical(validNum), :);
csvFile = ne_write_csv(Tvalid, subdir, 'ne_penetration_scan');
if ~isempty(Tinvalid)
    ne_write_csv(Tinvalid, subdir, 'ne_penetration_scan_invalid');
end
if isempty(Tvalid)
    warning('run_ne_penetration_scan:noValidRows', ...
        '没有任何工况通过初始稳态门控：主 CSV 只有表头，这是阶段性结果，不是"通过"。');
    pngFile = '';
else
    pngFile = plot_scan(Tvalid, o, subdir);
end

if o.Verbose
    fprintf('\n有效工况 %d / %d\n结果文件：\n  %s\n', ...
        height(Tvalid), height(T), csvFile);
    if ~isempty(Tinvalid)
        fprintf('未通过门控的工况已写入 ne_penetration_scan_invalid.csv（%d 行）\n', height(Tinvalid));
        B = Tinvalid(:, {'bus','penetration','notes'});
        disp(B);
    end
end
end

% ==================================================================
function pngFile = plot_scan(T, o, subdir)
f = ne_figure('渗透率扫描');
items = { 'maxAngleSep_deg','最大功角差 / deg','最大功角差';
          'fNadir_Hz','频率最低点 / Hz','频率最低点';
          'Vmean_pu','平均 230 kV 母线电压 / pu','稳态电压水平' };
buses = unique(ne_col(T,'bus'));
mk = {'o-','s-','^-','d-'};
validN = ne_col(T,'valid');
penN   = ne_col(T,'penetration');
busN   = ne_col(T,'bus');
for k = 1:3
    ax = subplot(1,3,k); hold(ax,'on'); grid(ax,'on');
    for j = 1:numel(buses)
        sel = (busN==buses(j)) & validN>0;
        if ~any(sel), continue; end
        pp = penN(sel);
        yv = T.(items{k,1});
        if iscell(yv), yv = cell2mat(yv); end
        yv = yv(sel);
        [pp,io] = sort(pp);
        plot(ax, pp, yv(io), mk{min(j,numel(mk))}, 'LineWidth',1.6, 'MarkerSize',7, ...
            'DisplayName', sprintf('Bus%d',buses(j)));
    end
    xlabel(ax,'渗透率'); ylabel(ax, items{k,2}); title(ax, items{k,3});
    if k==1, legend(ax,'Location','best'); end
end
sgtitle(sprintf('渗透率 × 接入位置（Bus%d 三相短路，清除时间 %.3f s；仅有效工况）', ...
    o.Bus, o.ClearTime));
pngFile = fullfile(ne_results_dir(subdir),'ne_penetration_scan_trend.png');
exportgraphics(f, pngFile, 'Resolution',180);
close(f);
end

function s = tern(c,a,b)
if c, s=a; else, s=b; end
end
