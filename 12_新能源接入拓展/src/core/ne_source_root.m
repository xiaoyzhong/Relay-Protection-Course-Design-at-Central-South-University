function root = ne_source_root()
%NE_SOURCE_ROOT 定位相邻的 IEEE 9 节点工程，供读取参数和基线模型。
root = fullfile(fileparts(ne_project_root()),'03_IEEE9节点深化工程');
if ~isfolder(root)
    error('ne_source_root:notFound', ...
        '找不到源工程 03_IEEE9节点深化工程，请检查目录布局。');
end
end
