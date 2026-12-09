function nSet = ne_ibr_set(mdl, opt)
%NE_IBR_SET  按 ne_ibr_spec 契约，把一组 IBR 参数写入模型的参数常数块。
%
%   nSet = ne_ibr_set(mdl, opt)
%
%   opt 字段（全部可选）：
%     P_ne_total_pu  三处 IBR 的**总有功注入** / pu(100 MVA)，平均分配到各接入点
%     Q_ne_total_pu  三处 IBR 的**总无功注入** / pu(100 MVA)
%     enable         true/false，是否投入 IBR
%     droopOn        true/false，P–f / Q–V 下垂是否投入
%     droopF, droopV 直接指定下垂系数（覆盖 droopOn）
%     Vref, fref     电压/频率参考
%     vsgOn          VSG 惯量支撑
%     lvrt           LVRT 不脱网
%     trip           强制脱网
%     Sbase_each     单个接入点容量基准 / VA
%     verbose        打印每个被写入的块
%
%   返回成功写入的参数个数 nSet。
%
%   ==== 为什么不用函数句柄结构体 ====
%   早期实现把 set/setAll 作为函数句柄塞进结构体返回，函数体里再回头查
%   ibr.spec / ibr.buses 字段。MATLAB 在运行时对该模式报
%   "无法识别的字段名称 spec" / "输入参数太多"，而且被上层 try/catch 吞掉，
%   导致 IBR 参数**静默写不进去**（仿真照跑、结果却是默认参数）—— 这是最
%   危险的一类缺陷。现在改为普通函数 + 显式块路径，失败即抛异常，不会静默。
spec = ne_ibr_spec();
if ~isfile(spec.file)
    error('ne_ibr_set:noModel','IBR 模型不存在：%s', spec.file);
end
if ~bdIsLoaded(spec.model)
    load_system(spec.file);
end
mdl = char(mdl);
if ~strcmp(mdl, spec.model)
    error('ne_ibr_set:wrongModel', ...
        'IBR 参数只能写入 %s（收到 %s）', spec.model, mdl);
end

buses = spec.buses;
n = numel(buses);
nSet = 0;

% 先确认所有契约块都存在，缺一个就报错（避免"部分写入"的半成品状态）
miss = {};
for b = buses
    f = fieldnames(spec.parTemplate);
    for k = 1:numel(f)
        nm  = sprintf(spec.parTemplate.(f{k}), b);
        blk = [mdl '/' nm];
        if getSimulinkBlockHandle(blk) == -1
            miss{end+1} = blk; %#ok<AGROW>
        end
    end
end
if ~isempty(miss)
    error('ne_ibr_set:missingBlocks', ...
        ['IBR 模型缺少 %d 个契约参数块（接口契约见 src/studies/ne_ibr_spec.m）。\n' ...
         '  前几个缺失块：%s'], numel(miss), strjoin(miss(1:min(5,numel(miss))), '\n    '));
end

% ---- 逐项写入（辅助函数，显式块路径） ----
    function setp(b, key, val)
        nm  = sprintf(spec.parTemplate.(key), b);
        blk = [mdl '/' nm];
        set_param(blk, 'Value', num2str(val, 12));
        nSet = nSet + 1;
        if isfield(opt,'verbose') && opt.verbose
            fprintf('    %s = %g\n', nm, val);
        end
    end

for k = 1:n
    b = buses(k);
    % Vref 允许是标量（全部相同）或长度 = 接入点数的向量（逐母线给基态电压）
    if isfield(opt,'Vref') && ~isempty(opt.Vref)
        vr = opt.Vref;
        if numel(vr) > 1
            assert(numel(vr) == n, 'ne_ibr_set:badVref', ...
                'Vref 向量长度 %d 与接入点数 %d 不一致', numel(vr), n);
            setp(b,'Vref', vr(k));
        else
            setp(b,'Vref', vr);
        end
    end
    if isfield(opt,'Sbase_each') && ~isempty(opt.Sbase_each)
        setp(b,'Sbase', opt.Sbase_each);
    end
    if isfield(opt,'enable') && ~isempty(opt.enable)
        setp(b,'Enable', double(opt.enable));
    end
    if isfield(opt,'P_ne_total_pu') && ~isempty(opt.P_ne_total_pu)
        % 总注入平均分配到各接入点；契约里 P_ref 的单位是 MW（正 = 注入电网）
        setp(b,'Pref', opt.P_ne_total_pu/n*100);
    end
    if isfield(opt,'Q_ne_total_pu') && ~isempty(opt.Q_ne_total_pu)
        setp(b,'Qref', opt.Q_ne_total_pu/n*100);
    end
    if isfield(opt,'droopOn') && ~isempty(opt.droopOn)
        setp(b,'droopF', double(opt.droopOn)*0.05);
        setp(b,'droopV', double(opt.droopOn)*0.05);
    end
    if isfield(opt,'droopF') && ~isempty(opt.droopF), setp(b,'droopF', opt.droopF); end
    if isfield(opt,'droopV') && ~isempty(opt.droopV), setp(b,'droopV', opt.droopV); end
    if isfield(opt,'fref')   && ~isempty(opt.fref),   setp(b,'fref',   opt.fref);   end
    if isfield(opt,'vsgOn')  && ~isempty(opt.vsgOn),  setp(b,'VSG',    double(opt.vsgOn));  end
    if isfield(opt,'lvrt')   && ~isempty(opt.lvrt),   setp(b,'LVRT',   double(opt.lvrt));   end
    if isfield(opt,'trip')   && ~isempty(opt.trip),   setp(b,'Trip',   double(opt.trip));   end
end
end
