function result = run_single_psb_case(delta_U,delta_f,delta_phi,t_close,varargin)
%RUN_SINGLE_PSB_CASE 运行一次真实的SPS/PSB同步发电机并网仿真。
%
% result = run_single_psb_case(delta_U,delta_f,delta_phi,t_close)
%
% 输入：
%   delta_U   发电机端电压偏差（pu，例如+5%写0.05）
%   delta_f   发电机频率相对50 Hz的偏差（Hz）
%   delta_phi 断路器合闸瞬间的目标相角差（deg）
%   t_close   三相断路器合闸时刻（s）
%
% 名值参数：
%   StopTime   仿真结束时间，默认 max(0.50,t_close+0.30)
%   SaveResult 是否保存MAT和CSV，默认 false
%   OutputDir  保存目录，默认 results/live_runs/yyyy-mm-dd
%   CaseName   工况名称

validateattributes(delta_U,{'numeric'},{'scalar','finite','>=',-0.30,'<=',0.30});
validateattributes(delta_f,{'numeric'},{'scalar','finite','>=',-2,'<=',2});
validateattributes(delta_phi,{'numeric'},{'scalar','finite','>=',-180,'<=',180});
validateattributes(t_close,{'numeric'},{'scalar','finite','positive'});

projectRoot = fileparts(fileparts(mfilename('fullpath')));
todayText = char(datetime('now','Format','yyyy-MM-dd'));
defaultOutput = fullfile(projectRoot,'results','live_runs',todayText);
p = inputParser;
addParameter(p,'StopTime',max(0.50,t_close+0.30),@(x)isnumeric(x)&&isscalar(x)&&x>t_close);
addParameter(p,'SaveResult',false,@(x)islogical(x)||ismember(x,[0 1]));
addParameter(p,'OutputDir',defaultOutput,@(x)ischar(x)||isstring(x));
addParameter(p,'CaseName','自定义工况',@(x)ischar(x)||isstring(x));
parse(p,varargin{:});
opt = p.Results;

modelFile = fullfile(projectRoot,'models','psb_generator_sync_demo.slx');
% 先加载模型，使接口准备函数不再执行“加载—保存—关闭—重新加载”。
% 这不改变电气参数，仅减少UI单次实算和批处理的冷启动开销。
load_system(modelFile);
iface = prepare_psb_live_model(modelFile);

slip = delta_f/50;
speedDeviationPercent = 100*slip;
nominal = str2num(get_param(iface.Machine,'NominalParameters')); %#ok<ST2NM>
nominalGridVoltage = nominal(2);
% 机械补偿后同步机空载基准重新回到额定电压。实时工况将无穷大电网统一
% 为额定10.5 kV，并按E约正比于omega*Vf补偿频差造成的电压交叉耦合。
vf = (1 + delta_U)/max(1+slip,eps);
gridPhase = str2num(get_param(iface.Grid,'PhaseAngle')); %#ok<ST2NM>
if isempty(gridPhase),gridPhase=0;end
% SPS同步机转子初角与三相电源A相采用不同参考轴。对于本模型，开路端电压
% 相角约为 rotorAngle + 90 deg；故依据已标定的电网PhaseAngle自动换算，
% 保证函数输入delta_phi表示断路器两侧真正的电压初相角差。
phaseReferenceBias = 90-gridPhase(1);
initialVoltagePhase = delta_phi-360*delta_f*t_close;
rotorInitialAngle = initialVoltagePhase-phaseReferenceBias;
initialConditions = sprintf('[%.12g %.12g 0 0 0 0 0 0 %.12g]', ...
    speedDeviationPercent,rotorInitialAngle,vf);

% 原模型的Pm=0会使断开运行的转子因机械阻尼持续降速，导致名义Δf=0
% 在合闸前已不再是50 Hz。读取同步机 Mechanical=[H F p] 中的F，
% 以 Pm=F*omega^2 近似补偿空载机械损耗，使设定频差保持到合闸前。
mechanical = str2num(get_param(iface.Machine,'Mechanical')); %#ok<ST2NM>
if numel(mechanical)>=2
    noLoadPm = mechanical(2)*(1+slip)^2;
else
    noLoadPm = 0;
end

simIn = Simulink.SimulationInput(iface.Model);
simIn = simIn.setBlockParameter(iface.Machine,'InitialConditions',initialConditions);
simIn = simIn.setBlockParameter(iface.MechanicalPower,'Value',num2str(noLoadPm,12));
simIn = simIn.setBlockParameter(iface.Excitation,'Value',num2str(vf,12));
simIn = simIn.setBlockParameter(iface.Grid,'Voltage',num2str(nominalGridVoltage,12));
simIn = simIn.setBlockParameter(iface.Breaker,'InitialState','open');
simIn = simIn.setBlockParameter(iface.Breaker,'SwitchTimes',sprintf('[%.12g]',t_close));
simIn = simIn.setModelParameter('StopTime',num2str(opt.StopTime,12));
simIn = simIn.setModelParameter('ReturnWorkspaceOutputs','on');

ticId = tic;
simOut = sim(simIn);
elapsed = toc(ticId);

[t,iabc] = unpackTimeseries(simOut.get(iface.IabcVariable));
[tv,vg] = unpackTimeseries(simOut.get(iface.VgenVariable));
[ts,vs] = unpackTimeseries(simOut.get(iface.VgridVariable));
vg = interp1(tv,vg,t,'linear','extrap');
vs = interp1(ts,vs,t,'linear','extrap');

machine = simOut.get(iface.MachineVariable);
[tm,mv] = unpackMachine(machine);
mv = interp1(tm,mv,t,'linear','extrap');
if size(mv,2) < 24
    error('PSB:MeasurementWidth','同步机测量向量应为24列，实际为%d列。',size(mv,2));
end

[fgen,phi] = abcFrequencyAndPhase(t,vg,vs);
urms = sqrt(sum(vg.^2,2)/3)*sqrt(3)/1000;
irms = sqrt(sum(iabc.^2,2)/3);

% Synchronous Machine pu Standard 的24维测量向量：
% 17=wm，21=Te，22=delta，23=Peo，24=Qeo。
omega = real(mv(:,17));
te = real(mv(:,21));
delta = real(mv(:,22));
pPu = real(mv(:,23));
qPu = real(mv(:,24));

data = struct( ...
    't',t-t(1), ...
    'ugen',real(vg(:,1))/1000, ...
    'ugrid',real(vs(:,1))/1000, ...
    'ia',real(iabc(:,1)), ...
    'ib',real(iabc(:,2)), ...
    'ic',real(iabc(:,3)), ...
    'fgen',fgen, ...
    'irms',irms, ...
    'urms',urms, ...
    'phi',phi, ...
    'p',pPu, ...
    'q',qPu, ...
    'te',te, ...
    'omega',omega, ...
    'delta',delta, ...
    'closeTime',t_close-t(1), ...
    'meta',struct('du',delta_U,'df',delta_f,'phi',delta_phi, ...
        'type','单机PSB实时仿真','voltageBase',10.5,'caseName',char(opt.CaseName), ...
        'initialVoltagePhase_deg',initialVoltagePhase, ...
        'rotorInitialAngle_deg',rotorInitialAngle,'noLoadPm_pu',noLoadPm, ...
        'gridVoltage_V',nominalGridVoltage,'excitationVf_pu',vf));

post = t >= t_close;
if ~any(post), error('PSB:NoPostCloseData','仿真结束时间早于断路器合闸时刻。'); end
metrics = struct();
metrics.Case = char(opt.CaseName);
metrics.DeltaU_pu = delta_U;
metrics.Deltaf_Hz = delta_f;
metrics.DeltaPhi_deg = delta_phi;
metrics.tClose_s = t_close;
metrics.I_peak_A = max(abs(iabc(post,:)),[],'all');
metrics.I_rms_peak_A = max(irms(post));
metrics.P_peak_pu = max(abs(pPu(post)));
metrics.Q_peak_pu = max(abs(qPu(post)));
metrics.Te_peak_pu = max(abs(te(post)));
metrics.DeltaOmegaMax_pu = max(abs(omega(post)-1));
metrics.SettlingTime_s = estimateSettlingTime(t(post),omega(post),t_close);
metrics.SimulationWallTime_s = elapsed;

result = struct('data',data,'metrics',metrics,'modelFile',modelFile, ...
    'createdAt',char(datetime('now','Format','yyyy-MM-dd''T''HH:mm:ss')), ...
    'savedMatFile','','savedCsvFile','');

if logical(opt.SaveResult)
    outputDir = char(opt.OutputDir);
    if ~exist(outputDir,'dir'), mkdir(outputDir); end
    stamp = char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'));
    stem = sprintf('PSB_live_%s',stamp);
    matFile = fullfile(outputDir,[stem '.mat']);
    csvFile = fullfile(outputDir,[stem '_metrics.csv']);
    result.savedMatFile = matFile;
    result.savedCsvFile = csvFile;
    save(matFile,'result','-v7.3');
    writetable(struct2table(metrics),csvFile,'Encoding','UTF-8');
end
end

function [t,x] = unpackTimeseries(value)
if isa(value,'timeseries')
    t = value.Time(:); x = squeeze(value.Data);
elseif isstruct(value) && isfield(value,'time') && isfield(value,'signals')
    t = value.time(:); x = squeeze(value.signals.values);
else
    error('PSB:UnsupportedOutput','无法识别To Workspace输出类型：%s',class(value));
end
if isvector(x), x=x(:); end
end

function [t,x] = unpackMachine(value)
if isa(value,'timeseries')
    t=value.Time(:); x=squeeze(value.Data);
elseif isstruct(value) && isfield(value,'time') && isfield(value,'signals')
    t=value.time(:); x=squeeze(value.signals.values);
else
    error('PSB:UnsupportedMachineOutput','无法识别同步机测量输出类型：%s',class(value));
end
if ~ismatrix(x), x=squeeze(x); end
if size(x,1)~=numel(t) && size(x,2)==numel(t), x=x.'; end
end

function [freq,phi] = abcFrequencyAndPhase(t,vg,vs)
ag=2/3*(vg(:,1)-.5*vg(:,2)-.5*vg(:,3));
bg=2/3*(sqrt(3)/2*(vg(:,2)-vg(:,3)));
as=2/3*(vs(:,1)-.5*vs(:,2)-.5*vs(:,3));
bs=2/3*(sqrt(3)/2*(vs(:,2)-vs(:,3)));
tg=unwrap(atan2(bg,ag)); ts=unwrap(atan2(bs,as));
freq=abs(gradient(tg,t))/(2*pi);
n=max(5,round(.005/median(diff(t))));
freq=smoothdata(freq,'movmedian',n);
freq=min(max(freq,45),55);
phi=mod(rad2deg(tg-ts)+180,360)-180;
end

function value = estimateSettlingTime(t,x,tClose)
value = NaN;
if isempty(t) || all(~isfinite(x)), return; end
band = 0.002; % 转速进入1 pu的±0.2%并持续到仿真结束
inside = abs(x-1)<=band;
for k=1:numel(t)
    if all(inside(k:end))
        value=max(0,t(k)-tClose);
        return;
    end
end
end
