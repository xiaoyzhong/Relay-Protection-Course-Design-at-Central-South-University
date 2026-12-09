# 发电机并网课程设计工程总览

本工程分层保存原有成果和后续优化任务，避免修改不可恢复。

```text
baseline/                    原始快照和不可覆盖基线
single_machine/              单机—无穷大 PSB 模型及结果
ieee9_sync_study/            原有 IEEE 9 节点工程
ieee9_transient_stability/   拓扑审查、稳定性指标和后续故障分析
ieee9_auto_sync/             自动同期阶段（待实现）
ieee9_optimization/          控制优化阶段（待实现）
ieee39_extension/            IEEE 39 节点扩展（待实现）
figures/                     报告 PNG 图
tables/                      报告 CSV 表
report_data/                 审查、调试和报告数据
references/                  任务书和优化建议
```

根目录已有模型保持不变；任何后续重大修改都应建立新版本并记录于 `CHANGELOG_AGENT.md`。
