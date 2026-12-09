function r=simulate_closed_loop_sync(p)
% 分阶段仿真同步、自动合闸及并网后P/Q控制。
if nargin<1||isempty(p),p=closed_loop_sync_parameters();end
validateParameters(p);
t=(0:p.dt:p.tEnd)'; n=numel(t);
names={'delta','omega','E','Pm','Efd','Pe','Qe','I','du','df','dphi', ...
       'fref','Pref','Qref','closeCmd','permit','hold','mode'};
for k=1:numel(names),r.(names{k})=zeros(n,1);end
r.t=t;r.params=p;
r.delta(1)=deg2rad(p.initialPhaseDeg);
r.omega(1)=p.initialFrequency/p.f0;
r.E(1)=p.initialVoltage;r.Pm(1)=p.initialPm;r.Efd(1)=p.initialEfd;
intSpeed=0;intVolt=0;intP=0;intQ=0;closed=false;closeTime=NaN;holdTimer=0;

for k=1:n
    tk=t(k);delta=r.delta(k);omega=r.omega(k);E=r.E(k);
    [Pe,Qe,I]=electrical(delta,E,closed,p);
    du=E-1;df=(omega-1)*p.f0;dphi=wrap180(rad2deg(delta));
    permit=abs(du)<=p.sync.Umax && abs(df)<=p.sync.fmax && abs(dphi)<=p.sync.phimaxDeg;
    if ~closed&&permit,holdTimer=holdTimer+p.dt;else,holdTimer=0;end
    if ~closed&&p.enableAutoClose&&holdTimer>=p.sync.holdTime
        closed=true;closeTime=tk;
        intP=0;intQ=0;
        [Pe,Qe,I]=electrical(delta,E,true,p);
    end

    if ~closed
        phaseBias=clip(-p.pre.KphaseHzPerDeg*dphi,-p.pre.phaseFreqLimitHz,p.pre.phaseFreqLimitHz);
        fref=p.f0+phaseBias;
        speedError=fref/p.f0-omega;
        if p.enableSpeedControl,intSpeed=intSpeed+speedError*p.dt;end
        pmCmd=p.Ploss+p.pre.KpSpeed*speedError+p.pre.KiSpeed*intSpeed;
        if ~p.enableSpeedControl,pmCmd=p.initialPm;end
        pmCmd=clip(pmCmd,p.pre.PmMin,p.pre.PmMax);
        voltageError=1-E;
        if p.enableExcitationControl,intVolt=intVolt+voltageError*p.dt;end
        efdCmd=1+p.pre.KpVoltage*voltageError+p.pre.KiVoltage*intVolt;
        if ~p.enableExcitationControl,efdCmd=p.initialEfd;end
        efdCmd=clip(efdCmd,p.pre.EfdMin,p.pre.EfdMax);
        Pref=0;Qref=0;mode=0;
    else
        if tk<p.post.tPstep,Pref=p.post.P0;else,Pref=p.post.Pstep;end
        if tk<p.post.tQstep,Qref=p.post.Q0;else,Qref=p.post.Qstep;end
        % 并入强网后，机械功率给定决定稳态有功，速度下垂提供阻尼。
        % 不对Pe叠加快速PI，避免功角通道出现双重积分和失步。
        pError=Pref-Pe; %#ok<NASGU>
        pmCmd=Pref-(omega-1)/p.post.droop;
        pmCmd=clip(pmCmd,p.post.PmMin,p.post.PmMax);
        qError=Qref-Qe;intQ=clip(intQ+qError*p.dt,-0.5,0.5);
        efdCmd=1+p.post.KpQ*qError+p.post.KiQ*intQ+p.post.Kv*(1-E);
        efdCmd=clip(efdCmd,p.post.EfdMin,p.post.EfdMax);
        fref=p.f0;mode=1;
    end
    r.Pe(k)=Pe;r.Qe(k)=Qe;r.I(k)=I;r.du(k)=du;r.df(k)=df;r.dphi(k)=dphi;
    r.fref(k)=fref;r.Pref(k)=Pref;r.Qref(k)=Qref;r.closeCmd(k)=closed;
    r.permit(k)=permit;r.hold(k)=holdTimer;r.mode(k)=mode;
    if k<n
        x=[delta;omega;E;r.Pm(k);r.Efd(k)];
        xnext=rk4(@(xx)dynamics(xx,[pmCmd;efdCmd;double(closed)],p),x,p.dt);
        r.delta(k+1)=xnext(1);r.omega(k+1)=xnext(2);r.E(k+1)=xnext(3);
        r.Pm(k+1)=xnext(4);r.Efd(k+1)=xnext(5);
    end
end
r.closed=isfinite(closeTime);r.closeTime=closeTime;
r.metrics=makeMetrics(r,p);
end

function dx=dynamics(x,u,p)
delta=x(1);omega=x(2);E=x(3);Pm=x(4);Efd=x(5);closed=logical(u(3));
[Pe,~,~]=electrical(delta,E,closed,p);
if closed,Tgov=p.post.Tgov;Texc=p.post.Texc;else,Tgov=p.pre.Tgov;Texc=p.pre.Texc;end
dx=[p.wb*(omega-1);
    (Pm-Pe-p.Ploss-p.D*(omega-1))/(2*p.H);
    (Efd-E)/p.Tdo;
    (u(1)-Pm)/Tgov;
    (u(2)-Efd)/Texc];
end

function [P,Q,Imag]=electrical(delta,E,closed,p)
if ~closed,P=0;Q=0;Imag=0;return;end
Eg=E*exp(1j*delta);I=(Eg-1)/(p.R+1j*p.X);S=Eg*conj(I);
P=real(S);Q=imag(S);Imag=abs(I);
end

function xnext=rk4(fun,x,h)
k1=fun(x);k2=fun(x+h*k1/2);k3=fun(x+h*k2/2);k4=fun(x+h*k3);
xnext=x+h*(k1+2*k2+2*k3+k4)/6;
end

function m=makeMetrics(r,p)
m=struct('Closed',r.closed,'CloseTime_s',r.closeTime,'InitialVoltage_pu',r.E(1), ...
 'InitialFrequency_Hz',r.omega(1)*p.f0,'InitialPhase_deg',r.dphi(1), ...
 'MaxCurrent_pu',max(r.I),'MaxSpeedDeviation_Hz',max(abs(r.df)), ...
 'FinalP_pu',r.Pe(end),'FinalQ_pu',r.Qe(end),'FinalVoltage_pu',r.E(end), ...
 'FinalFrequency_Hz',r.omega(end)*p.f0);
if r.closed
 ix=find(r.t>=r.closeTime,1);m.CloseDeltaU_pu=r.du(ix);m.CloseDeltaF_Hz=r.df(ix);m.CloseDeltaPhi_deg=r.dphi(ix);
else
 m.CloseDeltaU_pu=NaN;m.CloseDeltaF_Hz=NaN;m.CloseDeltaPhi_deg=NaN;
end
end

function validateParameters(p)
assert(p.dt>0&&p.tEnd>p.dt,'仿真步长或结束时间无效。');
assert(p.H>0&&p.X>0&&p.Tdo>0,'同步机参数必须为正。');
assert(p.sync.holdTime>=p.dt,'同期保持时间不得小于一个步长。');
end
function y=clip(x,lo,hi),y=min(max(x,lo),hi);end
function y=wrap180(x),y=mod(x+180,360)-180;end
