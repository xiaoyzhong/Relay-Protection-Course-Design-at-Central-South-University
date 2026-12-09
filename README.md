# 电力系统保护与控制课程设计

本项目使用 MATLAB/Simulink 分析同步发电机并网暂态。从单机—无穷大电网实验出发，进一步研究 IEEE 9 节点系统中的自动同期、调频调压、故障暂态与新能源接入。

## 从哪里开始

| 内容 | 入口 |
| --- | --- |
| 课程任务 | [任务书与要求](01_课程任务与要求/) |
| 单机并网 | [模型、运行方法和 19 工况结果](02_单机并网实验/) |
| IEEE 9 节点工程 | [工程说明、模型和仿真结果](03_IEEE9节点深化工程/) |
| 课程设计报告 | [报告 PDF 与 LaTeX 源稿](07_课程设计报告_LaTeX/) |
| 并网过程专题分析 | [专题 PDF 与源码](10_发电机并网过程专题分析/) |
| 并网试验台 | [Demo 与运行说明](09_并网试验台Demo/) |
| 闭环同期和调频调压 | [演示与运行说明](11_闭环同期与并网后调频调压/) |
| 新能源接入 | [模型、研究方案与结果](12_新能源接入拓展/) |
| 仿真图表 | [结果汇总](06_汇总图表/) |

## 运行仿真

完整仿真使用 MATLAB R2022b、Simulink 和 Simscape Electrical（Specialized Power Systems）。在 MATLAB 中将当前文件夹切换到仓库根目录，再运行所需入口。

```matlab
% IEEE 9 节点仿真界面
addpath('03_IEEE9节点深化工程')
start_ieee9_ui
```

Windows 也可双击 `启动IEEE9课程设计演示.bat`。批处理会从 PATH 查找 MATLAB，也可通过 MATLAB_EXE 环境变量指定其位置。

## 复现 19 组单机并网工况

仓库提供 CSV 指标、趋势图和复现脚本。完整时域回放文件约 223 MB，可从仓库根目录运行下列命令生成。并网试验台会自动发现新生成的批次。

```matlab
addpath(fullfile('02_单机并网实验', 'src'))
summary = run_single_psb_batch('CloseTime', 0.20, 'StopTime', 0.50);
compare_psb_enhanced_theory(summary.outputDir)
```
