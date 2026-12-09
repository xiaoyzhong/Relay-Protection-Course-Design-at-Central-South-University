function mdl = ne_model_file(mdl)
%NE_MODEL_FILE 返回本工程 models 目录下模型文件的完整路径。
if nargin < 1, mdl = 'IEEE9_NE_Phasor'; end
mdl = fullfile(ne_project_root(),'models',[mdl '.slx']);
end
