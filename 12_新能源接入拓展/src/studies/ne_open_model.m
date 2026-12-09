function ne_open_model(cfg)
%NE_OPEN_MODEL  兼容入口：打开本工程模型并置为"研究就绪"状态。
%   等价于 ne_model_prepare(cfg)。保留本函数是为了让 README 与 run_ne_all
%   里的调用名保持稳定；实际装配逻辑全部在 ne_model_prepare 中。
%
%   本函数（以及 ne_model_prepare）绝不调用 save_system，源工程目录只读。
%   见 ne_model_prepare 的文件头，了解"为什么默认不重解潮流"。
if nargin < 1, cfg = struct(); end %#ok<NASGU>
info = ne_model_prepare(cfg); %#ok<NASGU>
end
