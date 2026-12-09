function add_ieee9_governors(mdl)
% 为三台同步机增加简化一次调频下垂控制：
% Pm = sat(Pm0 + Kgov*(1-wm), 0, 1.5 pu)
% 该控制用于抑制恒机械功率模型在扰动后的持续加速/减速。
if nargin < 1, mdl = 'IEEE9_SynchronousGridConnection_Phasor'; end
load_system(ieee9_model_file(mdl));
for g = 1:3
    tag = sprintf('G%d',g);
    machine = [mdl '/' tag];
    pm = [mdl '/' tag '_Pm'];
    y = 80+(g-1)*260;
    names = {['Wref_' tag],['Wsel_' tag],['Werr_' tag], ...
             ['Kgov_' tag],['PmSum_' tag],['PmLimit_' tag]};
    for k=1:numel(names)
        if getSimulinkBlockHandle([mdl '/' names{k}]) ~= -1
            delete_block([mdl '/' names{k}]);
        end
    end
    % 删除原恒机械功率到同步机的直连线，保留该常数作为潮流Pm0。
    try, delete_line(mdl,[tag '_Pm/1'],[tag '/1']); catch, end
    add_block('simulink/Sources/Constant',[mdl '/Wref_' tag], ...
        'Value','1','Position',[5 y+120 35 y+150]);
    add_block('simulink/Signal Routing/Bus Selector',[mdl '/Wsel_' tag], ...
        'OutputSignals','Mechanical.Rotor speed  wm  (pu)', ...
        'Position',[195 y+120 275 y+155]);
    add_block('simulink/Math Operations/Sum',[mdl '/Werr_' tag], ...
        'Inputs','+-','Position',[300 y+120 325 y+155]);
    add_block('simulink/Math Operations/Gain',[mdl '/Kgov_' tag], ...
        'Gain','20','Position',[350 y+120 405 y+155]);
    add_block('simulink/Math Operations/Sum',[mdl '/PmSum_' tag], ...
        'Inputs','++','Position',[430 y+120 455 y+155]);
    add_block('simulink/Discontinuities/Saturation',[mdl '/PmLimit_' tag], ...
        'UpperLimit','1.5','LowerLimit','0','Position',[480 y+120 540 y+155]);
    add_line(mdl,[tag '/1'],['Wsel_' tag '/1'],'autorouting','on');
    add_line(mdl,['Wref_' tag '/1'],['Werr_' tag '/1']);
    add_line(mdl,['Wsel_' tag '/1'],['Werr_' tag '/2']);
    add_line(mdl,['Werr_' tag '/1'],['Kgov_' tag '/1']);
    add_line(mdl,[tag '_Pm/1'],['PmSum_' tag '/1'],'autorouting','on');
    add_line(mdl,['Kgov_' tag '/1'],['PmSum_' tag '/2']);
    add_line(mdl,['PmSum_' tag '/1'],['PmLimit_' tag '/1']);
    add_line(mdl,['PmLimit_' tag '/1'],[tag '/1'],'autorouting','on');
end
save_system(mdl);
fprintf('Simplified governors added to %s.\n',mdl);
end
