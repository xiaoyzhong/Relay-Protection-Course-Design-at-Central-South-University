function [T, csvFile, pngFile] = run_ne_frequency_support(varargin)
%RUN_NE_FREQUENCY_SUPPORT  一次调频 / 惯量支撑研究。
%
%   [T, csvFile, pngFile] = run_ne_frequency_support()
%   [...] = run_ne_frequency_support('Bus',6,'LoadStepMW',5,'TStep',1.0,'Verbose',true)
%
%   ==== 研究内容 ====
%   在 t = TStep 时刻对 Bus（默认 6）施加 +LoadStepMW%（默认名义负荷的 5%）
%   的有功负荷阶跃，比较四种 IBR 配置：
%     noIBR        无新能源（渗透率 0）
%     ibr_droop_off 有新能源，P–f 下垂退出（只出恒定有功）
%     ibr_droop_on  有新能源，P–f 下垂投入（一次调频）
%     ibr_vsg       有新能源，下垂 + 虚拟同步机惯量支撑（若模型支持 VSG）
%
%   ==== 指标 ====
%     频率最低点 fNadir（pu 与 Hz）
%     RoCoF（扰动后 1 s 内 |df/dt| 最大值，Hz/s；用 100 ms 滑动线性回归斜率，
%       避免相量模式开关瞬间的数值尖峰 —— 见 ne_extract 的说明）
%     稳态频率误差 fSteadyDev（pu 与 Hz）
%     最大功角差、最低母线电压（参考量）
%
%   ==== "系统频率"取哪台机，为什么 ====
%   取 **G2（Bus7，平衡机）的转子转速 wm** 作为系统频率。理由：
%   平衡机是全网功率平衡点，其转速反映全网惯量中心的平均频率；G1/G3 在
%   扰动后会相对 G2 摆动，单独取任一台都会把本地功角振荡误读成频率事件。
%   同步机转速 pu 与频率 pu 同一标幺基值。CSV 同时给出三机转速末值，
%   便于核对三机是否同步（这也正是稳态门控的第 1 条）。
%
%   ==== 输出 ====
%   CSV: results/04_一次调频与惯量支撑/ne_frequency_support.csv
%   PNG: .../ne_frequency_support_freq.png     系统频率 vs 时间（四配置）
%   PNG: .../ne_frequency_support_metrics.png  关键指标柱状对比

ip = inputParser;
addParameter(ip,'Bus',6,@(x)isnumeric(x)&&isscalar(x));
addParameter(ip,'LoadStepMW',5,@(x)isnumeric(x)&&isscalar(x));
addParameter(ip,'TStep',1.0,@(x)isnumeric(x)&&isscalar(x));
addParameter(ip,'Penetration',0.20,@(x)isnumeric(x)&&isscalar(x));
addParameter(ip,'tEnd',6.0,@(x)isnumeric(x)&&isscalar(x));
addParameter(ip,'Verbose',true,@(x)islogical(x)||ismember(x,[0 1]));
parse(ip,varargin{:});
o = ip.Results;
p = ne_parameters();

spec = ne_ibr_spec();
ibrOK = isfile(spec.file) && ne_ibr_interface(spec.model).available;

% 配置表：名称, 是否用 IBR, droop, vsg
configs = { 'noIBR',         false, false, false; ...
            'ibr_droop_off', true,  false, false; ...
            'ibr_droop_on',  true,  true,  false; ...
            'ibr_vsg',       true,  true,  true  };
if ~ibrOK
    configs = configs(1,:);
    warning('run_ne_frequency_support:noIBR', ...
        ['新能源模型不可用（%s），本函数只跑 noIBR 配置。\n' ...
         '  原因：%s\n  接口契约见 src/studies/ne_ibr_spec.m。'], ...
         spec.file, ne_ibr_interface(spec.model).reason);
end

subdir = '04_一次调频与惯量支撑';
rows = {};
series = struct('name',{}, 't',{}, 'f',{}, 'w',{}, 'Pne',{});
% 从磁盘干净模型开始（避免上次运行的内存装配块污染本次结果）
ne_model_reset('IEEE9_NE_Phasor');
ne_model_reset('IEEE9_NE_Phasor_VRE');
if o.Verbose
    fprintf('run_ne_frequency_support: 负荷阶跃 +%.1f%% @Bus%d, t=%.2f s\n', ...
        o.LoadStepMW, o.Bus, o.TStep);
end
for ci = 1:size(configs,1)
    cname = configs{ci,1}; useIBR = configs{ci,2}; droop = configs{ci,3}; vsg = configs{ci,4};
    cfg = struct('penetration',0, 'droop',droop, 'vsg',vsg, 'trip',false, 'lvrt',true, ...
                 'loadStep',[o.Bus o.LoadStepMW 0 o.TStep], 'tEnd',o.tEnd, ...
                 'allowNoIBR',true);
    if useIBR, cfg.penetration = o.Penetration; end
    r = run_ne_case(cfg);
    m = r.metrics;
    % 防御：r.t=[] 表示该工况未能运行（如 IBR 参数写入失败被明确终止）。
    % 此时不能索引 r.t(end)，要把 invalid 与原因写进 CSV 而不是让整轮崩掉。
    if isempty(r.t)
        wEnd = [NaN NaN NaN];
    else
        iE = r.t >= r.t(end)-0.2;
        wEnd = mean(r.w(iE,:),1,'omitnan');
    end
    notes = strjoin(r.notes,' | ');
    if isempty(notes), notes = 'ok'; end
    rows(end+1,:) = { cname, o.Penetration*useIBR, o.Bus, o.LoadStepMW, o.TStep, ...
        m.fNadir_pu, m.fNadir_Hz, m.rocofResp_pu_s, m.rocofResp_Hz_s, ...
        m.fSteadyDev_pu, m.fSteadyDev_Hz, m.maxAngleSep_deg, m.minBusV_pu, ...
        wEnd(1), wEnd(2), wEnd(3), double(r.valid), m.verdict, notes }; %#ok<AGROW>
    if ~isempty(r.t)
        series(end+1) = struct('name',cname, 't',r.t, 'f',r.f, 'w',r.w, 'Pne',m.pIbr_pu); %#ok<AGROW>
    end
    if o.Verbose
        fprintf('  %-14s : fNadir=%.5f pu (%.4f Hz)  RoCoF=%.4f Hz/s  df_ss=%.3e pu  %s%s\n', ...
            cname, m.fNadir_pu, m.fNadir_Hz, m.rocofResp_Hz_s, m.fSteadyDev_pu, ...
            m.verdict, tern(r.valid,'',' [INVALID]'));
    end
end

T = cell2table(rows,'VariableNames', ...
    {'config','penetration','bus','loadStep_MW','tStep_s', ...
     'fNadir_pu','fNadir_Hz','rocof_Hz_s','rocof_pu_s', ...
     'fSteadyDev_pu','fSteadyDev_Hz','maxAngleSep_deg','minBusV_pu', ...
     'wEnd_G1','wEnd_G2','wEnd_G3','valid','verdict','notes'});

% ==== 只有 valid==1 的行进主趋势 CSV（团队统一规则）====
% 未通过初始稳态门控的工况单独写 *_invalid.csv；有效行为 0 时主 CSV 只有表头。
validN = ne_col(T,'valid');
Tvalid   = T(logical(validN), :);
Tinvalid = T(~logical(validN), :);
csvFile = ne_write_csv(Tvalid, subdir, 'ne_frequency_support');
if ~isempty(Tinvalid)
    ne_write_csv(Tinvalid, subdir, 'ne_frequency_support_invalid');
    warning('run_ne_frequency_support:invalidRows', ...
        '有 %d/%d 个工况未通过稳态门控，已写入 ne_frequency_support_invalid.csv', ...
        height(Tinvalid), height(T));
end
if isempty(Tvalid)
    warning('run_ne_frequency_support:noValidRows', ...
        '没有任何工况通过初始稳态门控：主 CSV 只有表头，这是阶段性结果，不是"通过"。');
end
pngFile = plot_freq(series, T, o, subdir);
plot_metrics(T, o, subdir);

if o.Verbose
    fprintf('\n结果文件：\n  %s\n  %s\n', csvFile, pngFile);
end
end

% ==================================================================
function pngFile = plot_freq(series, T, o, subdir)
f = ne_figure('频率支撑');
ax1 = subplot(2,1,1); hold(ax1,'on'); grid(ax1,'on');
mk = {'-','--','-.',':'};
for k = 1:numel(series)
    plot(ax1, series(k).t, series(k).f, mk{min(k,numel(mk))}, 'LineWidth',1.6, ...
        'DisplayName', strrep(series(k).name,'_','\_'));
end
xline(ax1, o.TStep, 'k--', 'LineWidth',1.1, 'DisplayName','负荷阶跃时刻');
xlabel(ax1,'时间 / s'); ylabel(ax1,'系统频率 / pu');
title(ax1, sprintf('系统频率（G2 平衡机转速）：Bus%d 负荷阶跃 +%.1f%%，渗透率 %.0f%%', ...
    o.Bus, o.LoadStepMW, o.Penetration*100));
legend(ax1,'Location','southwest');

ax2 = subplot(2,1,2); hold(ax2,'on'); grid(ax2,'on');
for k = 1:numel(series)
    plot(ax2, series(k).t, series(k).f-1, mk{min(k,numel(mk))}, 'LineWidth',1.6, ...
        'DisplayName', strrep(series(k).name,'_','\_'));
end
xline(ax2, o.TStep,'k--','LineWidth',1.1);
xlabel(ax2,'时间 / s'); ylabel(ax2,'频率偏差 / pu');
title(ax2,'频率偏差（便于比较最低点与稳态偏差）');
legend(ax2,'Location','southeast');
pngFile = fullfile(ne_results_dir(subdir),'ne_frequency_support_freq.png');
exportgraphics(f, pngFile, 'Resolution',180);
close(f);
end

% ==================================================================
function plot_metrics(T, o, subdir)
f = ne_figure('频率支撑指标');
names = strrep(T.config,'_','\_');
subplot(1,3,1);
bar(T.fNadir_Hz); grid on; set(gca,'XTickLabel',names,'XTickLabelRotation',20);
ylabel('频率最低点 / Hz'); title('频率最低点');
subplot(1,3,2);
bar(T.rocof_Hz_s); grid on; set(gca,'XTickLabel',names,'XTickLabelRotation',20);
ylabel('RoCoF / (Hz/s)'); title('扰动后 1 s 内最大 RoCoF');
subplot(1,3,3);
bar(T.fSteadyDev_Hz); grid on; set(gca,'XTickLabel',names,'XTickLabelRotation',20);
ylabel('稳态频率偏差 / Hz'); title('稳态频率偏差');
sgtitle(sprintf('一次调频/惯量支撑指标对比（Bus%d 阶跃 +%.1f%%，渗透率 %.0f%%）', ...
    o.Bus, o.LoadStepMW, o.Penetration*100));
pngFile = fullfile(ne_results_dir(subdir),'ne_frequency_support_metrics.png');
exportgraphics(f, pngFile, 'Resolution',180);
close(f);
end

function s = tern(c,a,b)
if c, s=a; else, s=b; end
end
