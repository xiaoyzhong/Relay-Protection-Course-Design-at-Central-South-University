function root = ne_project_root()
%NE_PROJECT_ROOT 返回本拓展工程根目录（本文件所在目录的上两级）。
root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
end
