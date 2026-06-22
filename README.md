# DragonBaby Finance Report

使用 **Typst + Python** 完成的金融风险管理课程实验报告。项目包含两项实验：

1. 固定利率债券的定价、久期、凸性及价格敏感性分析；
2. 三只 A 股组合的一日历史模拟 VaR 计算。

两项实验被排版在同一个 Typst 文档中。仓库同时保留原始行情、派生数据、完整排序结果、矢量图和可复现的生成脚本。

> 主报告：[`金融风险管理实验报告.typ`](金融风险管理实验报告.typ)
>
> 当前渲染版本：[`金融风险管理实验报告.pdf`](金融风险管理实验报告.pdf)

## 项目结果

### 实验一：债券久期与凸性

债券参数为：面值 1000 元、期限 30 年、年付息一次、票面利率 8%、到期收益率 10%。

| 指标 | 结果 |
| --- | ---: |
| 理论价格 | 811.4617 元 |
| Macaulay 久期 | 10.6469 年 |
| 修正久期 | 9.6790 |
| 凸性 | 165.9138 |
| 收益率降至 5% 后的价格 | 1461.1735 元 |
| 收益率升至 10.5% 后的价格 | 773.8140 元 |

![不同凸性倍数下的债券价格敏感性](report_assets/bond_sensitivity.svg)

### 实验二：历史模拟 VaR

组合由以下三只股票组成：

| 股票 | 代码 | 初始价值 |
| --- | --- | ---: |
| 平安银行 | 000001.SZ | 202 万元 |
| 贵州茅台 | 600519.SH | 302 万元 |
| 宁德时代 | 300750.SZ | 701 万元 |
| **合计** | — | **1205 万元** |

历史模拟口径：

- 使用不复权日收盘价；
- 样本期间为 2024-05-27 至 2026-06-18；
- 501 个共同交易日形成 500 个同步一日情景；
- 按组合损失从大到小排序；
- 96% 置信度采用第 20 个最坏损失，不进行分位数插值。

| 指标 | 结果 |
| --- | ---: |
| 一日 96% VaR | 28.6539 万元 |
| 最大历史情景损失 | 144.3861 万元 |
| 最大历史情景盈利 | 137.8704 万元 |
| 平均损失 | -0.9894 万元 |

![500 个历史情景下的组合损失分布](report_assets/var_loss_histogram.svg)

## 目录结构

```text
.
├── 金融风险管理实验报告.typ        # 单一 Typst 报告源文件
├── 金融风险管理实验报告.pdf        # 已渲染报告，可按需重新生成
├── scripts/
│   └── generate_report_assets.py   # 数据获取、计算、断言与图形生成
├── report_data/
│   ├── *_raw.csv                   # 三只股票的原始不复权日线
│   ├── common_closes_501.csv       # 501 个共同交易日收盘价
│   ├── var_scenarios_*.csv         # 500 个 VaR 情景及排序结果
│   ├── var_summary.csv             # VaR 汇总指标
│   └── bond_*.csv                  # 债券现金流和计算结果
├── report_assets/
│   ├── bond_sensitivity.svg        # 债券敏感性矢量图
│   └── var_loss_histogram.svg      # VaR 损失分布矢量图
├── requirements.txt                # 固定版本的 Python 依赖
└── PLANS.md                        # 实施决策、异常记录与验证证据
```

课程提供的 PDF 和 DOCX 是题目及课堂参考资料，不参与报告编译。公开发布前请确认你有权重新分发这些材料。

## 环境要求

- Python 3.12 或兼容版本；
- Typst 0.14.2 或兼容版本；
- `requirements.txt` 中固定的 Python 依赖；
- 可显示中文的字体。当前 Typst 文档优先使用 macOS 自带的宋体、黑体和苹方字体；Linux 环境建议安装 Noto CJK 字体。

## 快速开始

### 1. 创建 Python 环境

macOS / Linux：

```bash
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.txt
```

Windows PowerShell：

```powershell
py -m venv .venv
.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
```

### 2. 离线复算数据与图形

仓库已经包含三只股票的原始 CSV，因此推荐使用离线模式：

```bash
MPLCONFIGDIR=.matplotlib-cache python \
  scripts/generate_report_assets.py --offline
```

该命令会重新生成：

- 债券现金流、价格、久期、凸性及利率情景结果；
- 501 个共同交易日数据；
- 500 个历史模拟情景和完整排序结果；
- 债券敏感性图和 VaR 损失直方图。

脚本内置断言会检查现金流数量、权重和、共同交易日数量、缺失值、价格有效性、情景数、排序单调性及 VaR 顺序位置。

### 3. 重新获取在线行情（可选）

使用当前成功的数据源：

```bash
MPLCONFIGDIR=.matplotlib-cache python \
  scripts/generate_report_assets.py --source tencent
```

自动数据源模式：

```bash
MPLCONFIGDIR=.matplotlib-cache python \
  scripts/generate_report_assets.py --source auto
```

`auto` 会依次尝试 BaoStock、东方财富和腾讯证券。当前随仓库保存的原始行情实际来自腾讯证券，数据口径和生成模式记录在 [`report_data/generation_metadata.csv`](report_data/generation_metadata.csv) 中。

固定截止日为 2026-06-19；该日不是共同交易日，因此当前样本的最后一个有效日期是 2026-06-18。

### 4. 渲染报告

```bash
typst compile 金融风险管理实验报告.typ 金融风险管理实验报告.pdf
```

如需输出逐页 PNG 进行版式检查：

```bash
typst compile 金融风险管理实验报告.typ \
  'report-page-{n}.png' --format png --ppi 120
```

## 计算口径

### 债券部分

- 第 1—29 年现金流为 80 元，第 30 年现金流为 1080 元；
- 按年度复利和到期收益率折现；
- 同时计算 Macaulay 久期、修正久期和标准离散现金流凸性；
- “利率降低 5%”解释为收益率从 10% 降至 5%；
- “利率升高 0.5%”解释为收益率从 10% 升至 10.5%；
- 敏感性图横轴为百分点，代入公式前除以 100。

### VaR 部分

- 三只股票按交易日期内连接；
- 从固定截止日前选择最后 501 个共同有效收盘价；
- 使用相邻收盘价的简单收益率构造 500 个情景；
- 每个情景保持初始投资金额不变；
- 组合损失定义为 `1205 - 情景组合价值`，单位为万元；
- 96% VaR 采用第 20 个最坏损失，不使用插值分位数。

## 数据来源与限制

- 原计划首选 BaoStock，但生成时其 socket 数据服务无法完成登录；
- 东方财富批量接口在生成时也不稳定；
- 最终原始日线由[腾讯证券 K 线接口](https://web.ifzq.gtimg.cn/)获得，并保留 `data_source` 字段；
- 使用的是不复权收盘价，现金分红、送转等公司行为可能影响简单收益率；
- 历史模拟 VaR 依赖样本期代表性，不是损失上限，也不能覆盖所有样本外极端事件；
- 在线数据提供方可能修改历史记录。提交或复核报告时，优先使用仓库内已固定的原始 CSV 和 `--offline` 模式。

## GitHub 上传前检查

公开仓库建议只提交源码、生成脚本、必要数据和图形。至少确认以下事项：

- 不要提交 `.venv/`、`.matplotlib-cache/`、编辑器缓存和逐页 PNG；
- 检查 PDF 与 Typst 封面中是否包含姓名、学号等个人信息；
- 未经课程资料权利人许可，不要公开上传课程 PDF、课件截图或作业汇总 DOCX；
- 生成的最终 PDF 是否提交可按仓库用途决定；只保留 Typst 源文件也可以完整复现；
- 如希望他人复用代码，请在仓库中补充明确的 `LICENSE`。

推荐的 `.gitignore` 内容：

```gitignore
.venv/
.matplotlib-cache/
__pycache__/
*.py[cod]
.DS_Store
report-page-*.png
```

## 许可证与免责声明

本项目当前未附带开源许可证。在添加 `LICENSE` 之前，默认不授予他人复制、修改或再分发代码的权利。

本项目仅用于课程实验和方法演示，不构成投资建议。课程资料、股票名称及行情数据的相关权利归各自权利人或数据提供方所有。
