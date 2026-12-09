function T = run_ne_all(varargin)
%RUN_NE_ALL 一键顺序运行新能源接入拓展的全部研究与校验。
%
%   T = RUN_NE_ALL()
%   T = RUN_NE_ALL('SkipStudies',true)   只跑校验
%   T = RUN_NE_ALL('Verbose',false)
%
%   运行顺序：
%     1. 校验基线模型副本与潮流基线；
%     2. 构建/确认新能源接入模型；
%     3. LVRT 与暂态稳定；
%     4. 一次调频与惯量支撑；
%     5. 无功调压与电压支撑；
%     6. 渗透率与接入位置扫描；
%     7. 汇总校验。
%
%   所有结果写入本工程 results 目录，不写入源工程 03_IEEE9节点深化工程。

ip = inputParser;
addParameter(ip,'SkipStudies',false,@(x)islogical(x)||ismember(x,[0 1]));
addParameter(ip,'Verbose',true,@(x)islogical(x)||ismember(x,[0 1]));
parse(ip,varargin{:});
skip = logical(ip.Results.SkipStudies);
verb = logical(ip.Results.Verbose);

ne_project_setup();
root = ne_project_root();
log = @(varargin) fprintf(varargin{:});

steps = {};
results = {};

steps{end+1} = '基线与模型检查';
results{end+1} = @() checkBaseline();

if ~skip
    steps{end+1} = 'LVRT 与暂态稳定';
    results{end+1} = @() runIfExist('run_ne_fault_lvrt');

    steps{end+1} = '一次调频与惯量支撑';
    results{end+1} = @() runIfExist('run_ne_frequency_support');

    steps{end+1} = '无功调压与电压支撑';
    results{end+1} = @() runIfExist('run_ne_voltage_support');

    steps{end+1} = '渗透率与接入位置扫描';
    results{end+1} = @() runIfExist('run_ne_penetration_scan');
end

steps{end+1} = '汇总校验';
results{end+1} = @() runIfExist('run_ne_validation');

n = numel(steps);
rows = cell(n,1);
t0 = tic;
for k = 1:n
    if verb, log('[%d/%d] %s ...\n',k,n,steps{k}); end
    ts = tic;
    try
        out = results{k}();
        rows{k} = struct('Step',string(steps{k}),'Status',"OK", ...
            'Seconds',toc(ts),'Message',string(summaryOf(out)));
        if verb, log('      OK (%.1f s)\n',toc(ts)); end
    catch ME
        rows{k} = struct('Step',string(steps{k}),'Status',"FAILED", ...
            'Seconds',toc(ts),'Message',string(ME.message));
        if verb, log('      失败：%s\n',ME.message); end
    end
end
T = struct2table(vertcat(rows{:}));

outDir = ne_results_dir('00_汇总');
writetable(T,fullfile(outDir,'ne_run_all_summary.csv'),'Encoding','UTF-8');
if verb
    disp(T);
    log('\n总耗时 %.1f s，汇总表：%s\n',toc(t0), ...
        fullfile(outDir,'ne_run_all_summary.csv'));
end
end

% ----------------------------------------------------------------------
function r = runIfExist(fname)
if exist(fname,'file') ~= 2
    error('run_ne_all:missing','研究脚本 %s.m 尚未实现。',fname);
end
r = feval(fname);
end

function s = summaryOf(out)
if isstruct(out) && isfield(out,'summary')
    s = char(string(out.summary));
elseif isstruct(out) && isfield(out,'metrics')
    s = '返回 metrics 结构体';
elseif ischar(out) || isstring(out)
    s = char(out);
else
    s = sprintf('返回 %s',class(out));
end
end

function r = checkBaseline()
p = ne_parameters();
mdlFile = ne_model_file('IEEE9_NE_Phasor');
assert(isfile(mdlFile),'基线模型不存在：%s',mdlFile);
lfFile = fullfile(ne_results_dir('01_基线与模型'),'ne_baseline_loadflow.mat');
assert(isfile(lfFile),'基线潮流结果不存在：%s',lfFile);
L = load(lfFile);
assert(isfield(L,'LF') && L.LF.status==1,'基线潮流未收敛。');

% 源工程必须保持不被改动
srcFile = fullfile(ne_source_root(),'models','IEEE9_SynchronousGridConnection_Phasor.slx');
md5 = Simulink.getFileChecksum(srcFile);
expected = 'C67C596616F66D2F8E84FA0145DC5F33';
srcOk = strcmp(md5,expected);

r = struct();
r.summary = sprintf('基线潮流迭代 %d 次；源工程校验和%s', ...
    L.LF.iterations, ternary(srcOk,'未变（合规）','已变化（异常）'));
r.sourceUnchanged = srcOk;
r.baselineIterations = L.LF.iterations;
r.params = p;
end

function y = ternary(c,a,b)
if c, y = a; else, y = b; end
end
