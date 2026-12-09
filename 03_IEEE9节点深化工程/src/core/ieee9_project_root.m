function root=ieee9_project_root()
% 返回IEEE9课程设计工程根目录。
root=fileparts(fileparts(fileparts(mfilename('fullpath'))));
end
