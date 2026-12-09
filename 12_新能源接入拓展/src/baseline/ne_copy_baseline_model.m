function info = ne_copy_baseline_model(varargin)
%NE_COPY_BASELINE_MODEL 复制 IEEE9 相量模型作为本工程的基线模型。
%
%   info = NE_COPY_BASELINE_MODEL()
%   info = NE_COPY_BASELINE_MODEL('SourceModel',name,'TargetModel',name)
%
%   从源工程 03_IEEE9节点深化工程\models 复制一份相量模型到本工程 models 目录，
%   并改名为本工程专用名字。**只读取源工程，不写入、不保存源工程**。
%
%   返回 info 含源文件哈希、目标路径等，便于溯源。

ip = inputParser;
addParameter(ip,'SourceModel','IEEE9_SynchronousGridConnection_Phasor',@(x)ischar(x)||isstring(x));
addParameter(ip,'TargetModel','IEEE9_NE_Phasor',@(x)ischar(x)||isstring(x));
addParameter(ip,'SourceRoot',ne_source_root(),@(x)ischar(x)||isstring(x));
addParameter(ip,'Verbose',true,@(x)islogical(x)||ismember(x,[0 1]));
parse(ip,varargin{:});
srcModel = char(ip.Results.SourceModel);
tgtModel = char(ip.Results.TargetModel);
srcRoot  = char(ip.Results.SourceRoot);

srcFile = fullfile(srcRoot,'models',[srcModel '.slx']);
assert(isfile(srcFile), '源模型不存在：%s', srcFile);
dstFile = ne_model_file(tgtModel);

% 记录源文件指纹
md5src = Simulink.getFileChecksum(srcFile);

modelsDir = fullfile(ne_project_root(),'models');
if ~isfolder(modelsDir), mkdir(modelsDir); end

% 若目标模型已加载则先卸载
if bdIsLoaded(tgtModel)
    close_system(tgtModel,0);
end
if isfile(dstFile)
    delete(dstFile);
end
copyfile(srcFile,dstFile);

% 校验：复制后源文件指纹必须不变
md5srcAfter = Simulink.getFileChecksum(srcFile);
assert(strcmp(md5src,md5srcAfter), '源模型在复制过程中被改动，已中止。');

info = struct();
info.sourceModel = srcModel;
info.sourceFile  = srcFile;
info.sourceChecksum = md5src;
info.targetModel = tgtModel;
info.targetFile  = dstFile;
info.targetChecksum = Simulink.getFileChecksum(dstFile);

if ip.Results.Verbose
    fprintf('基线模型已复制（源工程只读）：\n');
    fprintf('  源  : %s\n        checksum %s\n', srcFile, md5src);
    fprintf('  目标: %s\n        checksum %s\n', dstFile, info.targetChecksum);
end
end
