function [csvFile, pngFile, T] = ne_fault_lvrt_core(opt)
%NE_FAULT_LVRT_CORE  LVRT / 暂态稳定研究核心（供 run_ne_fault_lvrt 与
%   run_ne_validation 复用）。
%
%   [csvFile, pngFile, T] = ne_fault_lvrt_core(opt)
%
%   在 Bus5 施加三相短路，扫描 p.fault.clearTimes 的故障持续时间，对若干
%   "IBR 形态"逐一重复：
%     noIBR      : 无新能源（渗透率 0）
%     ibr_lvrt   : 有新能源且 LVRT 不脱网（无功优先，限流）
%     ibr_trip   : 有新能源但低压直接脱网（对比）
%     ibr_nolvrt : 有新能源、lvrt 标志关闭（等价于脱网）
%   输出 CSV（一行一个工况）+ PNG（最大功角差 vs 故障持续时间）+ table。
%
%   CCT（临界清除时间）：对每条配置曲线，在相邻采样点之间做**线性插值**
%   求 maxAngleSep = 180 deg 的交点；若全程未超过 180 deg 则报 >= max(clearTimes)
%   并把 CCT 置为 NaN 且 note 说明"扫描范围内未失稳"；若第一个点就超过则报
%   <= min(clearTimes)。插值方式在返回结构 note 与文档中明确写出。
%
%   opt 字段：penetration（默认 0.20）、bus（默认 8）、type（默认 'pv'）、
%             tEnd（默认 5）、clearTimes（默认 p.fault.clearTimes）、
%             verbose（默认 false）

if nargin < 1, opt = struct(); end
p = ne_parameters();
d = struct('penetration',0.20, 'bus',8, 'type','pv', 'tEnd',5.0, ...
           'clearTimes',p.fault.clearTimes, 'verbose',false);
f = fieldnames(d);
for k = 1:numel(f)
    if ~isfield(opt,f{k}) || isempty(opt.(f{k})), opt.(f{k}) = d.(f{k}); end
end

% IBR 是否真的可用（模型 + 契约参数块）
spec = ne_ibr_spec();
ibrOK = isfile(spec.file) && ne_ibr_interface(spec.model).available;

configs = { 'noIBR',    false, false; ...
            'ibr_lvrt', true,  true;  ...
            'ibr_trip', true,  false };
if ~ibrOK
    configs = configs(1,:);
end

rows = {};
if opt.verbose
    fprintf('run_ne_fault_lvrt: %d 配置 x %d 清除时间\n', size(configs,1), numel(opt.clearTimes));
end
for ci = 1:size(configs,1)
    cname = configs{ci,1}; useIBR = configs{ci,2}; lvrt = configs{ci,3};
    for ct = opt.clearTimes(:)'
        cfg = struct('penetration',0, 'fault',true, 'clearTime',ct, ...
                     'tEnd',opt.tEnd, 'allowNoIBR',true, 'droop',true, ...
                     'vsg',false, 'lvrt',lvrt, 'trip',~lvrt, 'bus',opt.bus, ...
                     'type',opt.type);
        if useIBR
            cfg.penetration = opt.penetration;
        end
        r = run_ne_case(cfg);
        m = r.metrics;
        row = { cname, opt.penetration*useIBR, opt.bus, opt.type, ct, ...
                m.maxAngleSep_deg, m.minBusV_pu, ...
                double(m.ibrStayedOnline), m.verdict, double(r.valid), ...
                m.fNadir_pu, m.recoveryTime_s, ...
                strjoin(r.notes,' | ') };
        rows(end+1,:) = row; %#ok<AGROW>
        if opt.verbose
            fprintf('  %-9s clear=%.3f s : maxAngle=%8.2f deg  minV=%.4f  online=%g  %s%s\n', ...
                cname, ct, m.maxAngleSep_deg, m.minBusV_pu, double(m.ibrStayedOnline), ...
                m.verdict, tern(r.valid,'',' [INVALID]'));
        end
    end
end

T = cell2table(rows, 'VariableNames', ...
    {'config','penetration','bus','type','clearTime_s','maxAngleSep_deg', ...
     'minBusV_pu','ibrStayedOnline','verdict','valid','fNadir_pu', ...
     'recoveryTime_s','notes'});

% ==== 只有 valid==1 的行进主趋势 CSV ====
% 规则（团队统一）：主 CSV 只保留通过初始稳态门控的工况；未通过的行单独写
% *_invalid.csv，并在文档里报告数量与原因。若有效行为 0，如实输出只有表头的
%  CSV，不伪造行。
% 注意：CCT 拟合与绘图一律使用**全部**行但内部已按 valid 过滤（见下），
% 这里保留 T 的完整内容返回给调用方，便于追溯。
validN = ne_col(T,'valid');
Tvalid   = T(logical(validN), :);
Tinvalid = T(~logical(validN), :);
subdirMain = '03_LVRT与暂态稳定';
csvFile = ne_write_csv(Tvalid, subdirMain, 'ne_fault_lvrt');
if ~isempty(Tinvalid)
    ne_write_csv(Tinvalid, subdirMain, 'ne_fault_lvrt_invalid');
    warning('ne_fault_lvrt_core:invalidRows', ...
        ['有 %d/%d 个工况未通过初始稳态门控，已写入 ne_fault_lvrt_invalid.csv ' ...
         '（未进入主趋势 CSV）。首个原因：%s'], ...
         height(Tinvalid), height(T), char(string(Tinvalid.notes(1))));
end
if isempty(Tvalid)
    warning('ne_fault_lvrt_core:noValidRows', ...
        ['没有任何工况通过初始稳态门控：主 CSV 只有表头，CCT 不可用。' ...
         '这是阶段性结果（IBR 接入尚不合法），不是"通过"。']);
end

% ---- CCT ----
% 注意：cell2table 可能把 valid/config 列存成 cell，索引前统一用 ne_col 转数值。
cct = struct();
cfgNames = T.config;
if iscell(cfgNames), cfgNames = cellfun(@char, cfgNames, 'UniformOutput', false); end
unames = unique(cfgNames, 'stable');
for k = 1:numel(unames)
    nm = unames{k};
    S = T(strcmp(cfgNames,nm) & validN>0, :);
    if isempty(S)
        cct.(nm) = struct('CCT_s',NaN,'how','无有效工况（未通过稳态门控），CCT 不可用');
        continue
    end
    ctS = ne_col(S,'clearTime_s');
    aS  = ne_col(S,'maxAngleSep_deg');
    [ctS, io] = sort(ctS); aS = aS(io);
    ic = find(aS > 180, 1, 'first');
    if isempty(ic)
        cct.(nm) = struct('CCT_s',NaN, 'CCT_lowerBound_s',max(ctS), ...
            'how',sprintf(['在扫描范围 %.2f..%.2f s 内最大功角差始终 <= 180 deg，' ...
            '未失稳，故 CCT >= %.2f s（无法给出有限上界）'], min(ctS), max(ctS), max(ctS)));
    elseif ic == 1
        cct.(nm) = struct('CCT_s',NaN, 'CCT_upperBound_s',min(ctS), ...
            'how',sprintf('第一个扫描点 %.2f s 即失稳，CCT <= %.2f s', min(ctS), min(ctS)));
    else
        % 在 (ctS(ic-1), aS(ic-1)) 与 (ctS(ic), aS(ic)) 之间线性插值求 180 deg 交点
        t1 = ctS(ic-1); t2 = ctS(ic); a1 = aS(ic-1); a2 = aS(ic);
        cctv = t1 + (180-a1)*(t2-t1)/(a2-a1);
        cct.(nm) = struct('CCT_s',cctv, ...
            'bracket_s',[t1 t2], 'bracket_deg',[a1 a2], ...
            'how',sprintf(['在 (%.2f s, %.1f deg) 与 (%.2f s, %.1f deg) 两点之间' ...
            '对 maxAngleSep(clearTime) 做线性插值求 180 deg 交点：' ...
            'CCT = %.4f s'], t1, a1, t2, a2, cctv));
    end
end

subdir = subdirMain;
pngFile = plot_lvrt(T, cct, opt, subdir);

% 把 CCT 汇总也写一份 CSV
crows = {};
fn = fieldnames(cct);
for k = 1:numel(fn)
    crows(end+1,:) = { fn{k}, cct.(fn{k}).CCT_s, getfielddef(cct.(fn{k}),'CCT_lowerBound_s',NaN), ...
                       getfielddef(cct.(fn{k}),'CCT_upperBound_s',NaN), cct.(fn{k}).how }; %#ok<AGROW>
end
Tc = cell2table(crows,'VariableNames',{'config','CCT_s','CCT_lowerBound_s','CCT_upperBound_s','interpolation_note'});
ne_write_csv(Tc, subdir, 'ne_fault_lvrt_cct');

if opt.verbose
    fprintf('\n临界清除时间（CCT）：\n');
    for k = 1:numel(fn)
        fprintf('  %-9s : %s\n', fn{k}, cct.(fn{k}).how);
    end
end
end

% ==================================================================
function pngFile = plot_lvrt(T, cct, opt, subdir)
f = ne_figure('LVRT/CCT');
hold on; grid on;
cfgNames = T.config;
if iscell(cfgNames), cfgNames = cellfun(@char, cfgNames, 'UniformOutput', false); end
validN = ne_col(T,'valid');
unames = unique(cfgNames,'stable');
mk = {'o-','s-','^-','d-'};
for k = 1:numel(unames)
    sel = strcmp(cfgNames,unames{k}) & validN>0;
    if ~any(sel), continue; end
    ctS = ne_col(T,'clearTime_s'); ctS = ctS(sel);
    y   = ne_col(T,'maxAngleSep_deg'); y = y(sel);
    [ctS,io] = sort(ctS); y = y(io);
    plot(ctS, y, mk{min(k,numel(mk))}, 'LineWidth',1.5, 'MarkerSize',7, ...
        'DisplayName', strrep(unames{k},'_','\_'));
end
yline(180,'r--','LineWidth',1.4,'DisplayName','失步判据 180\circ');
xlabel('故障持续时间 / s'); ylabel('最大功角差 / deg');
title(sprintf('Bus5 三相短路：最大功角差 vs 清除时间（渗透率 %.0f%%，接入 Bus%d，%s）', ...
    opt.penetration*100, opt.bus, opt.type));
legend('Location','northwest');
% 标出 CCT
fn = fieldnames(cct);
yTop = max(ne_col(T,'maxAngleSep_deg'));
for k = 1:numel(fn)
    c = cct.(fn{k});
    if isfield(c,'CCT_s') && isfinite(c.CCT_s)
        xline(c.CCT_s,'k:','LineWidth',1.2, ...
            'Label',sprintf('%s CCT=%.3f s',strrep(fn{k},'_','\_'),c.CCT_s), ...
            'LabelOrientation','horizontal');
    end
end
if ~isfinite(yTop) || yTop <= 0, yTop = 200; end
ylim([0 max(200, yTop*1.1)]);
pngFile = fullfile(ne_results_dir(subdir),'ne_fault_lvrt_vs_cleartime.png');
exportgraphics(f, pngFile, 'Resolution',180);
close(f);
end

function s = tern(c,a,b)
if c, s=a; else, s=b; end
end

function v = getfielddef(s, f, dflt)
if isfield(s,f), v = s.(f); else, v = dflt; end
end
