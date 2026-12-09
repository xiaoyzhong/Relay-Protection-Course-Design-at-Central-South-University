# 发电机并网课程设计：Agent 后续执行任务书

> 适用项目：《电力系统保护和控制》课程设计——题目八：发电机并网模型的建立与并网过程仿真分析  
> 当前环境：MATLAB R2022b + Simscape Electrical / Specialized Power Systems（PSB）  
> 当前已有工程：单机—无穷大系统 + IEEE 9 节点多机系统  
> 本文用途：直接交给代码 / 科研 Agent，要求其按阶段自主执行、验证、保存结果并持续形成最终报告材料。  
> 核心原则：**先保证模型可信，再扩展暂态分析，再加入自动同期与优化控制，最后才考虑更大 IEEE 节点系统。**

---

# 0. Agent 总体工作规则

Agent 在执行本文任务时必须遵守以下规则。

## 0.1 不破坏已有成果

当前已有文件和成果应作为基线保留，不允许直接覆盖到无法恢复。

已有单机模型相关文件：

```text
psb_generator_sync_demo.slx
run_psb_generator_sync_demo.m
psb_generator_sync_results.png
psb_generator_sync_results.mat
psb_theory_vs_simulation.csv
psb_theory_vs_simulation.png
```

已有 IEEE 9 节点工程：

```text
ieee9_sync_study/
├── IEEE9_SynchronousGridConnection.slx
├── build_ieee9_sync_model.m
├── ieee9_parameters.m
├── run_ieee9_sync_study.m
├── plot_ieee9_results.m
├── README.md
├── results_ieee9_sync.csv
├── results_ieee9_sync.mat
├── ieee9_waveforms.png
├── ieee9_condition_summary.png
├── IEEE_9_Bus_System_Single_Line_Diagram.vsdx
├── IEEE_9_Bus_System_Single_Line_Diagram.png
└── draw_ieee9_final.ps1
```

任何重大修改前必须：

1. 保留原文件；
2. 新建阶段性版本；
3. 保证旧脚本仍可运行；
4. 在 `CHANGELOG_AGENT.md` 中记录修改。

推荐目录结构：

```text
./
├── baseline/
├── single_machine/
├── ieee9_sync_study/
├── ieee9_transient_stability/
├── ieee9_auto_sync/
├── ieee9_optimization/
├── ieee39_extension/
├── figures/
├── tables/
├── report_data/
├── references/
├── CHANGELOG_AGENT.md
└── final_report.md
```

---

## 0.2 Agent 每完成一个阶段都必须做的事情

每个阶段必须自动完成：

```text
修改模型 / 脚本
↓
运行 MATLAB 仿真
↓
检查是否报错
↓
检查结果是否物理合理
↓
导出 MAT
↓
导出 CSV
↓
导出 PNG
↓
生成本阶段 summary.md
↓
更新 CHANGELOG_AGENT.md
```

不能只“写代码不运行”。

不能只证明模型可以编译。

必须实际执行仿真并检查输出。

---

## 0.3 数值结果可信度要求

任何结果进入最终报告前都必须检查：

- 单位是否一致；
- pu 值是否合理；
- 发电机额定参数是否一致；
- 50 Hz 基频是否统一；
- 相电压 / 线电压不能混淆；
- RMS / 峰值不能混淆；
- 相角单位 deg / rad 不能混淆；
- 并网前后时间段必须分别统计；
- 异常峰值必须判断是物理现象还是初始化问题；
- 不允许把初始化冲击误写成并网暂态结论。

---

# 1. 第一阶段：冻结当前基准并完成工程自检

## 1.1 目标

先确认当前所有已有工作都能重复运行。

不要立即增加新功能。

首先建立一个“可复现基线”。

---

## 1.2 执行步骤

### Step 1：运行单机—无穷大模型

执行：

```matlab
run_psb_generator_sync_demo
```

检查至少以下工况是否仍能运行：

```text
完全同期
ΔU = +10%
ΔU = -10%
Δf = +0.5 Hz
Δf = -0.5 Hz
Δφ = +20°
Δφ = -20°
```

保存：

```text
baseline/single_machine_baseline.mat
baseline/single_machine_baseline.csv
baseline/single_machine_baseline.png
```

---

### Step 2：运行当前 IEEE 9 节点模型

执行：

```matlab
cd ieee9_sync_study
build_ieee9_sync_model
run_ieee9_sync_study
```

确认以下条件：

- 模型可以自动生成；
- 模型可以编译；
- G1 可以在指定时间并网；
- 六个代表工况均可以执行；
- 能得到 G1 电压；
- 能得到 G1 电流；
- 能得到 G1 P；
- 能得到 G1 Q。

---

### Step 3：生成基准报告

创建：

```text
baseline/baseline_validation.md
```

必须包含：

```text
MATLAB 版本
PSB 版本
仿真求解器
仿真步长
模型运行状态
已有工况
已有输出
已知问题
```

---

## 1.3 验收条件

第一阶段只有满足以下条件才能结束：

- 单机模型全部工况成功运行；
- IEEE 9 模型成功运行；
- 没有 NaN / Inf；
- 没有模型编译错误；
- 输出文件完整；
- 已建立 baseline 文件。

---

# 2. 第二阶段：统一 IEEE 9 节点拓扑

## 2.1 当前问题

目前存在两个不同拓扑。

仿真模型使用：

```text
4-5
4-6
5-7
6-9
7-8
8-9
```

当前 Visio 图使用：

```text
4-5
5-6
6-7
7-8
8-9
9-4
```

最终报告不能让两者同时作为“IEEE 9 节点系统”。

---

# 2.2 推荐方案

优先采用**经典 IEEE / WSCC 9-bus 拓扑**作为最终仿真拓扑。

Agent 应：

1. 查询当前 `ieee9_parameters.m`；
2. 检查线路数据；
3. 检查 `build_ieee9_sync_model.m`；
4. 确认模型到底使用哪一套线路；
5. 将 Visio 图修改为与最终模型一致；
6. 不再保留两套相互冲突的“正式图”。

---

## 2.3 修改 Visio 自动生成脚本

修改：

```text
draw_ieee9_final.ps1
```

使其自动绘制最终仿真拓扑。

要求：

- Bus 1–Bus 9 完整；
- G1 / G2 / G3；
- T1 / T2 / T3；
- Load A / Load B / Load C；
- 每一条 transmission line 与 Simulink 一致；
- A4 横向；
- 黑白；
- 可打印；
- 不发生线路穿过文字。

输出：

```text
IEEE9_Final_Single_Line_Diagram.vsdx
IEEE9_Final_Single_Line_Diagram.png
```

---

## 2.4 验收

Agent 必须生成：

```text
topology_verification.md
```

其中列出：

| Branch | Simulink | Parameter file | Visio |
|---|---:|---:|---:|
| 4-5 | Yes | Yes | Yes |
| ... | ... | ... | ... |

三列必须完全一致。

---

# 3. 第三阶段：IEEE 9 节点潮流初始化

这是当前最重要的技术改进。

---

# 3.1 目标

解决：

- 发电机初始功角不准确；
- 机械输入功率不准确；
- 励磁初始化不准确；
- 并网前就存在较大动态；
- 合闸后的异常峰值可能来源于初始化。

---

# 3.2 实施方式

优先使用：

```text
powergui
→ Load Flow / Machine Initialization
```

或者 MATLAB 脚本调用相应初始化能力。

Agent 必须首先尝试 PSB 自带潮流初始化，而不是手工猜功角。

---

# 3.3 获取以下稳态量

对于 G1 / G2 / G3：

```text
P
Q
Vt
delta
omega
Pm
Vf
```

对于 Bus 1–9：

```text
|V|
angle(V)
```

对于线路：

```text
Pij
Qij
```

---

# 3.4 写回同步机初值

根据潮流结果设置：

```text
rotor angle
initial speed
mechanical power
field voltage
```

确保：

```text
t < tclose
```

期间系统基本处于稳态。

---

# 3.5 稳态验收

在无故障、无并网动作情况下运行：

```text
0 ~ 2 s
```

要求：

```text
|Δf| 尽可能接近 0
|dP/dt| 很小
|dQ/dt| 很小
|dδ/dt| 很小
```

建议自动计算：

```matlab
std(V)
std(P)
std(Q)
std(omega)
```

初始化成功后，这些量应显著小于原模型。

---

# 3.6 输出

```text
ieee9_transient_stability/loadflow_initialization.mat
ieee9_transient_stability/loadflow_initialization.csv
ieee9_transient_stability/loadflow_bus_voltage.png
ieee9_transient_stability/loadflow_generator_state.png
ieee9_transient_stability/loadflow_validation.md
```

---

# 4. 第四阶段：补齐 IEEE 9 节点测量体系

当前只重点测量 G1，不够。

---

# 4.1 Bus 测量

至少对：

```text
Bus 4
Bus 5
Bus 7
Bus 9
```

增加独立三相测量。

如果模型复杂度允许，扩展到 Bus 1–9。

记录：

```text
Va
Vb
Vc
Ia
Ib
Ic
Vabc RMS
V positive sequence
```

---

# 4.2 发电机测量

G1 / G2 / G3 全部输出：

```text
delta
omega
Pe
Qe
Vt
Ia
Ib
Ic
```

最好同时计算：

```text
Δδ12 = δ1 - δ2
Δδ13 = δ1 - δ3
Δδ23 = δ2 - δ3
```

---

# 4.3 系统稳定性指标

Agent 创建统一指标函数，例如：

```text
calculate_stability_metrics.m
```

输入仿真结果，输出：

```text
I_peak
V_min
V_max
P_peak
Q_peak
delta_max
delta_spread_max
omega_max
omega_min
frequency_nadir
settling_time
overshoot
```

---

# 4.4 输出格式

统一每个实验一行 CSV：

```text
case_name
fault_bus
fault_start
fault_clear
deltaU
deltaF
deltaPhi
I_peak
V_min
P_peak
Q_peak
delta_spread_max
frequency_nadir
settling_time
stable
```

---

# 5. 第五阶段：重新系统化研究并网误差

不要只做 6 个案例。

应开始做参数扫描。

---

# 5.1 ΔU 扫描

设置：

```text
ΔU =
-15%
-10%
-5%
0
+5%
+10%
+15%
```

固定：

```text
Δf = 0
Δφ = 0
```

统计：

```text
I_peak
P_peak
Q_peak
settling_time
```

---

# 5.2 Δf 扫描

设置：

```text
Δf =
-1.0
-0.75
-0.5
-0.25
0
+0.25
+0.5
+0.75
+1.0 Hz
```

固定：

```text
ΔU = 0
Δφ = 0
```

---

# 5.3 Δφ 扫描

设置：

```text
Δφ =
-60
-40
-30
-20
-10
-5
0
+5
+10
+20
+30
+40
+60 deg
```

固定：

```text
ΔU = 0
Δf = 0
```

---

# 5.4 绘制规律曲线

至少生成：

```text
I_peak vs ΔU
Q_peak vs ΔU

I_peak vs Δf
P_peak vs Δf

I_peak vs Δφ
P_peak vs Δφ
delta_max vs Δφ
```

Agent 应自动判断是否具有单调性以及是否存在明显非线性。

---

# 6. 第六阶段：建立二维 / 三维同期安全域

这是推荐作为课程设计亮点的内容。

---

# 6.1 二维 Δf–Δφ 扫描

例如：

```text
Δf:
-1 : 0.1 : 1 Hz

Δφ:
-60 : 5 : 60 deg
```

总仿真数量约：

```text
21 × 25 = 525 cases
```

如果运行时间过长，可以先粗扫描：

```text
Δf:
-1 : 0.2 : 1

Δφ:
-60 : 10 : 60
```

再在边界区域细化。

---

# 6.2 输出热力图

生成：

```text
I_peak(Δf, Δφ)
P_peak(Δf, Δφ)
Q_peak(Δf, Δφ)
delta_spread(Δf, Δφ)
```

---

# 6.3 定义安全并网判据

不要凭空给阈值。

可以根据课程研究需要定义相对指标，例如：

```text
I_peak < I_limit
delta_spread < delta_limit
V_min > V_limit
```

然后得到：

```text
safe = 1
unsafe = 0
```

绘制：

```text
safe synchronization region
```

---

# 6.4 可进一步加入 ΔU

做三维参数：

```text
ΔU
Δf
Δφ
```

为了控制算力，建议：

```text
ΔU = [-10%, 0, +10%]
```

分别画三张：

```text
Δf–Δφ 安全域
```

而不是完整三维高密度扫描。

---

# 7. 第七阶段：加入典型电力系统暂态故障

这是下一阶段核心。

---

# 7.1 增加 Three-Phase Fault

在 IEEE 9 系统中加入：

```text
Three-Phase Fault
```

优先研究：

```text
Bus 4
Bus 5
Bus 7
Bus 9
```

---

# 7.2 第一组：三相短路

设置：

```text
fault start = 1.0 s
fault clear = 1.10 s
```

即：

```text
100 ms fault duration
```

记录：

```text
Bus voltage
fault current
G1/G2/G3 rotor angle
G1/G2/G3 speed
G1/G2/G3 active power
G1/G2/G3 reactive power
```

---

# 7.3 输出图

每个 Bus 至少画：

```text
Vbus
Ifault
δ1 δ2 δ3
ω1 ω2 ω3
P1 P2 P3
```

推荐报告主图使用：

```text
δ1 - δCOI
δ2 - δCOI
δ3 - δCOI
```

其中：

```text
δCOI = Σ(Hi * δi) / ΣHi
```

如果同步机惯性常数可获得，则使用 COI。

---

# 8. 第八阶段：故障位置敏感性

保持：

```text
fault duration = 100 ms
```

分别故障：

```text
Bus 4
Bus 5
Bus 7
Bus 9
```

比较：

```text
I_peak
V_min
delta_spread_max
frequency_nadir
settling_time
```

生成表：

| Fault Bus | Ipeak | Vmin | max Δδ | fmin | Stable |
|---|---:|---:|---:|---:|---|

---

# 9. 第九阶段：故障持续时间扫描

对最严重故障位置执行：

```text
50 ms
80 ms
100 ms
120 ms
150 ms
180 ms
200 ms
250 ms
300 ms
```

判断：

```text
稳定
临界
失稳
```

---

# 10. 第十阶段：临界切除时间 CCT

这是暂态稳定分析最值得加入的指标之一。

---

# 10.1 定义失稳判据

推荐至少采用：

```text
max(delta_i - delta_j) > 180 deg
```

或：

```text
转子角持续发散
```

Agent 应避免仅仅因为瞬时超过某个值就判失稳，必须结合后续趋势。

---

# 10.2 搜索 CCT

先粗搜索：

```text
50 ms
100 ms
150 ms
200 ms
...
```

找到：

```text
最后稳定时间 t_stable
第一个失稳时间 t_unstable
```

然后二分搜索。

伪代码：

```matlab
while (t_unstable - t_stable) > 0.005
    t_mid = (t_stable + t_unstable)/2;

    sim();

    if stable
        t_stable = t_mid;
    else
        t_unstable = t_mid;
    end
end

CCT = t_stable;
```

目标精度：

```text
±5 ms
```

---

# 10.3 对多个故障位置计算 CCT

输出：

| Fault location | CCT |
|---|---:|
| Bus 4 | ... |
| Bus 5 | ... |
| Bus 7 | ... |
| Bus 9 | ... |

---

# 11. 第十一阶段：加入不同故障类型

在完成三相短路之后再做。

至少增加：

```text
Single Line-to-Ground
Line-to-Line
Double Line-to-Ground
Three-Phase
```

比较：

```text
fault current
voltage sag
rotor angle
CCT
```

最终得到：

```text
不同故障类型严重程度比较
```

---

# 12. 第十二阶段：加入基础继电保护逻辑

课程名称是“电力系统保护和控制”，因此建议加入简单保护闭环。

---

# 12.1 过电流保护

加入：

```text
Current measurement
RMS
Comparator
Delay / Timer
Trip
Breaker
```

逻辑：

```text
I > Iset
持续 t_delay
→ trip
```

---

# 12.2 测试

设置短路：

```text
fault start = 1.0 s
```

观察：

```text
保护启动时间
断路器动作时间
故障切除时间
故障电流
转子角
```

---

# 12.3 重点研究

改变：

```text
t_delay
```

例如：

```text
40 ms
60 ms
80 ms
100 ms
150 ms
```

观察：

```text
保护动作时间
↓
故障切除时间
↓
系统暂态稳定性
```

这部分可直接与 CCT 联系。

例如：

```text
t_clear < CCT → stable
t_clear > CCT → unstable
```

---

# 13. 第十三阶段：把自动同期逻辑真正放进 Simulink

当前自动同期逻辑是 MATLAB 脚本判据。

必须升级成模型内部控制。

---

# 13.1 输入量

自动同期器输入：

```text
Ug
Us
fg
fs
phi_g
phi_s
```

计算：

```text
ΔU
Δf
Δφ
```

---

# 13.2 判据

初始可使用：

```text
|ΔU| < 0.05 pu
|Δf| < 0.1 Hz
|Δφ| < 5 deg
```

实现：

```text
Abs
Compare To Constant
Logical Operator AND
```

输出：

```text
SYNC_OK
```

---

# 13.3 防抖

不能条件瞬间满足就合闸。

增加：

```text
SYNC_OK 持续 50~100 ms
```

才允许发出：

```text
breaker close
```

---

# 13.4 加入 breaker closing time 补偿

更高级的实现：

若断路器机械合闸时间：

```text
t_cb
```

则提前计算：

```text
phi_future = Δφ + 2πΔf * t_cb
```

判断未来合闸时刻是否满足相角要求。

这可以成为自动同期控制亮点。

---

# 14. 第十四阶段：自动调整频率和电压

不仅判断什么时候合闸，还主动控制 G1 接近期望状态。

---

# 14.1 电压控制

控制目标：

```text
ΔU → 0
```

修改：

```text
Vf
```

增加 PI 控制器：

```text
ΔU
↓
PI
↓
Vf
```

---

# 14.2 频率控制

控制目标：

```text
Δf → 0
```

修改：

```text
Pm
```

增加：

```text
Δf
↓
PI
↓
Pm
```

---

# 14.3 合闸

只有：

```text
ΔU
Δf
Δφ
```

全部进入允许区域才执行并网。

这样形成：

```text
Voltage matching
+
Frequency matching
+
Phase prediction
+
Automatic breaker closing
```

---

# 15. 第十五阶段：增加 AVR

如果当前同步机没有完整 AVR，可加入。

控制：

```text
Vref - Vt
↓
AVR
↓
Vf
```

先使用简单：

```text
PI / first-order AVR
```

不要一开始使用复杂 IEEE Type 系列。

---

# 16. 第十六阶段：增加 Governor

控制：

```text
fref - f
↓
Governor
↓
Pm
```

建议首先使用：

```text
droop + PI
```

研究：

```text
frequency deviation
settling time
active power oscillation
```

---

# 17. 第十七阶段：建立控制性能目标函数

此时才开始做“优化控制”。

推荐目标函数：

```text
J =
w1 * normalized(I_peak)
+
w2 * integral(abs(Δω))
+
w3 * integral(abs(ΔV))
+
w4 * normalized(delta_spread_max)
+
w5 * normalized(settling_time)
```

所有量必须归一化。

否则：

```text
电流
时间
角度
频率
```

量纲不同，会导致权重没有意义。

---

# 18. 第十八阶段：优化 AVR / Governor 参数

不要先上强化学习。

第一版优化变量：

```text
Kp_AVR
Ki_AVR
Kp_GOV
Ki_GOV
```

例如：

```matlab
x = [
Kp_avr
Ki_avr
Kp_gov
Ki_gov
];
```

---

# 18.1 优化算法优先顺序

建议：

```text
1. fmincon
2. particleswarm
3. ga
```

如果存在较强非线性和离散失稳区域：

```text
particleswarm
```

通常更稳妥。

---

# 18.2 参数限制

必须设：

```text
lower bound
upper bound
```

避免 Agent 搜出巨大、不实际的控制参数。

---

# 18.3 优化过程

每个候选参数：

```text
写入模型
↓
运行仿真
↓
计算稳定性指标
↓
计算 J
↓
返回优化器
```

失稳情况：

```text
J = very large penalty
```

---

# 19. 第十九阶段：优化自动同期阈值

可以进一步优化：

```text
ΔU_limit
Δf_limit
Δφ_limit
hold_time
phase_lead
```

目标：

```text
更快完成并网
+
更小并网冲击
```

目标函数：

```text
J_sync =
w1 * I_peak
+
w2 * P_peak
+
w3 * Q_peak
+
w4 * synchronization_time
```

---

# 20. 第二十阶段：控制前后对比

必须做：

```text
Baseline controller
vs
Optimized controller
```

同一个工况下对比：

```text
I_peak
V_min
P_peak
Δω_peak
delta_spread_max
settling_time
CCT
```

输出：

```text
before_after_control.csv
before_after_control.png
```

---

# 21. 第二十一阶段：扰动鲁棒性测试

优化参数不能只对一个工况有效。

必须测试至少：

```text
ΔU = ±10%
Δf = ±0.5 Hz
Δφ = ±20°
```

以及：

```text
Bus 4 fault
Bus 7 fault
不同 fault duration
```

检查优化控制器是否普遍改善。

---

# 22. 第二十二阶段：是否升级 IEEE 39 节点

这一阶段必须放最后。

只有在以下条件全部完成后才做：

- IEEE 9 潮流初始化完成；
- 并网参数扫描完成；
- 暂态故障完成；
- CCT 完成；
- 自动同期完成；
- AVR / Governor 完成；
- 优化控制完成。

---

# 22.1 IEEE 39 的定位

不要重新做全部工作。

IEEE 39 应仅作为：

```text
方法扩展验证
```

验证：

```text
自动同期策略
暂态分析脚本
稳定性指标
优化控制器
```

能否迁移到更大系统。

---

# 22.2 推荐迁移内容

只选择一个发电机作为并网研究对象。

执行：

```text
正常运行
+
一个典型并网工况
+
一个三相短路
+
优化前后比较
```

足够。

不需要重新做数百个工况。

---

# 23. 推荐最终课程设计技术路线

最终报告建议形成：

```text
并网理论
↓
单机—无穷大系统
↓
ΔU / Δf / Δφ 基础验证
↓
IEEE 9 多机系统
↓
潮流初始化
↓
并网参数扫描
↓
同期安全域
↓
暂态故障
↓
故障位置与持续时间
↓
CCT
↓
继电保护动作
↓
自动同期控制
↓
AVR + Governor
↓
优化控制
↓
IEEE 39 扩展验证
```

---

# 24. 推荐最终报告章节

Agent 最终应生成：

```text
final_report.md
```

结构：

```text
第 1 章 绪论

第 2 章 发电机并网理论
2.1 同期条件
2.2 电压差影响
2.3 频率差影响
2.4 相角差影响
2.5 并网冲击电流理论分析

第 3 章 单机—无穷大系统建模
3.1 PSB 模型
3.2 参数设置
3.3 仿真工况
3.4 理论与仿真比较

第 4 章 IEEE 9 节点多机系统
4.1 系统结构
4.2 潮流初始化
4.3 发电机动态模型
4.4 测量体系

第 5 章 多机系统并网特性
5.1 电压差
5.2 频率差
5.3 相角差
5.4 参数扫描
5.5 同期安全域

第 6 章 电力系统暂态稳定分析
6.1 三相短路
6.2 不同故障位置
6.3 不同故障持续时间
6.4 转子角稳定
6.5 临界切除时间

第 7 章 继电保护与系统稳定性
7.1 过电流保护
7.2 断路器动作
7.3 保护动作时间
7.4 CCT 与保护配合

第 8 章 自动同期控制
8.1 自动同期判据
8.2 电压控制
8.3 频率控制
8.4 相角预测
8.5 自动合闸

第 9 章 优化控制
9.1 优化目标
9.2 参数
9.3 优化算法
9.4 优化结果
9.5 鲁棒性分析

第 10 章 IEEE 39 节点扩展验证

第 11 章 结论
```

---

# 25. Agent 图表输出要求

所有报告图：

```text
PNG
300 dpi
白底
统一字体
统一字号
统一线宽
```

同时保存：

```text
.fig
```

建议命名：

```text
fig_01_single_machine_model.png
fig_02_deltaU_current.png
fig_03_deltaF_power.png
fig_04_deltaPhi_current.png
fig_05_ieee9_topology.png
fig_06_bus_voltage.png
fig_07_rotor_angle_fault.png
fig_08_cct.png
fig_09_sync_safe_region.png
fig_10_optimized_control.png
```

---

# 26. 表格输出要求

所有关键结果导出 CSV。

至少包括：

```text
table_sync_cases.csv
table_parameter_sweep.csv
table_fault_location.csv
table_fault_duration.csv
table_cct.csv
table_protection.csv
table_control_comparison.csv
table_optimization.csv
```

---

# 27. Agent 最终必须生成的文件

最终工程根目录至少包含：

```text
final_report.md
final_summary.md
CHANGELOG_AGENT.md

figures/
tables/
report_data/

single_machine/
ieee9_sync_study/
ieee9_transient_stability/
ieee9_auto_sync/
ieee9_optimization/
ieee39_extension/
```

---

# 28. Agent 自主决策规则

Agent 在执行过程中可以自主修改：

```text
脚本结构
函数拆分
日志系统
绘图函数
CSV 数据格式
模型自动构建方式
参数扫描方式
并行仿真方式
```

但不得擅自改变：

```text
课程研究主题
50 Hz 系统假设
最终 IEEE 9 基准拓扑
原始单机模型结论
已有验证结果
```

---

# 29. Agent 发现异常时的处理

如果出现：

```text
电流峰值异常巨大
电压持续振荡
转子角持续漂移
仿真无法收敛
```

不得直接调整参数“让结果好看”。

必须依次检查：

```text
潮流初始化
同步机额定参数
变压器变比
线路参数
负荷参数
机械功率
励磁电压
断路器初始状态
fault 状态
solver
sample time
powergui
```

并写入：

```text
debug_notes.md
```

---

# 30. 推荐 Agent 实际执行顺序

严格按以下优先级执行：

```text
P0 备份 + baseline
P0 IEEE 9 拓扑统一
P0 潮流初始化
P0 测量体系完善

P1 ΔU / Δf / Δφ 参数扫描
P1 Δf–Δφ 同期安全域
P1 三相故障
P1 故障位置分析
P1 故障时间分析
P1 CCT

P2 简单保护
P2 Simulink 自动同期
P2 自动电压 / 频率调整

P3 AVR / Governor
P3 优化控制
P3 鲁棒性分析

P4 IEEE 39 扩展验证
```

---

# 31. 第一轮 Agent 现在立即应该执行什么

Agent 不应从 IEEE 39 开始。

现在立即执行：

```text
TASK 1
备份现有单机和 IEEE 9 项目。

TASK 2
运行全部已有模型，建立 baseline。

TASK 3
检查 IEEE 9 Simulink、参数文件和 Visio 的拓扑。

TASK 4
选择并固定经典 IEEE 9 拓扑。

TASK 5
修正 Visio，使其与 Simulink 完全一致。

TASK 6
进行 IEEE 9 潮流初始化。

TASK 7
验证无扰动情况下三台发电机能够稳定运行。

TASK 8
增加 G1/G2/G3 和主要 Bus 的完整测量。

TASK 9
生成新的基准数据。

TASK 10
开始 ΔU / Δf / Δφ 参数扫描。
```

完成 TASK 1–10 后，Agent 应暂停扩展模型，先生成：

```text
stage1_to_stage5_review.md
```

其中总结：

```text
修改了什么
模型当前是否可信
有哪些异常
哪些数据已经可以用于课程报告
是否满足进入暂态故障分析阶段
```

只有确认 IEEE 9 基准系统可信后，再进入：

```text
三相故障
→ CCT
→ 保护
→ 自动同期
→ 优化控制
```

---

# 32. 推荐最终研究定位

如果上述内容完成，课程设计不再只是：

> “发电机并网模型建立和简单仿真”

而可以形成：

> **基于 IEEE 多机系统的同步发电机并网特性、暂态稳定及自动同期优化控制研究**

其核心贡献链条为：

```text
并网误差
↓
电磁冲击
↓
多机暂态响应
↓
暂态稳定边界
↓
保护切除
↓
自动同期
↓
优化控制
```

这比单纯将 IEEE 9 节点换成 IEEE 39 / 118 节点更有技术含量，也更适合作为《电力系统保护和控制》课程设计的完整深化路线。
