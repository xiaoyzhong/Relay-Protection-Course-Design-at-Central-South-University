# 单机—无穷大电网并网实验

本目录对应课程设计第一阶段，使用 Specialized Power Systems 同步机、断路器和三相电网研究电压、频率与相角不匹配产生的并网冲击。

## 目录

- `models`：可编辑PSB模型；
- `src`：自动建模、单次实时仿真、19工况批处理和绘图脚本；
- `results`：MAT、CSV和PNG结果；
- `docs`：原始实验说明。

## 运行原始7工况脚本

```matlab
cd('02_单机并网实验')
start_single_machine_demo
```

脚本会重新建立并运行模型，更新 `models` 和 `results`，不会在工程根目录散落输出文件。

## 运行任意单次真实PSB工况

```matlab
addpath('02_单机并网实验/src')
r = run_single_psb_case(0.05, 0.2, 10, 0.20, ...
    'StopTime',0.50,'SaveResult',true,'CaseName','自定义工况');
```

四个位置参数依次为：

1. `delta_U`：端电压幅值偏差，pu；
2. `delta_f`：相对50 Hz的频率差，Hz；
3. `delta_phi`：断路器合闸瞬间的目标相角差，deg；
4. `t_close`：合闸时刻，s。

结果中的三相电压、电流来自PSB时域测量；`P/Q/Te/omega/delta`来自同步机24维机器测量端口，不是教学近似量。

## 运行课程要求的19组标准工况

```matlab
addpath('02_单机并网实验/src')
summary = run_single_psb_batch('CloseTime',0.20,'StopTime',0.50);
```

批处理包括：

- 电压差5组：`-10%、-5%、0、+5%、+10%`；
- 频率差7组：`-0.5、-0.2、-0.1、0、+0.1、+0.2、+0.5 Hz`；
- 合闸相角差7组：`-20、-10、0、+5、+10、+20、+30 deg`。

每次批处理单独保存到 `results/live_batches/时间戳/`，包含完整MAT、指标CSV和趋势PNG，不覆盖历史结果。

## 初值换算说明

`Synchronous Machine pu Standard` 的第一项初值是 `dw(%)`，不是pu。实时接口使用：

```matlab
dw_percent = 100 * delta_f / 50;
```

同时读取机器参数 `Mechanical=[H F p]`，用空载机械功率补偿断开运行时的机械损耗；再根据同步机转子角和三相电源相角的参考轴差异，反算初始转子角，使设定的频差和合闸相角在断路器闭合前真实成立。

## 已验证结果（2026-09-19）

当前最终19工况位于：

`results/live_batches/20260919_111321/`

代表性结果：

- 理想同期：`I_peak = 0.00087 A`，数值上接近零；
- `Delta U=+10%`：`I_peak = 354.06 A，Q_peak = 0.474 pu`；
- `Delta U=-10%`：`I_peak = 354.23 A`；
- `Delta f=-0.5 Hz`：`I_peak = 76.01 A`；
- `Delta phi=-20 deg`：`I_peak = 1057.5 A`；
- `Delta phi=+30 deg`：`I_peak = 1354.0 A`。

本版进一步统一无穷大电网额定电压为10.5 kV，并按转速补偿励磁，使频率差试验不再附带约±1%的电压偏差。增强理论比较脚本为：

```matlab
compare_psb_enhanced_theory(summary.outputDir)
```

该脚本统一合闸时刻、合闸瞬间偏差、A相合闸点、同步机次暂态电抗和首周波RMS口径。

理论模型从当前PSB模型读取参数：`Xd''=0.23 pu`、`Rs=0.037875 pu`，并叠加线路电阻和电感形成等值RL支路。理论电流通过
`L di/dt + Ri = u_G-u_grid` 求解，因此包含合闸点决定的非周期直流衰减分量。比较程序对理论和PSB波形使用相同的合闸后首周波窗口，并提取正序基波RMS；瞬时最大峰值仅作为独立冲击指标，不再与理论RMS混用。

当前非理想工况的平均绝对百分比误差为：电压组首周波RMS约5.07%，频率组约23.36%，相角组约54.94%；采用含直流分量的瞬时峰值口径时，相角组误差约11.41%。相角组RMS误差较大，主要因为简化理论把首周波内次暂态电势视为恒定，而PSB同步机包含磁链和机电状态的即时变化，报告中已如实说明。
