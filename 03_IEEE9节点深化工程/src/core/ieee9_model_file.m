function file=ieee9_model_file(modelName)
% 返回models目录中的模型绝对路径。
root=ieee9_project_root();
file=fullfile(root,'models',[char(modelName) '.slx']);
end
