function folder=ieee9_results_dir(category)
% 返回统一结果目录；需要时自动建立。
folder=fullfile(ieee9_project_root(),'results','2026-09-12');
if nargin>0 && strlength(string(category))>0, folder=fullfile(folder,char(category)); end
if ~exist(folder,'dir'),mkdir(folder);end
end
