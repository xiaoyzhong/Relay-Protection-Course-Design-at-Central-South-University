# IEEE 9节点同步发电机并网仿真工程

本工程用于课程设计第二阶段：在 IEEE 9-Bus / WSCC 三机系统中研究 G1 在不同电压差、频率差和相角差下的并网过程，以及三机调速、AVR、自动同期和暂态稳定性。

## 工程目录

```text
03_IEEE9节点深化工程/
├─ README.md                 使用说明和实验命令
├─ project_setup.m           MATLAB路径配置
├─ start_ieee9_ui.m          UI启动入口
├─ 启动IEEE9仿真界面.bat       Windows双击启动入口
├─ models/                   五个可编辑Simulink模型
├─ src/
│  ├─ core/                 参数、建模、潮流初始化和路径工具
│  ├─ synchronization/      单次并网实验
│  ├─ control/              批量同期、调速、AVR、自动同期和优化
│  ├─ stability/            Bus5故障及暂态稳定性
│  └─ theory/               基础理论计算和理论—仿真比较
├─ ui/                       MATLAB原生图形界面
├─ diagrams/                 正式一次系统图VSDX/PNG
├─ results/2026-09-12/       可用于报告的CSV、MAT、PNG和分析
├─ docs/                     项目说明与演示文档
└─ archive/                  旧版本、调试数据和重复文件；演示时无需打开
```

日常使用只需要关注 `README.md`、`models`、`src`、`ui`、`diagrams` 和 `results`。

## 1. 软件环境

- MATLAB/Simulink R2022b；
- Simscape Electrical；
- Specialized Power Systems（原 SimPowerSystems/PSB）；
- 必须能加载 `powerlib`，模型内必须保留 `powergui`。

建议从 MATLAB 当前文件夹进入：

```matlab
cd('03_IEEE9节点深化工程')
project_setup
```

## 2. 推荐方式：启动图形界面

在 MATLAB 命令窗口运行：

```matlab
start_ieee9_ui
```

当前界面为七标签页课程设计工作台：

1. `项目总览`：环境状态、一次系统图、答辩快速入口和推荐演示流程；
2. `单机并网`：运行7组PSB工况，查看模型、峰值表和结果图；
3. `IEEE9并网`：设置 `Delta U`、`Delta f`、`Delta phi` 和合闸时刻，运行单次/批量同期并显示四联波形与指标；
4. `自动同期`：手动/自动模式、三项许可灯、合闸允许/闭锁状态和测试结果表；
5. `AVR与调速`：运行控制实验、参数优化并浏览三机指标；
6. `暂态稳定性`：运行 Bus 5故障试验，查看 CCT、稳定判据和响应图；
7. `结果与报告`：分类预览 PNG/CSV，打开 MAT、结果目录和课程设计 PDF。

界面截图位于 `ui/IEEE9_Advanced_UI_Preview.png`。运行中按钮会暂时锁定，并在底部日志区显示当前步骤和错误信息。

## 3. 模型文件

| 模型 | 用途 |
|---|---|
| `models/IEEE9_SynchronousGridConnection.slx` | SPS连续基础模型；用于结构检查和后续EMT优化 |
| `models/IEEE9_SynchronousGridConnection_Phasor.slx` | 已加三机调速反馈的相量模型；同期条件和机电暂态主模型 |
| `models/IEEE9_AutoSynchronizing_Phasor.slx` | 手动/自动同期逻辑模型 |
| `models/IEEE9_Controlled_AVR_Governor_Phasor.slx` | AVR与调速器控制模型 |
| `models/IEEE9_TransientStability_Phasor.slx` | Bus 5三相故障稳定性模型 |

## 4. 第一次使用：建立基础模型与潮流初始化

```matlab
build_ieee9_sync_model
initialize_ieee9_loadflow
```

`initialize_ieee9_loadflow` 会暂时闭合 G1 断路器完成全网潮流初始化，随后恢复 G1 初始断开、1 s 合闸。潮流结果保存为 `ieee9_loadflow_solution.mat`。

## 5. 实验一：单次并网工况

```matlab
result = run_ieee9_single_case(0.05, 0.2, 10, 1.0);
```

参数依次为：

- `delta_U`：电压偏差，pu；
- `delta_f`：频率偏差，Hz；
- `delta_phi`：相角偏差，deg；
- `t_close`：合闸时刻，s。

结果保存到 `results/2026-09-12/02_同期与控制/single_case`。

## 6. 实验二：电压、频率和相角批量研究

```matlab
run_ieee9_controlled_cases
```

自动运行：

- 电压差：`-10%、-5%、0、+5%、+10%`；
- 频率差：`-0.5、-0.2、-0.1、+0.1、+0.2、+0.5 Hz`；
- 相角差：`-20、-10、+5、+10、+20、+30 deg`。

主要输出：

- `ieee9_controlled_case_metrics.csv`；
- `ieee9_controlled_case_results.mat`；
- `ieee9_controlled_case_summary.png`；
- `ieee9_three_machine_response.png`。

## 7. 实验三：同期相角校准

```matlab
calibrate_ieee9_closing_angle
```

扫描 G1 初始转子角，寻找断路器两侧电压相位最接近的最小冲击点。注意：同步机转子角不等于母线电压相角，不能直接把转子角零度当作零相差。

## 8. 实验四：自动同期

```matlab
run_ieee9_auto_sync_demo
```

自动同期允许条件：

```text
abs(Delta U) < 0.05 pu
abs(Delta f) < 0.1 Hz
abs(Delta phi) < 5 deg
```

三个条件与 `t >= t_close` 同时成立才发出合闸命令。输出为 `auto_sync_demo_results.csv/.mat`。

## 9. 实验五：AVR和调速器

```matlab
run_ieee9_avr_governor_demo
```

输出三台机组的转速和端电压响应：

- `ieee9_avr_governor_metrics.csv`；
- `ieee9_avr_governor_results.mat`；
- `ieee9_avr_governor_response.png`。

## 10. 实验六：AVR参数优化

```matlab
optimize_ieee9_avr
```

当前扫描 `Ka={0.2,0.5,1.0}`、`Ta={0.05,0.10}s`。代价函数由 0.1 s 后最大电压偏差和最大速度偏差组成。结果写入 `ieee9_avr_optimization.csv/.mat/.png`。

## 11. 实验七：Bus 5三相短路稳定性

```matlab
run_ieee9_fault_stability
```

故障于 0.5 s 发生，分别在 0.55、0.60、0.65、0.70 s 清除。程序计算最大三机功角差、最大速度偏差和稳定判据，输出：

- `ieee9_bus5_fault_stability.csv/.mat`；
- `ieee9_bus5_fault_response.png`。

## 12. 一键运行全部已验证实验

在 UI 中点击“运行全部实验”，或执行：

```matlab
run_ieee9_controlled_cases
run_ieee9_auto_sync_demo
run_ieee9_avr_governor_demo
optimize_ieee9_avr
run_ieee9_fault_stability
run_theory_simulation_comparison
```

## 12.1 理论与仿真比较

```matlab
run_theory_simulation_comparison
```

该程序读取单机PSB和IEEE9现有结果，计算并输出：

- 相量压差与等值阻抗冲击电流；
- 计及同步机次暂态电抗 `Xd''` 的扩展理论值；
- 相角差与 `2sin(|Delta phi|/2)` 规律；
- 频差造成的 `360 Delta f` 相角漂移；
- 电压差与无功峰值趋势；
- 故障持续时间与最大功角差/CCT。

结果位于 `results/2026-09-12/04_理论与仿真对比`。

完整运行通常需要数分钟。不要在 MATLAB 正在仿真时重复点击按钮。

## 13. 结果目录

统一结果目录：

```text
results/2026-09-12/
├─ 01_拓扑与初始化
├─ 02_同期与控制
├─ 03_暂态稳定性
└─ 04_理论与仿真对比
```

结果解释见 `results/2026-09-12/今日IEEE9结果简析.md`。

## 14. 重要限制

- 当前控制与稳定性结果来自 SPS 相量模式，适合机电暂态和功角稳定研究；
- 连续基础模型保留用于后续毫秒级 EMT 研究，但当前连续求解速度仍较慢；
- 自动同期模型内已经实现 AND 判据，但偏差量目前由 MATLAB 工况变量输入，尚不是 PLL 实时估计；
- 旧目录 `02_ieee9_existing_baseline` 的异常功率数据仅供调试对照，不应写入最终结论。
