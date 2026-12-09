function ne_model_reset(mdl)
%NE_MODEL_RESET  把模型从内存中卸载并从磁盘重新装载（**不保存**任何修改）。
%
%   ne_model_reset(mdl)
%
%   用途：当需要"回到磁盘上的干净模型"时显式调用。绝大多数研究工况**不需要**
%   调用它 —— ne_model_prepare 是幂等装配，重复调用不会重复添加装配块，也不会
%   清掉调用方刚设置的故障时刻/负荷阶跃（无条件重载曾导致故障工况跑成无故障）。
%
%   本函数永不调用 save_system，因而磁盘上的 .slx 不会被改动。

if nargin < 1 || isempty(mdl), mdl = 'IEEE9_NE_Phasor'; end
mdl = char(mdl);
if bdIsLoaded(mdl)
    close_system(mdl, 0);   % 0 = 丢弃内存中的改动，不保存
end
f = ne_model_file(mdl);
if isfile(f)
    load_system(f);
end
end
