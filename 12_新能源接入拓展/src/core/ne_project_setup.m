function root = ne_project_setup()
%NE_PROJECT_SETUP 配置本拓展工程的 MATLAB 路径 + **仿真环境防护**。
%   1) 只把本工程的 src 子目录加入路径并切换到工程根目录
%      （不加入源工程 03_IEEE9节点深化工程 的路径，保证两者互相独立）；
%   2) 把 MATLAB 的临时目录（tempdir，Simulink 仿真数据集/MAT 记录的落盘位置）
%      指向可用空间充足的盘，并在空间不足时**明确报警**。
%
%   磁盘空间不足会使 Simulink 自动丢弃数据集，导致输出为空。
%   配置后清除 tempdir 缓存并检查可用空间。

root = ne_project_root();

% ---- (2) tempdir 防护 ----
% 候选盘按优先级排列：H:（用户指定）优先，其余为空间不足时的自动兜底。
candidates = {'H:\nemodel_temp', 'F:\nemodel_temp', 'C:\nemodel_temp'};
MIN_FREE_GB = 5;                       % H: 上其它进程也写 temp，留足余量
try
    preferred = '';
    % 先看首选盘是否满足门限
    fb0 = -1;
    try
        if ~isfolder(candidates{1}), mkdir(candidates{1}); end
        fb0 = local_free_gb(candidates{1});
    catch
        fb0 = -1;
    end
    if isfinite(fb0) && fb0 >= MIN_FREE_GB
        preferred = candidates{1};
    else
        % 首选盘不可用或空间不足：在其余候选中挑可用空间最大的
        bestFree = -1;
        for k = 2:numel(candidates)
            cand = candidates{k};
            try
                if ~isfolder(cand), mkdir(cand); end
            catch
                continue;
            end
            fb = local_free_gb(cand);
            if ~isfinite(fb), fb = 0; end
            if fb > bestFree, bestFree = fb; preferred = cand; end
        end
        warning('ne_project_setup:hTempInsufficient', ...
            ['首选临时目录所在盘可用空间仅 %.2f GB（门限 %.0f GB），已自动改用 %s。\n' ...
             '  可释放首选盘空间后重试。'], ...
            fb0, MIN_FREE_GB, preferred);
    end

    setenv('TEMP', preferred);
    setenv('TMP',  preferred);
    clear tempdir;                      % 清缓存，使 setenv 立即生效
    td = tempdir();
    freeGB = local_free_gb(td);
    if isfinite(freeGB) && freeGB < MIN_FREE_GB
        warning('ne_project_setup:lowTempSpace', ...
            ['MATLAB 临时目录所在盘可用空间仅 %.2f GB（< %.0f GB）：%s\n' ...
             '  Simulink 可能因空间不足**自动删除仿真数据集**，导致 out.get(...) 全部为空、' ...
             '结果静默变成 NaN。\n' ...
             '  请把 TEMP/TMP 指到空间充足的盘（当前已选 %s）。'], ...
            freeGB, MIN_FREE_GB, td, preferred);
    end
catch ME
    warning('ne_project_setup:tempFixFailed', ...
        'tempdir 防护未生效：%s（当前 tempdir=%s）', ME.message, tempdir());
end

% ---- (1) 路径 ----
paths = { fullfile(root,'src','core'), ...
          fullfile(root,'src','baseline'), ...
          fullfile(root,'src','build'), ...
          fullfile(root,'src','control'), ...
          fullfile(root,'src','studies'), ...
          fullfile(root,'src','figures'), ...
          fullfile(root,'models') };
for k = 1:numel(paths)
    if isfolder(paths{k}), addpath(paths{k}); end
end
cd(root);
end
% ----------------------------------------------------------------------
function gb = local_free_gb(p)
%LOCAL_FREE_GB 返回路径所在盘的可用空间 / GB（失败返回 NaN）
gb = NaN;
try
    f = java.io.File(p);
    gb = f.getUsableSpace()/1e9;
catch
    try
        d = regexp(p,'^[A-Za-z]:','match','once');
        if ~isempty(d)
            cmd = sprintf('dir %s', d);
            [~,txt] = system(cmd);
            tok = regexp(txt,'([\d,\.]+)\s*(bytes|字节)\s*(free|可用)','tokens','once');
            if ~isempty(tok)
                gb = str2double(strrep(tok{1},',',''))/1e9;
            end
        end
    catch
    end
end
end
