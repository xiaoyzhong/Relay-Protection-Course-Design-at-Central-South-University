function out = run_ne_penetration_lowpen(varargin)
%RUN_NE_PENETRATION_LOWPEN 低渗透率扫描（方案 A + C）。
%
%   out = RUN_NE_PENETRATION_LOWPEN()
%
%   背景（为什么需要这个脚本）：
%   基线模型的三台同步机**既无 AVR 也无调速器/PSS**，系统阻尼极弱。
%   实测：渗透率 10% 时末段转速偏差 max|w-1| = 3.47e-3 pu（可通过门控），
%         渗透率 20% 时达到 9.89e-3 pu（不通过）。
%   也就是说 **渗透率一上到 20%，这个模型就撑不住"稳态"判据**，这不是代码
%   缺陷而是模型物理。因此：
%     方案 A：把扫描范围压到低渗透率（默认 0~15%），使工况合法；
%     方案 C：同时报告两种判据 ——
%             严格档 strict  ：沿用 ne_steady_check 原门控
%             准稳态档 quasi ：振荡**包络有界**（末段极差小于阈值），
%                              用于说明"准稳态"，绝不用它替换严格档结论。
%
%   输入（名值对，均可省略）：
%     PenList   渗透率列表，默认 [0 0.03 0.05 0.08 0.10 0.12 0.15]
%     DroopF    本机调差率（等效），默认 0.20（等效 20% 调差率，弱调频）
%     Bus       接入母线，默认 8
%     ClearTime 故障清除时间 / s，默认 0.10
%     tEnd      仿真时长 / s，默认 5.0
%     QuasiTol  准稳态档的末段转速极差门限 / pu，默认 2e-2
%     Verbose   是否打印
%
%   输出 out 含 table（每工况一行）与 csv/png 路径。

ip = inputParser;
addParameter(ip,'PenList',[0 0.03 0.05 0.08 0.10 0.12 0.15],@(x)isnumeric(x)&&isvector(x));
addParameter(ip,'DroopF',0.20,@(x)isnumeric(x)&&isscalar(x));
addParameter(ip,'Bus',8,@(x)isnumeric(x)&&isscalar(x));
addParameter(ip,'ClearTime',0.10,@(x)isnumeric(x)&&isscalar(x));
addParameter(ip,'tEnd',5.0,@(x)isnumeric(x)&&isscalar(x));
addParameter(ip,'QuasiTol',2e-2,@(x)isnumeric(x)&&isscalar(x));
addParameter(ip,'Verbose',true,@(x)islogical(x)||ismember(x,[0 1]));
parse(ip,varargin{:});
o = ip.Results;

p = ne_parameters();
penList = o.PenList(:)';

rows = {};
if o.Verbose
    fprintf('低渗透率扫描：%d 个渗透率点，droop_f=%.2f，接入 Bus%d，故障 %.2f s 清除\n', ...
        numel(penList), o.DroopF, o.Bus, o.ClearTime);
    fprintf('%8s %10s %10s %11s %10s %11s %8s %8s\n', ...
        'pen','Psync','Pibr','max|dw|','max|dV|','maxAngSep','strict','quasi');
end

for k = 1:numel(penList)
    pen = penList(k);
    cfg = struct('penetration',pen, 'bus',o.Bus, 'droop',true, ...
        'droopF',o.DroopF, 'droopV',0, 'fault',true, 'clearTime',o.ClearTime, ...
        'lvrt',true, 'trip',false, 'tEnd',o.tEnd, 'allowNoIBR',(pen==0));
    try
        r = run_ne_case(cfg);
        m = r.metrics;
    catch ME
        rows{end+1} = mkRow(pen, NaN, NaN, NaN, NaN, NaN, false, false, ...
            sprintf('运行异常：%s',ME.message)); %#ok<AGROW>
        continue;
    end

    % 严格档：沿用 ne_steady_check 的口径（它已写入 r.valid）
    strict = logical(r.valid);

    % 准稳态档：末段三机转速极差有界（振荡包络不扩散）
    sp = r.ssCheck.maxSpeedSpread_pu;
    quasi = isfinite(sp) && sp < o.QuasiTol;

    rows{end+1} = mkRow(pen, m.pSync_pu, m.pIbr_pu, r.ssCheck.maxSpeedDev_pu, r.ssCheck.dVmax_pu, ...
        m.maxAngleSep_deg, strict, quasi, r.notes); %#ok<AGROW>

    if o.Verbose
        fprintf('%8.3f %10.4f %10.4f %11.3e %10.4f %11.1f %8d %8d\n', ...
            pen, m.pSync_pu, m.pIbr_pu, r.ssCheck.maxSpeedDev_pu, r.ssCheck.dVmax_pu, ...
            m.maxAngleSep_deg, strict, quasi);
    end
end

T = struct2table(vertcat(rows{:}));

outDir = ne_results_dir('09_低渗透率扫描');
csvFile = fullfile(outDir,'ne_lowpen_scan.csv');
writetable(T, csvFile, 'Encoding','UTF-8');

% 只把严格档合法的行进趋势图；准稳态单独画
Tstrict = T(T.strict==1,:);
Tquasi  = T(T.quasi==1,:);
pngFile = fullfile(outDir,'ne_lowpen_trend.png');
fig = figure('Color','w','Position',[60 60 1180 420]);
tl = tiledlayout(fig,1,3,'TileSpacing','compact','Padding','compact');

ax1 = nexttile(tl); hold(ax1,'on'); grid(ax1,'on');
plot(ax1,T.pen,T.pSync_pu,'-o','LineWidth',1.8,'DisplayName','同步机总出力');
plot(ax1,T.pen,T.pIbr_pu,'-s','LineWidth',1.8,'DisplayName','新能源总出力');
xlabel(ax1,'渗透率'); ylabel(ax1,'/ pu（100 MVA）');
title(ax1,'功率分配：新能源增发、同步机减发'); legend(ax1,'Location','best');

ax2 = nexttile(tl); hold(ax2,'on'); grid(ax2,'on');
plot(ax2,T.pen,T.maxSpeedDev_pu,'-o','LineWidth',1.8);
yline(ax2,5e-3,'r--','严格门限 5e-3');
xlabel(ax2,'渗透率'); ylabel(ax2,'max|\Deltaw| / pu');
title(ax2,'稳态转速偏差随渗透率上升');

ax3 = nexttile(tl); hold(ax3,'on'); grid(ax3,'on');
plot(ax3,T.pen,T.maxAngleSep_deg,'-o','LineWidth',1.8);
xlabel(ax3,'渗透率'); ylabel(ax3,'最大功角差 / deg');
title(ax3,'故障后最大功角差');

title(tl, sprintf('低渗透率扫描（droop_f=%.2f，Bus%d，故障 %.2f s 清除）', ...
    o.DroopF, o.Bus, o.ClearTime));
exportgraphics(fig, pngFile, 'Resolution', 180);
close(fig);

out = struct();
out.table = T;
out.tableStrict = Tstrict;
out.tableQuasi = Tquasi;
out.csvFile = csvFile;
out.pngFile = pngFile;
out.summary = sprintf('低渗透率扫描 %d 点：严格档合法 %d，准稳态档 %d', ...
    height(T), height(Tstrict), height(Tquasi));
if o.Verbose
    fprintf('\n%s\nCSV : %s\nPNG : %s\n', out.summary, csvFile, pngFile);
end
end

% ----------------------------------------------------------------------
function r = mkRow(pen, Psync, Pibr, maxDw, maxdV, maxAng, strict, quasi, notes)
if iscell(notes), notes = strjoin(string(notes),' | '); end
if isempty(notes), notes = ""; end
r = struct('pen',pen, 'pSync_pu',Psync, 'pIbr_pu',Pibr, ...
    'maxSpeedDev_pu',maxDw, 'maxdV_pu',maxdV, 'maxAngleSep_deg',maxAng, ...
    'strict',logical(strict), 'quasi',logical(quasi), ...
    'notes',string(notes));
end
