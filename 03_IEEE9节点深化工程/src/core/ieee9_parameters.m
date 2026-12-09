function p = ieee9_parameters()
% IEEE 9-Bus / WSCC 3-machine system, classic MATPOWER case9 topology.
% Network data follow MATPOWER case9 (100 MVA base, originally 60 Hz).
% The educational model uses 50 Hz consistently; line R/X/B are retained
% in physical ohms after conversion from the standard 100-MVA, 230-kV base.
p.Sbase = 100e6; p.VbaseHV = 230e3; p.fbase = 50; p.tClose = 1.0;
p.Ts = 1e-4; p.tEnd = 1.5; p.sync_mode = 0;
p.Vbase = 230e3; p.Vgen = 230e3;
% MATPOWER case9 bus loads: bus 5,6,8 (MW/Mvar)
p.loads = [5 90 30; 6 100 35; 8 100 15];
% Classic MATPOWER case9 transmission ring after retaining the three
% generator step-up transformers explicitly in the PSB model:
% Bus4-Bus5-Bus6-Bus7-Bus8-Bus9-Bus4.
% Columns: from, to, R(pu), X(pu), total B(pu), 100 MVA / 230 kV base.
p.branches = [4 5 0.0170 0.0920 0.1580; ...
              5 6 0.0390 0.1700 0.3580; ...
              6 7 0.0119 0.1008 0.2090; ...
              7 8 0.0085 0.0720 0.1490; ...
              8 9 0.0320 0.1610 0.3060; ...
              9 4 0.0100 0.0850 0.1760];
% Generator buses 1,2,3 connected to network buses 4,7,9 via transformers.
p.genBuses = [4 7 9]; p.machineMVA = [250e6 192e6 128e6];
p.machineV = [16.5e3 18e3 13.8e3]; p.machineXd = [0.146 0.8958 1.3125];
% Transformer leakage impedance. A non-zero value is essential for a
% well-conditioned load flow and reflects the case9 generator transformers.
p.transformerRpu = 0.005;
p.transformerXpu = [0.0576 0.0625 0.0586];
% Case fields changed by batch scripts
p.delta_U = 0; p.delta_f = 0; p.delta_phi = 0; p.auto_sync = false;
end
