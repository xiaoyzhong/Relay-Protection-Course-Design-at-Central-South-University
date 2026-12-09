function d = ne_results_dir(sub)
%NE_RESULTS_DIR 返回结果目录（不存在则创建）。
%   d = ne_results_dir()            返回 results 根目录
%   d = ne_results_dir('01_基线')   返回 results\01_基线
%
%   本工程的结果一律写入自己的 results 目录，绝不写入源工程。
if nargin < 1 || isempty(sub)
    d = fullfile(ne_project_root(),'results');
else
    d = fullfile(ne_project_root(),'results',sub);
end
if ~isfolder(d), mkdir(d); end
end
