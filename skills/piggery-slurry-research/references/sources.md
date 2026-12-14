# 来源、证据等级与更新记录

资料核对日期：2026-12-14。

## 使用规则

- 官方标准优先于论文，论文优先于单个工程案例。
- 本文的来源只支持其研究对象、介质、工艺和检测方法；不得把欧洲或某一地区范围直接当作全国猪场标准。
- 需要用于合规判定时，重新核对标准现行版本、实施状态、适用类别和当地更严格要求。
- 若用户提供了项目自有数据，优先使用项目历史基线和本地方法检出限。

## 来源清单

| 编号 | 来源 | 本 skill 中的用途 | 限制 |
|---|---|---|---|
| S0 | OpenAI Developers, [Agent Skills](https://developers.openai.com/codex/skills) | 技能目录、`SKILL.md` 结构和用户技能位置依据 | 不用于环境数据 |
| S1 | [Codex Configuration Reference](https://developers.openai.com/codex/config-reference) | `skills.config` 路径与启停方式 | 本项目无需额外注册路径 |
| S2 | Dosta et al. (2021), [Treatment of Manure and Digestate Liquid Fractions Using Membranes](https://pmc.ncbi.nlm.nih.gov/articles/PMC8002686/), DOI `10.3390/ijerph18063107` | 原猪粪浆、固液分离液相和厌氧消化液的组成表 | 综述汇总多来源、样本有限；以浆液密度约 1 kg/L 做单位近似 |
| S3 | [嘉兴市规模化养猪场沼液水质调查研究](https://www.hjkx.ac.cn/hjkx/ch/html/20140731.htm)，《环境科学》2014, 35(7) | 厌氧沼液常规指标、重金属和 10 种抗生素范围 | 浙江嘉兴 10 家猪场，四季各一次采样，不能代表全国 |
| S4 | [两种膜生物反应器处理养猪沼液的比较研究](https://www.hjkx.ac.cn/hjkx/ch/html/20150926.htm)，《环境科学》2015, 36(9) | MBR/BF-MBR 进出水与去除率 | 试验工况有限；不能用去除率反推所有场的出水 |
| S5 | Chen et al. (2024), [Effects of Long-Term Storage of Pig Slurry on Nitrogen Loss in Different Seasons and Storage Conditions](https://elibrary.asabe.org/azdez.asp?JID=3&AID=54715&CID=ja2024&v=67&i=3&T=1&redirType=toc_journals.asp&conf=t), DOI `10.13031/ja.15677` | 150 d 储存的 pH、COD、EC 和氮损失 | 受控小试、四季差异大 |
| S6 | 徐微等 (2024), [结晶磷回收联合 A/O 工艺处理猪场沼液工艺特性](https://www.aeeisp.com/nygcxb/cn/article/Y2024/I19/208) | 磷结晶+A/O 单案例进出水 | 单套试验，不能作普适设计值 |
| L1 | [GB/T 40750-2021《农用沼液》官方题录](https://openstd.samr.gov.cn/bzgk/std/newGbInfo?hcno=6C222BAD927789BC15B32FC9DB4CD7FC) | 农用沼液分类与限值 | 必须核对现行原表和类别；II、III 类限值不同 |
| L2 | [GB/T 25246-2025《畜禽粪肥还田技术规范》官方题录](https://openstd.samr.gov.cn/bzgk/std/newGbInfo?hcno=F175989508B1FD044211ECD51E793A8B) | 还田处理、施用和记录要求 | 现行版本于 2025-08-01 实施 |
| L3 | [生态环境部 2025 年关于畜禽粪污还田利用标准的答复](https://www.mee.gov.cn/xxgk2018/xxgk/xxgk13/202511/t20251114_1133675.html) | 明确农用沼液还田宜执行 GB/T 40750 | 具体项目仍须核对地方和用途 |
| L4 | [GB 15618-2018《土壤环境质量 农用地土壤污染风险管控标准（试行）》官方题录](https://openstd.samr.gov.cn/bzgk/std/newGbInfo?hcno=DF1D0CD8002B4CC1F7BF1C6767B259CE&refer=outter) | 还田土壤重金属筛选和管控 | 土壤标准不是液体浓度标准 |
| L5 | [GB 5084-2021《农田灌溉水质标准》官方题录](https://openstd.samr.gov.cn/bzgk/std/newGbInfo?hcno=669AEB1EC9ACB543BEFE9A53A0F04007&refer=outter) | 灌溉水去向的限值核验 | 仅适用于相应利用路径 |
| L6 | NY/T 2374-2013《沼气工程沼液沼渣后处理技术规范》 | 沼液资源化前的沉淀、消毒、贮存等技术框架 | 应在使用时核对标准现行状态 |

## 关键范围的可复核性

- S2 的表 3、表 4 提供原粪浆、分离液和厌氧消化液的组成；范围是多个研究结果的最小—最大值或原始区间，不是统计置信区间。
- S3 的表 1、表 2 提供 10 家猪场的重金属和抗生素原始数据；本文范围按其原始最小—最大值汇总。
- S5 的表 1、表 3 与正文提供储存前后的实测值和氮损失；S5 的试验对象是猪粪浆，贮存结论向厌氧沼液外推时需注明。
- L1 的数值按非浓缩沼液肥料 I 类整理；必须保留类别、施用方式和检测方法信息。

## 何时必须联网更新

- 用户要求法定合规、许可、环评或监管报告结论。
- 标准发布日、实施日、修订状态或地方标准可能变化。
- 用户需要全国或区域代表性设计值，而本文只有案例或广义综述。
- 用户的数据涉及新污染物、抗性基因、特定药物或新的检测方法。

