function T=run_validation_cases()
% 正常同期、失压闭锁和低频闭锁三类自动检查。
p=closed_loop_sync_parameters();cases=cell(3,1);
cases{1}=struct('Name',"正常闭环同期",'p',p,'ExpectedClosed',true);
p2=p;p2.initialVoltage=0.75;p2.initialEfd=0.75;p2.enableExcitationControl=false;p2.tEnd=4;
cases{2}=struct('Name',"失压且禁用励磁-应闭锁",'p',p2,'ExpectedClosed',false);
p3=p;p3.initialFrequency=48.8;p3.enableSpeedControl=false;p3.tEnd=4;
cases{3}=struct('Name',"低频且禁用调速-应闭锁",'p',p3,'ExpectedClosed',false);
rows=cell(3,1);
for k=1:3
 r=simulate_closed_loop_sync(cases{k}.p);
 rows{k}=struct('Case',cases{k}.Name,'ExpectedClosed',cases{k}.ExpectedClosed, ...
  'ActualClosed',r.closed,'Pass',r.closed==cases{k}.ExpectedClosed, ...
  'CloseTime_s',r.closeTime,'FinalVoltage_pu',r.E(end),'FinalFrequency_Hz',r.omega(end)*p.f0);
end
T=struct2table(vertcat(rows{:}));disp(T);
assert(all(T.Pass),'至少一个闭环同期回归工况未通过。');
end

