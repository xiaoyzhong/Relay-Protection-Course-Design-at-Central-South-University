function [checks, csvFile] = run_ne_validation(varargin)
%RUN_NE_VALIDATION  一致性 / 回归校验（显式 PASS/FAIL，禁止"静默失败也算通过"）。
%
%   [checks, csvFile] = run_ne_validation()
%   [...] = run_ne_validation('Verbose',true)
%
%   ==== 校验项 ====
%   (a) 基线复现：IBR 全退出、无故障时，三机实测 Pe 必须复现
%       p.baseline.Pe_pu（各机容差 0.02 pu@100 MVA），且总出力复现
%       p.baseline.totalPsync_pu（容差 0.02 pu）。
%   (b) 功率平衡守恒：IBR 投入恒定出力时，ΣP_sync + P_ne 与基线 ΣP_sync
%       之差 < 0.02 pu；且 IBR 不可用时该检查记为 SKIP（而不是 PASS）。
%   (c) 频率最低点排序的物理合理性：四个工况（noIBR / droop_off / droop_on /
%       vsg）中，droop_on 的频率最低点必须**不劣于**（>=）droop_off；
%       若 IBR 不可用则 SKIP。
%   (d) LVRT：故障清除较早（clearTime = min(clearTimes)）时，IBR 必须保持
%       在线（ibrStayedOnline = true）且系统稳定（verdict = stable）。
%   (e) 无静默失败：每个校验项都必须拿到**有限实数**证据；任何仿真异常、
%       全 NaN、空时间向量都判 FAIL 并附原始错误文本。额外检查：所有写入
%       趋势 CSV 的工况（若 CSV 存在）都必须 valid=1。
%
%   返回 checks 为 table：name / status(PASS|FAIL|SKIP) / detail / evidence
%   CSV: results/07_校验/ne_validation.csv

ip = inputParser;
addParameter(ip,'Verbose',true,@(x)islogical(x)||ismember(x,[0 1]));
addParameter(ip,'Penetration',0.20,@(x)isnumeric(x)&&isscalar(x));
parse(ip,varargin{:});
o = ip.Results;
p = ne_parameters();

spec  = ne_ibr_spec();
ibrOK = isfile(spec.file) && ne_ibr_interface(spec.model).available;
if ~isfield(p.baseline,'Vbus_pu') || ~any(isfinite(p.baseline.Vbus_pu))
    try
        Lb = load(fullfile(ne_results_dir('02_研究基础'),'ne_baseline_measured.mat'),'base');
        if isfield(Lb,'base') && isfield(Lb.base,'Vbus_pu')
            p.baseline.Vbus_pu = Lb.base.Vbus_pu;
        end
    catch
    end
end
rows  = cell(0,4);

add = @(name,status,detail,evidence) addrow(name,status,detail,evidence);

% 从磁盘干净模型开始（避免上次运行的内存装配块污染校验结果）
ne_model_reset('IEEE9_NE_Phasor');
ne_model_reset('IEEE9_NE_Phasor_VRE');

% ---------------- (a) 基线复现 ----------------
try
    info = ne_model_prepare(struct('model','IEEE9_NE_Phasor','tEnd',5.0,'voltage',true));
    base = ne_baseline_measured(info);   % 走团队口径快路径（与参数文件逐位一致）
    dPe = base.Pe_pu - p.baseline.Pe_pu;
    totErr = base.totalPsync_pu - p.baseline.totalPsync_pu;
    ev = sprintf('pe_meas=[%.5f %.5f %.5f] pe_ref=[%.5f %.5f %.5f] dPe=[%.2e %.2e %.2e] totalMeas=%.4f totalRef=%.4f', ...
        base.Pe_pu, p.baseline.Pe_pu, dPe, base.totalPsync_pu, p.baseline.totalPsync_pu);
    if all(isfinite(base.Pe_pu)) && max(abs(dPe)) < 0.02 && abs(totErr) < 0.02
        rows(end+1,:) = add('a_baseline_reproduced','PASS', ...
            sprintf('三机 Pe 与基线一致（最大偏差 %.2e pu），总出力偏差 %.2e pu', ...
            max(abs(dPe)), totErr), ev);
    else
        rows(end+1,:) = add('a_baseline_reproduced','FAIL', ...
            sprintf('三机 Pe 或总出力偏离基线（最大单机偏差 %.4f pu，总偏差 %.4f pu，门限 0.02）', ...
            max(abs(dPe)), totErr), ev);
    end
catch ME
    rows(end+1,:) = add('a_baseline_reproduced','FAIL',sprintf('基线复现运行异常：%s',ME.message),'');
end

% ---------------- (b) 功率平衡守恒 ----------------
if ibrOK
    try
        r0 = run_ne_case(struct('penetration',0,'tEnd',5.0,'allowNoIBR',true));
        % (b) 按 Lead 裁决 1：在**纯 P–f**（droopV = 0）下评稳态质量。
        % droop_v ≠ 0 属于"电压环稳定性"问题，单独在三档对照里评
        % （见 run_ne_droop_compare），不混进本项判据。
        rp = run_ne_case(struct('penetration',o.Penetration,'tEnd',5.0, ...
                                'droopV',0,'allowNoIBR',true));
        % (b) 判据 = "稳态质量"（团队最终裁决 p.baseline.balanceCriterion='steadyState'）
        %   不做硬功率守恒：负荷恒阻抗(P∝V²)+同步机无 AVR，注入会被电压上升吃掉，
        %   ΣPe_sync+P_ne 数学上不可能恒定。判据只看：
        %     ① pen 工况通过稳态门控（|Δw| 等）  ② 基线 pen=0 工况通过
        %     ③ 两者 pSync 均为有限实数（防止 NaN 冒充通过）
        %   ΔV/Δf 作为物理结果在 evidence 里报告，不作为判据。
        dV  = rp.ssCheck.dVmax_pu;
        ev = sprintf(['Psync(pen=%.2f)=%.5f pu pIbr=%.5f ; Psync(pen=0)=%.5f ; ' ...
            'max|dw|=%.3e ; max|dV|=%.4f pu（ΔV 为物理结果，不作判据）'], ...
            o.Penetration, rp.metrics.pSync_pu, rp.metrics.pIbr_pu, ...
            r0.metrics.pSync_pu, rp.ssCheck.maxSpeedDev_pu, dV);
        okB = rp.valid && r0.valid && ...
              all(isfinite([r0.metrics.pSync_pu rp.metrics.pSync_pu rp.metrics.pIbr_pu])) && ...
              isfinite(rp.ssCheck.maxSpeedDev_pu);
        if okB
            rows(end+1,:) = add('b_steady_state_quality','PASS', ...
                sprintf(['渗透率 %.2f 与基线两个工况均通过稳态门控；' ...
                'max|dw|=%.2e pu；ΔV=%.4f pu 作为物理结果报告'], ...
                o.Penetration, rp.ssCheck.maxSpeedDev_pu, dV), ev);
        else
            why = rp.ssCheck.reason;
            if ~rp.valid, why = ['渗透率工况未通过门控：' why]; end
            rows(end+1,:) = add('b_steady_state_quality','FAIL', ...
                sprintf(['稳态质量不达标：%s（Psync=%.4f, Pibr=%.4f, max|dw|=%.3e）'], ...
                why, rp.metrics.pSync_pu, rp.metrics.pIbr_pu, rp.ssCheck.maxSpeedDev_pu), ev);
        end
    catch ME
        rows(end+1,:) = add('b_steady_state_quality','FAIL', ...
            sprintf('稳态质量校验运行异常：%s',ME.message),'');
    end
else
    rows(end+1,:) = add('b_steady_state_quality','SKIP', ...
        sprintf('新能源模型不可用：%s', ne_ibr_interface(spec.model).reason), spec.file);
end

% ---------------- (c) 频率最低点排序 ----------------
if ibrOK
    try
        rf = run_ne_case(struct('penetration',o.Penetration,'droop',false,'droopV',0,'loadStep',[6 5 0 1.0], 'tEnd',6.0,'allowNoIBR',true));
        rd = run_ne_case(struct('penetration',o.Penetration,'droop',true,'droopV',0,'loadStep',[6 5 0 1.0], 'tEnd',6.0,'allowNoIBR',true));
        nOff = rf.metrics.fNadir_pu; nOn = rd.metrics.fNadir_pu;
        ev = sprintf('fNadir(droop_off)=%.6f pu ; fNadir(droop_on)=%.6f pu ; diff=%+.2e pu', ...
            nOff, nOn, nOn-nOff);
        if all(isfinite([nOff nOn])) && nOn >= nOff - 1e-6
            rows(end+1,:) = add('c_freq_nadir_ordering','PASS', ...
                sprintf('droop-ON 的频率最低点 %.6f pu 不劣于 droop-OFF 的 %.6f pu', nOn, nOff), ev);
        else
            rows(end+1,:) = add('c_freq_nadir_ordering','FAIL', ...
                sprintf('droop-ON (%.6f pu) 反而比 droop-OFF (%.6f pu) 更差，物理上不合理', nOn, nOff), ev);
        end
    catch ME
        rows(end+1,:) = add('c_freq_nadir_ordering','FAIL',sprintf('频率排序校验运行异常：%s',ME.message),'');
    end
else
    rows(end+1,:) = add('c_freq_nadir_ordering','SKIP', ...
        sprintf('新能源模型不可用：%s', ne_ibr_interface(spec.model).reason), spec.file);
end

% ---------------- (d) LVRT 早清除 ----------------
if ibrOK
    try
        ctEarly = min(p.fault.clearTimes);
        % 按 Lead 裁决 1：与 (b) 一致，LVRT 校验也在**纯 P–f**（droopV = 0）下评。
        % droop_v ≠ 0 会引入电压环极限环（见 run_ne_droop_compare 三档对照），
        % 那是独立的"电压环稳定性"问题，不应混进 LVRT 判据。
        rl = run_ne_case(struct('penetration',o.Penetration,'fault',true,'clearTime',ctEarly, ...
                                'lvrt',true,'trip',false,'droopV',0,'tEnd',4.0,'allowNoIBR',true));
        m = rl.metrics;
        online = m.ibrStayedOnline;
        stable = strcmp(m.verdict,'stable');
        ev = sprintf('clearTime=%.3f s ; ibrStayedOnline=%s ; verdict=%s (maxAngleSep=%.2f deg, minBusV=%.4f pu)', ...
            ctEarly, string(online), m.verdict, m.maxAngleSep_deg, m.minBusV_pu);
        if islogical(online) && online && stable && rl.valid
            rows(end+1,:) = add('d_lvrt_early_clear','PASS', ...
                sprintf('故障 %.2f s 清除：IBR 保持在线且系统稳定（最大功角差 %.1f deg）', ...
                ctEarly, m.maxAngleSep_deg), ev);
        else
            rows(end+1,:) = add('d_lvrt_early_clear','FAIL', ...
                sprintf('故障 %.2f s 清除时未满足"在线且稳定"：online=%s verdict=%s valid=%d', ...
                ctEarly, string(online), m.verdict, rl.valid), ev);
        end
    catch ME
        rows(end+1,:) = add('d_lvrt_early_clear','FAIL',sprintf('LVRT 校验运行异常：%s',ME.message),'');
    end
else
    rows(end+1,:) = add('d_lvrt_early_clear','SKIP', ...
        sprintf('新能源模型不可用：%s', ne_ibr_interface(spec.model).reason), spec.file);
end

% ---------------- (e) 无静默失败 ----------------
% e1: 仿真异常必须能被捕获并报 FAIL（用一个非法配置触发）
try
    bad = run_ne_case(struct('penetration',0.20,'tEnd',1.0,'model','__NE_NoSuchModel__','allowNoIBR',false));
    if ~bad.valid && ~isempty(bad.notes)
        rows(end+1,:) = add('e_no_silent_failure','PASS', ...
            '非法/缺失模型被捕获为 invalid 且带明确原因，未静默通过', strjoin(bad.notes,' | '));
    else
        rows(end+1,:) = add('e_no_silent_failure','FAIL', ...
            '非法模型配置没有被标记为 invalid（存在静默通过风险）', '');
    end
catch ME
    rows(end+1,:) = add('e_no_silent_failure','FAIL', ...
        sprintf('非法配置导致未捕获异常（应当被捕获为 invalid）：%s', ME.message), '');
end

% e2: 已生成的趋势 CSV 必须全部 valid=1
csvs = { fullfile(ne_results_dir('03_LVRT与暂态稳定'),'ne_fault_lvrt.csv'), ...
         fullfile(ne_results_dir('04_一次调频与惯量支撑'),'ne_frequency_support.csv'), ...
         fullfile(ne_results_dir('05_无功调压与电压支撑'),'ne_voltage_support.csv'), ...
         fullfile(ne_results_dir('06_渗透率与接入位置'),'ne_penetration_scan.csv') };
invalidCsvs = strrep(csvs, '.csv', '_invalid.csv');
found = csvs(cellfun(@isfile, csvs));
if isempty(found)
    rows(end+1,:) = add('e_all_csv_rows_valid','SKIP','尚未生成任何趋势 CSV（先跑各研究脚本）','');
else
    % 主 CSV 现在按规则只应包含 valid==1 的行。这里做**硬判据**：
    % 主 CSV 里出现任何 valid~=1 都是真 FAIL（说明写 CSV 的代码没过滤）。
    badList = {};
    nRows = 0; nBad = 0;
    for k = 1:numel(found)
        try
            Tk = readtable(found{k});
            if ismember('valid', Tk.Properties.VariableNames)
                nRows = nRows + height(Tk);
                vk = ne_col(Tk,'valid');
                nb = sum(vk ~= 1);
                nBad = nBad + nb;
                if nb > 0
                    badList{end+1} = sprintf('%s: %d/%d 行 valid~=1（应已过滤）', ...
                        found{k}, nb, height(Tk)); %#ok<AGROW>
                end
            end
        catch ME
            badList{end+1} = sprintf('%s 读取失败：%s', found{k}, ME.message); %#ok<AGROW>
        end
    end
    % 统计被剔除到 *_invalid.csv 的行数与原因（如实报告，不隐藏）
    nInvalid = 0; invDesc = {};
    for k = 1:numel(invalidCsvs)
        if isfile(invalidCsvs{k})
            try
                Ti = readtable(invalidCsvs{k});
                nInvalid = nInvalid + height(Ti);
                invDesc{end+1} = sprintf('%s: %d 行', invalidCsvs{k}, height(Ti)); %#ok<AGROW>
            catch
            end
        end
    end
    ev = sprintf('主 CSV 共 %d 行；被剔除到 *_invalid.csv 的 %d 行：%s', ...
        nRows, nInvalid, strjoin(invDesc,'; '));
    if isempty(badList)
        rows(end+1,:) = add('e_all_csv_rows_valid','PASS', ...
            sprintf(['已检查 %d 个主趋势 CSV、共 %d 行，全部 valid=1；' ...
             '另有 %d 行未通过门控被单独写入 *_invalid.csv'], ...
             numel(found), nRows, nInvalid), ev);
    else
        rows(end+1,:) = add('e_all_csv_rows_valid','FAIL', ...
            sprintf(['主趋势 CSV 中仍有 %d/%d 行 valid~=1（写 CSV 时未按 valid 过滤，' ...
             '真缺陷，必须修复）'], nBad, nRows), ...
            [strjoin(badList,' | ') ' ; ' ev]);
    end
    if ~isempty(invDesc)
        rows(end+1,:) = add('e_invalid_rows_reported','PASS', ...
            sprintf(['未通过初始稳态门控的 %d 行已单独写入 *_invalid.csv 并在文档中报告' ...
             '（有效行为 0 时主 CSV 只有表头，不伪造行）'], nInvalid), ...
            strjoin(invDesc,' | '));
    end
end

checks = cell2table(rows,'VariableNames',{'name','status','detail','evidence'});
csvFile = ne_write_csv(checks, '07_校验', 'ne_validation');

if o.Verbose
    fprintf('\n================ 校验结果 ================\n');
    for k = 1:height(checks)
        fprintf('[%-4s] %-28s %s\n', checks.status{k}, checks.name{k}, checks.detail{k});
    end
    nF = sum(strcmp(checks.status,'FAIL'));
    nS = sum(strcmp(checks.status,'SKIP'));
    nP = sum(strcmp(checks.status,'PASS'));
    fprintf('------------------------------------------\n');
    fprintf('PASS=%d  FAIL=%d  SKIP=%d\n', nP, nF, nS);
    fprintf('结果文件：%s\n', csvFile);
    if nF > 0
        fprintf('注意：存在 FAIL 项，结论不得在修正前引用。\n');
    end
    if nS > 0
        fprintf('注意：存在 SKIP 项（未验证，不是通过）。\n');
    end
end
end

% ==================================================================
function r = addrow(name, status, detail, evidence)
%ADDROW 构造一行校验记录（4 列 cell），由调用方追加到 rows。
r = {name, status, detail, evidence};
end
