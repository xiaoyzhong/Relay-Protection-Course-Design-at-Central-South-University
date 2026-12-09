% t_ibr_zero.m  诊断 pen>=0.08 时 IBR 出力读到 0 的问题
clear; clc;
addpath(fullfile(fileparts(fileparts(mfilename('fullpath'))),'core'));
ne_project_setup();
fid = fopen(fullfile(ne_results_dir('09_低渗透率扫描'),'diag_ibr_zero.txt'),'w','n','UTF-8');
lg = @(varargin) fprintf(fid,varargin{:});

mdl = 'IEEE9_NE_Phasor_VRE';
for pen = [0.05 0.08 0.10]
    lg('\n===== pen = %.3f =====\n', pen);
    try
        cfg = struct('penetration',pen,'bus',8,'droop',true,'droopF',0.20, ...
            'droopV',0,'fault',false,'tEnd',4.0,'allowNoIBR',(pen==0));
        r = run_ne_case(cfg);
        m = r.metrics;
        lg('valid=%d  pSync=%.4f  pIbr=%.4f  pGen=%.4f  maxSpeedDev=%.4e\n', ...
            r.valid, m.pSync_pu, m.pIbr_pu, m.pGen_pu, r.ssCheck.maxSpeedDev_pu);
        lg('verdict=%s  fNadir=%.6f  notes=%s\n', m.verdict, m.fNadir_pu, strjoin(string(r.notes),' | '));
        % 看 NE_IBR 记录信号
        try
            lg('ibrSteady_pu=%.6f  ibrPeak_pu=%.6f  ibrSteadyQ_pu=%.6f\n', ...
                m.ibrSteady_pu, m.ibrPeak_pu, m.ibrSteadyQ_pu);
        catch ME2
            lg('（ibr* 字段读取失败：%s）\n', ME2.message);
        end
    catch ME
        lg('运行异常：%s\n', ME.message);
    end
    % 直接读模型里被写入的 P_ref（确认指令是否真的写进模型）
    try
        if ~bdIsLoaded(mdl), load_system(ne_model_file(mdl)); end
        for b = [5 6 8]
            blk = sprintf('%s/NE_IBR%d_P_ref', mdl, b);
            if getSimulinkBlockHandle(blk) ~= -1
                lg('  %s = %s\n', blk, get_param(blk,'Value'));
            else
                lg('  %s 不存在\n', blk);
            end
        end
    catch ME3
        lg('读模型参数失败：%s\n', ME3.message);
    end
end
lg('\nDIAG_DONE\n');
fclose(fid);
type(fullfile(ne_results_dir('09_低渗透率扫描'),'diag_ibr_zero.txt'));
