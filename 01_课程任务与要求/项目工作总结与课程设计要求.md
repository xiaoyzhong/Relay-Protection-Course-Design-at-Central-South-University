# 发电机并网课程设计：已完成工作与任务要求

## 1. 项目基本信息

- 课程：《电力系统保护和控制》课程设计
- 选题：题目八——发电机并网模型的建立与并网过程的仿真分析
- MATLAB 版本：R2022b
- Simscape Electrical：7.8
- 使用的电力系统模块：Specialized Power Systems（原 SimPowerSystems / PSB）
- Visio：Microsoft Visio Office 16

## 2. 课程设计题目八的原始要求

### 2.1 课程设计目的

通过发电机并网模型的建立与并网过程的仿真分析，掌握发电机并网方法和 MATLAB/Simulink 中电力系统模块（PSB）的使用，深化对发电机并网技术的理解，培养电力系统分析和 MATLAB 应用能力。

### 2.2 课程设计内容

建立发电机并网模型，并对并网过程进行仿真分析。

### 2.3 课程设计要求

1. 分析发电机并网条件，包括电压幅值、频率、相序和初相位条件。
2. 建立发电机并网模型。
3. 分别研究发电机端电压与电网电压在幅值、频率和初相位不同匹配情况下的并网过程。
4. 对理论分析结果和 MATLAB/Simulink 仿真结果进行比较。
5. 在完成基本要求后，可以进一步使用 GUI 设计仿真界面。

## 3. 已完成的单机—无穷大电网 PSB 模型

### 3.1 模型结构

已经建立并运行了基于 Specialized Power Systems 的同步发电机并网模型，主回路为：

```text
Synchronous Machine pu Standard
        ↓
Three-Phase V-I Measurement
        ↓
Three-Phase Series RLC Branch（线路 R-L 等值）
        ↓
Three-Phase Breaker
        ↓
Three-Phase Source（无穷大电网）
```

模型中包含：

- `powergui`
- `Synchronous Machine pu Standard`
- `Three-Phase Breaker`
- `Three-Phase Source`
- `Three-Phase Series RLC Branch`
- `Three-Phase V-I Measurement`
- 高阻数值阻尼支路，用于解决 PSB 电流源接口与感性元件串联时的拓扑编译限制

断路器在 `t = 0.20 s` 合闸，模型使用连续仿真和 `ode23tb` 求解器。

### 3.2 单机模型文件

- [PSB 模型](psb_generator_sync_demo.slx)
- [PSB 建模与批量运行脚本](run_psb_generator_sync_demo.m)
- [PSB 仿真波形](psb_generator_sync_results.png)
- [PSB 仿真数据](psb_generator_sync_results.mat)
- [理论—仿真对比数据](psb_theory_vs_simulation.csv)
- [理论—仿真对比图](psb_theory_vs_simulation.png)

### 3.3 已运行的并网工况

脚本中已设置并实际运行以下工况：

- 完全同期
- 发电机端电压偏高 10%
- 发电机端电压偏低 10%
- 发电机频率偏高 0.5 Hz
- 发电机频率偏低 0.5 Hz
- 发电机初相位滞后/超前的非同期工况

脚本通过同步机的初始状态和励磁电压设置实现：

- `ΔU`：改变励磁电压 `Vf`
- `Δf`：改变同步机初始转速偏差
- `Δφ`：改变同步机初始转子角

同时加入了合闸前的相角、电压幅值标定，用于减少同步机内部参考角和电网参考角定义不同带来的影响。

### 3.4 理论分析

脚本中使用了线路 R-L 等值阻抗进行理论近似：

```text
I ≈ |E - U| / |R + jωL|
```

频率不匹配时，考虑合闸后的相角漂移：

```text
Δφ(t) = Δφ0 + 2πΔf(t - tclose)
```

理论值只是一阶工程近似，未完整包含同步机内部暂态电抗、阻尼绕组和机械状态变化，不能直接替代 PSB 结果。

## 4. 已建立的 IEEE 9 节点深化工程

为了研究同步发电机接入多机系统的过程，另外建立了独立目录：

[`ieee9_sync_study`](ieee9_sync_study)

该目录不修改原有单机—无穷大电网模型。

### 4.1 工程文件

- [IEEE 9 节点 Simulink 模型](ieee9_sync_study/IEEE9_SynchronousGridConnection.slx)
- [自动建模脚本](ieee9_sync_study/build_ieee9_sync_model.m)
- [IEEE 9 节点参数文件](ieee9_sync_study/ieee9_parameters.m)
- [批量仿真脚本](ieee9_sync_study/run_ieee9_sync_study.m)
- [绘图脚本](ieee9_sync_study/plot_ieee9_results.m)
- [工程说明](ieee9_sync_study/README.md)
- [批量结果 CSV](ieee9_sync_study/results_ieee9_sync.csv)
- [批量结果 MAT](ieee9_sync_study/results_ieee9_sync.mat)
- [仿真波形图](ieee9_sync_study/ieee9_waveforms.png)
- [工况汇总图](ieee9_sync_study/ieee9_condition_summary.png)

### 4.2 IEEE 9 节点模型当前结构

程序使用 PSB 模块自动建立了三台同步发电机、三台三相双绕组变压器、PI 线路、三相负荷、G1 三相断路器、V-I 测量和 `powergui`。

模型中 G1 作为研究对象，经 T1 和断路器接入 Bus 4；G2、G3 分别经 T2、T3 接入其余发电机母线。批量脚本能够修改 G1 的 `ΔU`、`Δf` 和 `Δφ`，并调用 `sim()` 完成多工况仿真。

### 4.3 已实际运行情况

IEEE 9 节点模型已经实际完成模型构建、编译和批量仿真，并生成 CSV、MAT 和 PNG 文件。批量运行过的代表性工况包括：

- 完全同期
- 电压偏高 10%
- 电压偏低 10%
- 频率偏高 0.5 Hz
- 频率偏低 0.5 Hz
- 初相位偏差 20°

结果中已经计算了 G1 三相电流峰值、有功功率和无功功率等指标。

## 5. IEEE 9 节点 Visio 图纸工作

已经使用 Microsoft Visio COM 自动化生成了可编辑的 `.vsdx` 矢量图，并多次按照参考图和工程单线图要求进行清理。

当前最终图纸：

- [IEEE 9 节点一次接线图 VSDX](ieee9_sync_study/IEEE_9_Bus_System_Single_Line_Diagram.vsdx)
- [一次接线图 PNG 预览](ieee9_sync_study/IEEE_9_Bus_System_Single_Line_Diagram.png)
- [Visio 自动绘图脚本](ieee9_sync_study/draw_ieee9_final.ps1)

当前图纸采用：

- A4 横向页面
- 黑白线条和黑色文字
- 粗母线和普通输电线路区分
- G1、G2、G3 圆形发电机符号
- T1、T2、T3 双圆式变压器符号
- Bus 1～Bus 9 标签
- Load A、Load B、Load C 统一简化负荷符号
- G1、G2、G3 对应支路

图纸按照当前要求绘制的是规则六节点环网：

```text
Bus 4 - Bus 5 - Bus 6 - Bus 7 - Bus 8 - Bus 9 - Bus 4
```

## 6. 必须明确的技术边界和不一致之处

以下内容需要在课程报告中如实说明，不能直接宣称已经达到完整工程验证程度。

### 6.1 IEEE 9 节点仿真模型与最新 Visio 图纸拓扑并不完全相同

IEEE 9 节点仿真脚本最初按照经典 MATPOWER case9 的支路形式建立，线路支路为：

```text
4-5、4-6、5-7、6-9、7-8、8-9
```

而后来按照用户给出的参考图要求，Visio 图纸采用了：

```text
4-5、5-6、6-7、7-8、8-9、9-4
```

因此，当前 Visio 图纸不能直接作为 IEEE 9 节点 Simulink 模型的严格拓扑截图。若要最终提交一套完全一致的报告，必须选择一种拓扑，并同步修改另一部分。

### 6.2 IEEE 9 节点模型的参数和初始化仍属于课程演示级

模型已经能够构建和运行，但同步机初始功角、机械功率、变压器参数、线路初始化和负荷潮流尚未按照完整潮流计算结果进行统一初始化。因此，部分仿真峰值较大，不能直接作为工程整定或设备选型依据。

### 6.3 当前批量测量量还不完整

目前已经采集了 G1 的三相电压、电流并计算了有功/无功指标；G2/G3 的原始机器测量输出也已保留。Bus 1～Bus 9 的全部节点电压、G2/G3 的解码功角和完整自动同期硬件逻辑尚未全部整理成最终报告级测量通道。

### 6.4 自动同期当前为脚本判据

当前 `sync_mode` 采用 MATLAB 脚本判据控制断路器合闸时刻：

```text
|ΔU| < 0.05 pu
|Δf| < 0.1 Hz
|Δφ| < 5°
```

它已经能用于工况筛选，但还不是完全由 Simulink 控制模块、比较器、逻辑与门和断路器控制端组成的独立自动同期控制回路。

## 7. 当前成果适合如何使用

### 可以直接使用的内容

- 题目八并网条件理论分析
- PSB 单机—无穷大电网模型截图
- 电压、频率、初相位不匹配的典型波形
- 理论近似和 PSB 仿真结果的对比方法
- IEEE 9 节点多机系统的自动建模脚本框架
- Visio 一次系统拓扑图

### 提交前建议继续完成的内容

1. 统一 IEEE 9 节点 Simulink 模型和 Visio 图纸的线路拓扑。
2. 使用潮流结果初始化三台同步机的功角、机械功率和励磁状态。
3. 增加 Bus4、Bus5、Bus7、Bus9 的独立三相 V-I 测量。
4. 增加 G2/G3 功角、转速和功率的专用解码测量。
5. 将自动同期判据改成 Simulink 内部控制回路。
6. 对仿真结果进行 pu 化、稳态值校核和故障/并网前后分段统计。
7. 在报告中明确区分理论近似、PSB 仿真结果和 Visio 拓扑图。

## 8. 推荐运行命令

单机 PSB 并网模型：

```matlab
run_psb_generator_sync_demo
```

IEEE 9 节点工程：

```matlab
cd ieee9_sync_study
build_ieee9_sync_model
run_ieee9_sync_study
```

Visio 图纸脚本需要在 Windows 安装 Microsoft Visio 后执行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\draw_ieee9_final.ps1
```

