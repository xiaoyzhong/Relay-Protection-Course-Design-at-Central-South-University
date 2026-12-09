function root=project_setup()
% 配置IEEE9交付工程所需路径，不把archive旧文件加入MATLAB路径。
root=fileparts(mfilename('fullpath'));
paths={fullfile(root,'src','core'),fullfile(root,'src','synchronization'), ...
       fullfile(root,'src','control'),fullfile(root,'src','stability'), ...
       fullfile(root,'src','theory'), ...
       fullfile(root,'ui'),fullfile(root,'models')};
for k=1:numel(paths),addpath(paths{k});end
cd(root);
end
