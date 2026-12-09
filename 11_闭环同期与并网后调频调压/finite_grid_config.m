function g = finite_grid_config(p, override)
%FINITE_GRID_CONFIG 合并等值电网默认参数与覆盖值，并补齐派生字段。
%
%   g = FINITE_GRID_CONFIG(p)              用 p.grid 默认值
%   g = FINITE_GRID_CONFIG(p, override)    override 中同名字段覆盖默认值
%
%   输出的 g 含电气/动态模型所需全部字段：
%     Xt, Kgrid, Bgrid, Q0, PloadRef, PloadQ, Hg, Dg, stiff,
%     PgridRef, PgridMin, PgridMax
%
%   PgridRef = PloadRef + p.Ploss，即 f=1 时等值电网应承担的功率；
%   若显式给定 PgridRef 则以其为准。PgridMin/Max 为网侧功率限幅。

if nargin<2 || isempty(override), override = struct(); end
g = p.grid;

names = fieldnames(override);
for i = 1:numel(names)
    g.(names{i}) = override.(names{i});
end

g = def(g,'Xt',0.10);
g = def(g,'Kgrid',3.0);
g = def(g,'Bgrid',12.0);
g = def(g,'Q0',0.05);
g = def(g,'PloadQ',0.0);
g = def(g,'Hg',8.0);
g = def(g,'Dg',2.0);
g = def(g,'stiff',false);
g = def(g,'PloadRef', p.post.P0 - p.Ploss);

if ~isfield(g,'PgridRef') || isempty(g.PgridRef)
    g.PgridRef = g.PloadRef + p.Ploss;
end
g = def(g,'PgridMin', g.PgridRef - 0.80);
g = def(g,'PgridMax', g.PgridRef + 0.80);
end

function s = def(s,name,value)
if ~isfield(s,name) || isempty(s.(name))
    s.(name) = value;
end
end
