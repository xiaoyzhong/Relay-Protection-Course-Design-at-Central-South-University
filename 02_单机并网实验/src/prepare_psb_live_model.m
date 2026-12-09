function iface = prepare_psb_live_model(modelFile)
%PREPARE_PSB_LIVE_MODEL 为现有单机PSB模型补充实时调用所需的测量出口。
% 本函数只增加同步机测量信号的 To Workspace，不改变任何电气连接和参数。

if nargin < 1 || strlength(string(modelFile)) == 0
    projectRoot = fileparts(fileparts(mfilename('fullpath')));
    modelFile = fullfile(projectRoot,'models','psb_generator_sync_demo.slx');
end
modelFile = char(modelFile);
if ~isfile(modelFile)
    error('PSB:ModelMissing','未找到单机PSB模型：%s',modelFile);
end

[~,mdl] = fileparts(modelFile);
wasLoaded = bdIsLoaded(mdl);
load_system(modelFile);

iface = struct();
iface.Model = mdl;
iface.ModelFile = modelFile;
iface.Machine = locateBlock(mdl,'同步发电机','InitialConditions');
iface.MechanicalPower = locateBlock(mdl,'机械功率Pm','Value');
iface.Excitation = locateBlock(mdl,'励磁电压Vf','Value');
iface.Breaker = locateBlock(mdl,'并网断路器','SwitchTimes');
iface.Grid = locateBlock(mdl,'无穷大电网','PhaseAngle');
iface.IabcVariable = 'Iabc_psb';
iface.VgenVariable = 'Vgen_psb';
iface.VgridVariable = 'Vgrid_psb';
iface.MachineVariable = 'machine_psb';

sink = [mdl '/同步机测量输出'];
if getSimulinkBlockHandle(sink) == -1
    add_block('simulink/Sinks/To Workspace',sink, ...
        'VariableName',iface.MachineVariable, ...
        'SaveFormat','Structure With Time', ...
        'Position',[215 115 355 150]);
else
    set_param(sink,'VariableName',iface.MachineVariable, ...
        'SaveFormat','Structure With Time');
end

machinePorts = get_param(iface.Machine,'PortHandles');
sinkPorts = get_param(sink,'PortHandles');
if get_param(sinkPorts.Inport(1),'Line') == -1
    add_line(mdl,machinePorts.Outport(1),sinkPorts.Inport(1),'autorouting','on');
end

% 写回模型，使UI后续调用不必临时修改模型结构。
if strcmp(get_param(mdl,'Dirty'),'on')
    save_system(mdl,modelFile);
end
if ~wasLoaded
    close_system(mdl,0);
end
end

function block = locateBlock(mdl,preferredName,requiredParameter)
candidate = [mdl '/' preferredName];
if getSimulinkBlockHandle(candidate) ~= -1
    block = candidate;
    return;
end

blocks = find_system(mdl,'SearchDepth',1,'Type','Block');
for k = 1:numel(blocks)
    params = get_param(blocks{k},'ObjectParameters');
    if isfield(params,requiredParameter)
        block = blocks{k};
        return;
    end
end
error('PSB:BlockMissing','模型中未找到带参数 %s 的模块。',requiredParameter);
end
