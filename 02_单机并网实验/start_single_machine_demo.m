% 运行单机—无穷大电网PSB并网实验。
projectRoot=fileparts(mfilename('fullpath'));
addpath(fullfile(projectRoot,'src'));
run(fullfile(projectRoot,'src','run_psb_generator_sync_demo.m'));
