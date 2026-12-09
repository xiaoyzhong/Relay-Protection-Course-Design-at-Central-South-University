function d = ne_set_dispatch(mdl, P_ne_total, busWeight, varargin)
%NE_SET_DISPATCH  统一的新能源出力 + 同步机减发调度入口（幂等）。
%
%   d = NE_SET_DISPATCH(mdl, P_ne_total, busWeight)
%   d = NE_SET_DISPATCH(mdl, P_ne_total, busWeight, 'QRef',0.1,'DroopF',0.05, ...
%                       'DroopV',0.05,'Enable',1,'Verbose',true)
%
%   mdl          模型名（默认 'IEEE9_NE_Phasor_VRE'）
%   P_ne_total   新能源总注入 / pu（100 MVA 系统基准，注入电网为正）
%   busWeight    三个接入点的分配权重（默认均分 [1 1 1]）
%
%   行为：
%     1) 按权重把 P_ne_total 写入 NE_IBR<bus>_P_ref（块单位 MW，
%        即 pu@100MVA x 100），QRef 同理写入 _Q_ref（Mvar）；
%     2) 同步机按 G3 -> G2 -> G1 顺序**同量减发**（MW 守恒）：
%          Pm_own_new = Pm_own_base - 减发MW / machineMVA
%        基线 Pm 从模型内的 NE_DISP_PmBase_G1/2/3 常数块读取，
%        因此本函数是**幂等**的（重复调用不会累积减发）；
%     3) P_ne_total = 0 时恢复基线（P_ref=0、Enable=0、Pm 回到基线值）。
%
%   为什么必须同量减发：
%     相量模型没有无穷大电网支撑，全网功率必须自平衡。
%     若只注入 IBR 出力而不减发同步机，系统会离开原工作点漂移，
%     对比工况之间不可比（频率、电压都会整体偏移，见 docs/模型搭建记录.md）。
%
%   注意单位链（极易出错）：
%     G*_Pm 常数块      = 机组**自身容量基准** pu
%     NE_IBR*_P_ref    = MW（= 100 MVA 系统基准 pu x 100）
%     换算：Pm_own -= 减发MW / (machineMVA/1e6)
%
%   返回 d：requested_pu / Pne_mw / share_mw / Pm_own_new / reduced_mw / note

ip = inputParser;
addParameter(ip,'model','IEEE9_NE_Phasor_VRE',@(x)ischar(x)||isstring(x));
addParameter(ip,'QRef',0,@(x)isnumeric(x)&&isscalar(x));      % 总无功 / pu@100MVA
addParameter(ip,'DroopF',[],@(x)isempty(x)||isnumeric(x));
addParameter(ip,'DroopV',[],@(x)isempty(x)||isnumeric(x));
addParameter(ip,'Enable',[],@(x)isempty(x)||isnumeric(x));
addParameter(ip,'Verbose',false,@(x)islogical(x)||ismember(x,[0 1]));
parse(ip,varargin{:});
o = ip.Results;
if nargin < 1 || isempty(mdl), mdl = o.model; end
if nargin < 2 || isempty(P_ne_total), P_ne_total = 0; end

p = ne_parameters();
buses = p.neBusCandidates(:)';
nb = numel(buses);
if nargin < 3 || isempty(busWeight), busWeight = ones(1,nb); end
wt = busWeight(:)'/sum(busWeight);

if ~bdIsLoaded(mdl), load_system(ne_model_file(mdl)); end

% ---- 1) IBR 出力 ----
En = o.Enable;
if isempty(En), En = double(P_ne_total > 1e-9); end
for k=1:nb
    b = buses(k);
    set_param(sprintf('%s/NE_IBR%d_P_ref',mdl,b),'Value', ...
        num2str(P_ne_total*wt(k)*100,'%.10g'));
    set_param(sprintf('%s/NE_IBR%d_Q_ref',mdl,b),'Value', ...
        num2str(o.QRef*wt(k)*100,'%.10g'));
    set_param(sprintf('%s/NE_IBR%d_Enable',mdl,b),'Value',num2str(En));
    if ~isempty(o.DroopF)
        set_param(sprintf('%s/NE_IBR%d_droop_f',mdl,b),'Value',num2str(o.DroopF));
    end
    if ~isempty(o.DroopV)
        set_param(sprintf('%s/NE_IBR%d_droop_v',mdl,b),'Value',num2str(o.DroopV));
    end
end

% ---- 2) 同步机同量减发（G3 -> G2 -> G1）----
PmBase = zeros(1,3);
for g=1:3
    PmBase(g) = str2double(get_param(sprintf('%s/NE_DISP_PmBase_G%d',mdl,g),'Value'));
end
PmNew  = PmBase;
redMW  = P_ne_total*p.Sbase/1e6;          % 需要减发的 MW
left   = redMW;
for g = [3 2 1]
    avail = PmBase(g)*p.machineMVA(g)/1e6;      % 该机当前机械功率 / MW
    take  = min(max(left,0), max(avail,0));
    PmNew(g) = PmBase(g) - take*1e6/p.machineMVA(g);
    left = left - take;
end
for g=1:3
    set_param(sprintf('%s/G%d_Pm',mdl,g),'Value',num2str(PmNew(g),'%.10g'));
end

d = struct();
d.requested_pu  = P_ne_total;
d.QRef_pu       = o.QRef;
d.Pne_mw        = P_ne_total*p.Sbase/1e6;
d.share_mw      = d.Pne_mw*wt;
d.PmBase_own    = PmBase;
d.Pm_own_new    = PmNew;
d.reduced_mw    = redMW - left;
d.unreduced_mw  = left;
d.note          = 'IBR 注入 MW 与同步机减发 MW 相等；Pm 常数块单位为机组自身容量 pu';
if o.Verbose
    fprintf('ne_set_dispatch: P_ne=%.4f pu (%.3f MW)，分配 %s MW\n', ...
        P_ne_total, d.Pne_mw, mat2str(round(d.share_mw,4)));
    fprintf('  同步机减发: G3 %.4f->%.6f, G2 %.4f->%.6f, G1 %.4f->%.6f (own pu)\n', ...
        PmBase(3),PmNew(3),PmBase(2),PmNew(2),PmBase(1),PmNew(1));
    fprintf('  实际减发 %.3f MW（未减 %0.3f MW）\n', d.reduced_mw, d.unreduced_mw);
end
end
