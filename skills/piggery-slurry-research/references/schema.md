# 输入数据规范

自动脚本使用长表 CSV。若原始数据是宽表，先在分析环境中重塑为长表，再运行脚本。

## 必填列

| 列名 | 说明 | 示例 |
|---|---|---|
| `sample_id` | 样品、批次或观测标识；同一配对系列使用共同的批次根 ID | `S001` |
| `stage` | 工艺段代码 | `raw`、`separation`、`anaerobic`、`treatment`、`storage_start`、`storage_150d`、`treatment_effluent`、`limit` |
| `parameter` | 指标代码 | `COD`、`TN`、`NH4-N`、`TP`、`Cu`、`pH`、`EC` |
| `value` | 数值或以 `<数字` 表示的非检出 | `820`、`<0.01` |
| `unit` | 单位 | `mg/L`、`g/L`、`ug/L`、`ng/L`、`mS/cm`、`percent` |

## 建议列

| 列名 | 说明 |
|---|---|
| `batch_id` | 同一条厌氧/后处理/储存批次的唯一 ID；用于阶段配对和去除率 |
| `replicate` | 平行样编号，默认 `1` |
| `site` | 猪场、处理站或试验点 |
| `plot_id` | 田间试验小区或地块 |
| `date` | ISO 日期 `YYYY-MM-DD` |
| `season` | 季节或采样轮次 |
| `method` | 检测方法及方法编号 |
| `lod` | 数值型检出限 |
| `qc_flag` | 现场/实验室质量标记，如 `field_blank`、`duplicate`、`suspect` |
| `notes` | 口径、采样位置或预处理说明 |

## 标准工艺段

`raw`、`separation`、`anaerobic`、`treatment`、`storage_start`、`storage_150d`、`treatment_effluent`、`limit`。

脚本也接受常见别名，例如 `原水 -> raw`、`厌氧沼液 -> anaerobic`、`储存 -> storage_start`、`还田前 -> limit`。若同一阶段有消化前后、分离前后或不同储存时长，应使用更精确的代码，不要合并。

## 标准单位

- 液体质量浓度：`mg/L`、`g/L`、`ug/L` 或 `μg/L`、`ng/L`；脚本换算到 `mg/L` 后比较。
- 固体/沼渣：`mg/kg`、`g/kg`；不得与液体 `mg/L` 比较。
- 电导率：`mS/cm`。
- pH：`pH` 或 `dimensionless`。
- 去除率、死亡率：`percent`。
- COD/TN：`ratio`。

## 非检出与缺失

- 非检出写 `<LOD值`，例如 `<0.01`；保留数值型 `lod` 列或让检测方法表提供 LOD。
- 未检测写 `NA` 或留空，并在 `qc_flag` 注明原因；不得写成 `0` 或 `<LOD`。
- 同一条记录的 LOD 来源必须可追溯。

## 最小有效数据

只为范围筛查时，每个 `stage + parameter` 至少应有 1 个有效数值；要做分布和组间推断，应报告实际独立样本量，并由分析方法决定最低要求。

同一分析中应保持分析单元一致。例如，田间试验的设计单位是小区，则多次取样通常属于重复测量，不应视为完全独立的小区样本。

