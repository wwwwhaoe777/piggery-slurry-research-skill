# Piggery Slurry Research Skill

面向养猪废水、厌氧沼液和还田研究的数据分析与文献查询技能。

在线浏览页面：

https://wwwwhaoe777.github.io/piggery-slurry-research-skill/

仓库中的技能目录：

```text
skills/piggery-slurry-research/
```

## 功能

- 查询不同工艺流程的污染物参考范围和法定还田限值。
- 查询指标偏低/偏高的原因、处理措施和复测项目。
- 完成 CSV 长表的数据质量审计、单位换算、范围比对、异常筛查和批次阶段变化。
- 提供数据预处理、EDA、统计检验、可视化、敏感性分析和证据化研究结论规范。
- 生成自包含 HTML 报告与证据账本。

## 安装到个人 Codex 用户目录

在仓库根目录运行：

```powershell
$destination = Join-Path $HOME ".agents\skills"
New-Item -ItemType Directory -Force -Path $destination | Out-Null
Copy-Item -LiteralPath ".\skills\piggery-slurry-research" -Destination $destination -Recurse -Force
```

安装后在新分析项目中调用：

```text
$piggery-slurry-research 分析当前项目中的沼液监测数据，完成清洗、EDA、可视化并给出证据化结论。
```

## 快速查询

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\skills\piggery-slurry-research\scripts\query_knowledge.ps1 `
  -Stage anaerobic -Parameter Cu
```

## 一键描述分析

输入 CSV 应为长表，字段说明见
`skills/piggery-slurry-research/references/schema.md`。

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\skills\piggery-slurry-research\scripts\run_analysis.ps1 `
  -InputCsv .\data\monitoring_long.csv `
  -OutputDir .\analysis_output
```

## 使用边界

技能中的文献范围用于筛查，不是许可证。法定结论应依据项目所在地现行标准、适用类别和有资质检测结果；自动脚本不会把相关性自动解释为因果关系。
