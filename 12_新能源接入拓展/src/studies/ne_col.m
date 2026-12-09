function v = ne_col(T, name)
%NE_COL  从 table 中取出一列并保证返回**数值数组**。
%
%   v = ne_col(T, name)
%
%   为什么需要它：cell2table 在列里混有字符串与数值时，会把该列存成 cell
%   数组；此时 T.valid 是 cell，直接写 T(T.valid,:) 或 T.valid==1 会报
%   "数组索引必须为正整数或逻辑值"或给出错误结果。统一经本函数转换。

if ~ismember(name, T.Properties.VariableNames)
    error('ne_col:noSuchColumn','表里没有列 %s（现有列：%s）', name, strjoin(T.Properties.VariableNames,', '));
end
v = T.(name);
if iscell(v)
    % cell 列：优先尝试直接 cell2mat（数值/逻辑 cell）；失败则逐元素转换
    try
        v = cell2mat(v);
    catch
        v = cellfun(@element_to_num, v);
    end
end
if islogical(v)
    v = double(v);
end
if ~isnumeric(v)
    v = cellfun(@element_to_num, num2cell(v));
end
v = double(v);
v = v(:);
end

function n = element_to_num(x)
if islogical(x) || isnumeric(x)
    n = double(x);
elseif ischar(x) || isstring(x)
    n = str2double(x);
    if isnan(n), n = 0; end
else
    n = NaN;
end
end
