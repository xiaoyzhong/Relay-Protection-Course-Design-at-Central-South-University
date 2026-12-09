# 电力系统保护与控制课程设计报告

本目录是独立的 LaTeX 报告工程，格式参考公开的中南大学本科生毕业设计 LaTeX 模板（`CSU_Thesis_Template`，非中南大学官方 LaTeX 类文件）。封面和页眉已改为“电力系统保护与控制课程设计”。

## 文件说明

- `课程设计报告.tex`：主文件；
- `cover.tex`：课程设计封面；
- `abstract.tex`：中英文摘要；
- `body.tex`：按课程设计内容整理的正文；
- `pictures/`：从单机并网和 IEEE9 仿真结果目录复制的拓扑图、响应图和理论对比图；
- `literature/thesis.bib`：电力系统稳定性、SPS 和 MATPOWER 参考文献；
- `appendix.tex`：模板附录，可按需要补充 MATLAB 代码清单。

## 编译

建议使用 XeLaTeX 编译两次，并在需要参考文献时运行 BibTeX：

```text
xelatex 课程设计报告.tex
bibtex 课程设计报告
xelatex 课程设计报告.tex
xelatex 课程设计报告.tex
```

也可以在 TeXstudio、Overleaf 或安装完整 Perl 环境的 MiKTeX 中打开 `课程设计报告.tex` 编译。

当前工作机的 MiKTeX `latexmk` 缺少 Perl 脚本引擎，自动编译命令可能失败；这不影响报告源文件和图表内容。若 XeLaTeX 首次运行停留在宏包安装，请在 MiKTeX Console 中完成宏包和字体安装后重新编译。

## 报告数据来源

单机—无穷大系统的当前有效 19 工况数据来自：

`../02_单机并网实验/results/live_batches/20260919_111321/`

其中增强理论比较统一了合闸时刻、合闸瞬间的电压/频率/相角差、A 相合闸点，并在理论阻抗中计入同步机次暂态电抗，通过 RL 微分方程保留直流衰减分量；理论与仿真主要按首周波正序基波 RMS 比较。计算说明见：

`../02_单机并网实验/results/live_batches/20260919_111321/单机PSB_增强理论首周波RMS比较.md`

IEEE 9 节点系统的数据和图表来自：

`../03_IEEE9节点深化工程/results/2026-09-12/`

报告中使用的理论—仿真比较结论详见：

`../03_IEEE9节点深化工程/results/2026-09-12/04_理论与仿真对比/理论与仿真比较结论.md`


已编译的 29 页报告见 `课程设计报告.pdf`。
