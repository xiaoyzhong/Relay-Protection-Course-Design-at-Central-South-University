function ibr = ne_ibr_interface(mdl)
%NE_IBR_INTERFACE  按 ne_ibr_spec 的契约，探测并封装指定模型里的 IBR 参数块。
%
%   ibr = ne_ibr_interface(mdl)
%
%   返回：
%     ibr.available  true 当且仅当模型存在且契约要求的参数块齐全
%     ibr.buses      已发现的 IBR 接入母线
%     ibr.par        参数块实际路径（struct，字段 = <bus>x<param>）
%     ibr.log        记录变量名（struct，字段 = <bus>x<signal>）
%     ibr.missing    缺失项列表（cellstr），available=false 时给出原因
%     ibr.set(bus,name,value)  设置某参数（值以 ASCII 数值字符串写入）
%     ibr.setAll(opt)          按 opt 结构批量设置全部接入点
%     ibr.read(bus,name)       读取某参数
%
%   设计意图：研究脚本永不硬编码 VRE 模型的内部结构；模型缺失或契约不满足时
%   返回 available=false 且给出**可读的原因**，让上层决定报错还是降级。

spec = ne_ibr_spec();

% ==== 与传入模型绑定（重要修正）====
% 早期版本无论传入什么 mdl 都用 spec.model 找块，导致对**基线模型**也返回
% available=true，于是 run_ne_case 会拿 IBR 句柄去写基线模型并报错中止工况
% （b 项 Psync(pen=0)=NaN 的根因）。现在严格绑定 mdl：
%   mdl 为空 / 不是 VRE 模型 / VRE 模型不可用  -> available=false
if nargin < 1 || isempty(mdl), mdl = ''; end
mdl = char(mdl);

% ==== 结构体构造顺序很重要 ====
% set/read/setAll/has 是**函数句柄**，被调用时第一个入参就是调用者拿到的那个
% 结构体。因此这里必须先把函数句柄需要的**公共字段**（spec / par / log / buses）
% 全部赋值，再挂句柄；否则会出现 "无法识别的字段名称 spec" 这类运行时错误
% （曾经的真实缺陷，且被 try/catch 吞掉导致参数静默写不进去）。
ibr = struct();
ibr.available = false;
ibr.buses     = spec.buses;
ibr.spec      = spec;
ibr.par       = struct();
ibr.log       = struct();
ibr.missing   = {};
ibr.reason    = '';
% 句柄在公共字段之后挂载（此时 spec/par 已是确定字段，方法内可安全读取）
ibr.set    = @do_set;
ibr.setAll = @do_setAll;
ibr.read   = @do_read;
ibr.has    = @do_has;

if ~strcmp(mdl, spec.model)
    ibr.reason = sprintf(['该模型不是新能源模型（收到 "%s"，契约模型为 "%s"）：' ...
        'IBR 接口不可用。'], mdl, spec.model);
    return
end
if ~isfile(spec.file)
    ibr.reason = sprintf('新能源模型文件不存在：%s', spec.file);
    ibr.missing = {spec.file};
    return
end
if ~bdIsLoaded(spec.model)
    try
        load_system(spec.file);
    catch ME
        ibr.reason = sprintf('新能源模型无法加载：%s', ME.message);
        return
    end
end

miss = {};
par = struct();
for b = spec.buses
    f = fieldnames(spec.parTemplate);
    for k = 1:numel(f)
        nm  = sprintf(spec.parTemplate.(f{k}), b);
        blk = [spec.model '/' nm];
        if getSimulinkBlockHandle(blk) == -1
            miss{end+1} = blk; %#ok<AGROW>
        else
            par.(sprintf('b%d_%s',b,f{k})) = blk;
        end
    end
end
if ~isempty(miss)
    ibr.missing = miss;
    ibr.reason = sprintf(['新能源模型 %s 存在，但缺少 %d 个契约参数块（' ...
        '详见 ibr.missing；接口契约见 src/studies/ne_ibr_spec.m）'], spec.model, numel(miss));
    ibr.par = par;
    return
end

% ---- 记录变量名 ----
lg = struct();
for b = spec.buses
    f = fieldnames(spec.logTemplate);
    for k = 1:numel(f)
        lg.(sprintf('b%d_%s',b,f{k})) = sprintf(spec.logTemplate.(f{k}), b);
    end
end

ibr.par       = par;
ibr.log       = lg;
ibr.available = true;
ibr.reason    = 'OK';
end

% ==================================================================
function ok = do_has(ibr, bus, name)
ok = isfield(ibr.par, sprintf('b%d_%s', bus, name));
end

function v = do_read(ibr, bus, name)
key = sprintf('b%d_%s', bus, name);
assert(isfield(ibr.par,key), 'ne_ibr_interface:noParam', 'IBR 参数不存在：%s', key);
v = get_param(ibr.par.(key), 'Value');
end

function do_set(ibr, bus, name, value)
key = sprintf('b%d_%s', bus, name);
assert(isfield(ibr.par,key), 'ne_ibr_interface:noParam', 'IBR 参数不存在：%s', key);
set_param(ibr.par.(key), 'Value', num2str(value, 12));
end

function do_setAll(ibr, opt)
% opt 字段（全部可选）：penetration, type, droopOn, vsgOn, lvrt, trip,
%   P_ne_total_pu(总注入 pu@100MVA), Vref, droopV, droopF, Sbase_each
%
% buses 直接取 ne_ibr_spec()，不从入参结构体里查字段 —— 入参是调用时的
% 结构体快照，依赖字段查找曾在运行时报 "无法识别的字段名称 spec"，而且被
% 上层 try/catch 吞掉导致参数静默写不进去（危险）。这里取常量来源，根除该风险。
spec  = ne_ibr_spec();
buses = spec.buses;
n = numel(buses);
for k = 1:n
    b = buses(k);
    if isfield(opt,'Sbase_each') && ~isempty(opt.Sbase_each)
        do_set(ibr, b, 'Sbase', opt.Sbase_each);
    end
    if isfield(opt,'penetration') && ~isempty(opt.penetration)
        do_set(ibr, b, 'Enable', double(opt.penetration > 0));
    end
    if isfield(opt,'P_ne_total_pu') && ~isempty(opt.P_ne_total_pu)
        % 总注入平均分配到 3 个接入点（潮流层面等价于分散接入）
        do_set(ibr, b, 'Pref', opt.P_ne_total_pu/n*100);   % 块单位 MW
    end
    if isfield(opt,'Q_ne_total_pu') && ~isempty(opt.Q_ne_total_pu)
        do_set(ibr, b, 'Qref', opt.Q_ne_total_pu/n*100);
    end
    if isfield(opt,'droopOn')
        do_set(ibr, b, 'droop_f', opt.droopOn*0.05);
        do_set(ibr, b, 'droop_v', opt.droopOn*0.05);
    end
    if isfield(opt,'droopF') && ~isempty(opt.droopF)
        do_set(ibr, b, 'droop_f', opt.droopF);
    end
    if isfield(opt,'droopV') && ~isempty(opt.droopV)
        do_set(ibr, b, 'droop_v', opt.droopV);
    end
    if isfield(opt,'Vref') && ~isempty(opt.Vref)
        do_set(ibr, b, 'Vref', opt.Vref);
    end
    if isfield(opt,'vsgOn')
        do_set(ibr, b, 'VSG', double(opt.vsgOn));
    end
    if isfield(opt,'lvrt')
        do_set(ibr, b, 'LVRT', double(opt.lvrt));
    end
    if isfield(opt,'trip')
        do_set(ibr, b, 'Trip', double(opt.trip));
    end
end
end
