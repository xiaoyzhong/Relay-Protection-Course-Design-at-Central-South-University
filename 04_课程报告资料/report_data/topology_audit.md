# IEEE 9 节点拓扑审查

## 审查对象

### Simulink 模型脚本

`ieee9_sync_study/build_ieee9_sync_model.m` 的 `p.branches` 为：

```text
4-5
4-6
5-7
6-9
7-8
8-9
```

这对应经典 MATPOWER case9 的常见支路拓扑。

### 当前 Visio 图纸

`ieee9_sync_study/draw_ieee9_final.ps1` 绘制的环网为：

```text
4-5
5-6
6-7
7-8
8-9
9-4
```

## 结论

两者不是同一套拓扑。按照任务书“图纸拓扑 = Simulink 拓扑 = 参数表”的要求，当前状态不能直接作为最终统一版报告图。

本阶段只完成审查和记录，没有擅自覆盖旧模型。下一阶段必须由课程设计负责人确认采用经典 MATPOWER case9，还是采用参考图中的六节点环网；确认后再建立 `ieee9_sync_study_v2/` 或在受控版本中同步修改模型、参数、图纸和报告。
