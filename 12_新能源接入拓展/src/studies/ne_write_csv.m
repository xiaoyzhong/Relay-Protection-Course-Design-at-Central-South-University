function csvFile = ne_write_csv(T, subdir, name)
%NE_WRITE_CSV  把 table 写入 results/<subdir>/<name>.csv，并返回完整路径。
if nargin < 2 || isempty(subdir), subdir = '99_临时'; end
if nargin < 3 || isempty(name), name = 'table'; end
d = ne_results_dir(subdir);
csvFile = fullfile(d, [name '.csv']);
writetable(T, csvFile, 'Encoding','UTF-8');
end
