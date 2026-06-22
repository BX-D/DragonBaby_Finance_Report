#let navy = rgb("17365d")
#let blue = rgb("2f75b5")
#let light-blue = rgb("eaf2f8")
#let pale = rgb("f5f7fa")
#let rule = rgb("b8c4ce")
#let red = rgb("c62828")
#let green = rgb("237a57")

#set page(
  paper: "a4",
  margin: (top: 24mm, bottom: 23mm, left: 25mm, right: 25mm),
  header: none,
  footer: none,
)
#set text(
  font: ("Songti SC", "STSong", "PingFang SC"),
  size: 10.5pt,
  lang: "zh",
)
#set par(justify: true, leading: 0.74em, first-line-indent: 2em)
#set heading(numbering: "1.1")
#set table(
  stroke: 0.45pt + rule,
  inset: (x: 5pt, y: 4pt),
  align: (left, center),
)

#show heading.where(level: 1): it => block(
  above: 12pt,
  below: 10pt,
  breakable: false,
)[
  #set text(font: ("Heiti SC", "STHeiti", "PingFang SC"), size: 18pt,
    weight: "bold", fill: navy)
  #it
  #v(3pt)
  #line(length: 100%, stroke: 1.2pt + blue)
]

#show heading.where(level: 2): it => block(
  above: 10pt,
  below: 6pt,
  breakable: false,
)[
  #set text(font: ("Heiti SC", "STHeiti", "PingFang SC"), size: 13.5pt,
    weight: "bold", fill: navy)
  #it
]

#show heading.where(level: 3): it => block(
  above: 7pt,
  below: 4pt,
  breakable: false,
)[
  #set text(font: ("Heiti SC", "STHeiti", "PingFang SC"), size: 11.5pt,
    weight: "bold", fill: blue)
  #it
]

#show raw.where(block: true): set text(
  font: ("Menlo", "Courier New"),
  size: 7pt,
)

#let fmt(value, digits: 4) = {
  str(calc.round(float(value), digits: digits))
}

#let pct(value, digits: 3) = {
  str(calc.round(float(value) * 100, digits: digits)) + "%"
}

#let metric(rows, key) = {
  rows.find(row => row.at(0) == key).at(1)
}

#let caption(kind, number, body) = align(center)[
  #v(3pt)
  #text(size: 9pt, weight: "semibold")[#kind #number　#body]
]

#let note(title, body, color: blue) = block(
  width: 100%,
  fill: color.lighten(88%),
  stroke: (left: 3pt + color),
  inset: (x: 10pt, y: 8pt),
  radius: (right: 3pt),
  above: 7pt,
  below: 7pt,
)[
  #set par(first-line-indent: 0em)
  #text(weight: "bold", fill: color)[#title：] #body
]

#let bond-summary = csv("report_data/bond_summary.csv").slice(1)
#let bond-cashflows = csv("report_data/bond_cashflows.csv").slice(1)
#let bond-scenarios = csv("report_data/bond_rate_scenarios.csv").slice(1)
#let var-summary = csv("report_data/var_summary.csv").slice(1)
#let var-scenarios = csv("report_data/var_scenarios_sorted.csv").slice(1)
#let generation-meta = csv("report_data/generation_metadata.csv").slice(1)

// 封面
#align(center)[
  #v(15mm)
  #text(font: ("Heiti SC", "STHeiti", "PingFang SC"), size: 15pt,
    weight: "bold", fill: blue)[四川农业大学]
  #v(14mm)
  #text(font: ("Heiti SC", "STHeiti", "PingFang SC"), size: 28pt,
    weight: "bold", fill: navy)[金融风险管理实验报告]
  #v(8mm)
  #line(length: 72%, stroke: 1.4pt + blue)
  #v(8mm)
  #text(size: 15pt, weight: "semibold")[实验报告一：债券久期、凸性与价格敏感性]
  #v(3mm)
  #text(size: 15pt, weight: "semibold")[实验报告二：A 股组合历史模拟 VaR]
  #v(25mm)
  #table(
    columns: (33mm, 72mm),
    stroke: none,
    inset: (x: 4pt, y: 7pt),
    align: (right, left),
    [*班级：*], [金融202302],
    [*姓名：*], [龙玲玲],
    [*学号：*], [202301775],
    [*课程：*], [金融风险管理],
    [*完成日期：*], [2026 年 6 月],
  )
  #v(18mm)
]

#pagebreak()
#set page(
  header: context align(right)[
    #text(size: 8.5pt, fill: rgb("65727e"))[金融风险管理实验报告]
  ],
  footer: context align(center)[
    #text(size: 8.5pt, fill: rgb("65727e"))[
      第 #counter(page).display("1") 页
    ]
  ],
)

#outline(title: [目录], depth: 2, indent: auto)

#pagebreak()
= 实验报告一：债券久期、凸性与价格敏感性

== 实验目的与题目说明

本实验研究固定利率债券的利率风险。给定面值 1000 元、期限 30 年、每年付息一次、票面利率 8%、到期收益率 10%，首先逐期构造现金流并计算理论价格、久期与凸性；随后比较精确重定价、久期近似和久期—凸性近似，并考察不同凸性水平下债券价格对利率变化的响应。

#note(
  [口径说明],
  [题目中的“利率降低 5%”解释为到期收益率由 10% 降至 5%，即下降 5 个百分点；“利率升高 0.5%”解释为由 10% 升至 10.5%。敏感性图横轴单位为百分点，代入公式时除以 100。],
)

== 理论原理

债券价格等于未来现金流按到期收益率折现后的现值之和：

#align(center)[
  $ P = sum_(t=1)^n frac("CF"_t, (1+y)^t) $
  #h(12mm) (1)
]

第 $t$ 期现金流现值占债券价格的权重为 $w_t$，Macaulay 久期、修正久期与凸性分别为：

#align(center)[
  $ w_t = frac("CF"_t/(1+y)^t, P), quad
    D_("Mac") = sum_(t=1)^n t w_t, quad
    D_("mod") = frac(D_("Mac"), 1+y) $
  #h(8mm) (2)
]

#align(center)[
  $ C = frac(sum_(t=1)^n t(t+1) "CF"_t/(1+y)^t, P(1+y)^2) $
  #h(12mm) (3)
]

当收益率变化为 $Delta y$ 时，久期—凸性二阶近似为：

#align(center)[
  $ frac(Delta P, P) approx -D_("mod") Delta y + frac(1, 2) C (Delta y)^2 $
  #h(8mm) (4)
]

== 参数、现金流与权重

#table(
  columns: (1.2fr, 1fr, 1fr, 1fr),
  fill: (x, y) => if y == 0 { navy } else if calc.odd(y) { pale } else { white },
  align: (left, center, center, center),
  table.header(
    [#text(fill: white, weight: "bold")[参数]],
    [#text(fill: white, weight: "bold")[数值]],
    [#text(fill: white, weight: "bold")[参数]],
    [#text(fill: white, weight: "bold")[数值]],
  ),
  [面值], [1000 元], [期限], [30 年],
  [票面利率], [8%], [年息票], [80 元],
  [初始收益率], [10%], [付息频率], [每年 1 次],
)
#caption([表], [1], [债券基本参数])

第 1—29 期现金流均为 80 元，第 30 期现金流为“80 元息票 + 1000 元本金”。下表列出全部现金流、折现因子、现值及权重。

#table(
  columns: (0.7fr, 1.1fr, 1.3fr, 1.3fr, 1.1fr),
  fill: (x, y) => if y == 0 { navy } else if calc.odd(y) { pale } else { white },
  align: (center, right, right, right, right),
  table.header(
    [#text(fill: white, weight: "bold")[期次]],
    [#text(fill: white, weight: "bold")[现金流/元]],
    [#text(fill: white, weight: "bold")[折现因子]],
    [#text(fill: white, weight: "bold")[现值/元]],
    [#text(fill: white, weight: "bold")[权重]],
  ),
  ..bond-cashflows.map(row => (
    row.at(0),
    fmt(row.at(1), digits: 2),
    fmt(row.at(2), digits: 6),
    fmt(row.at(3), digits: 4),
    fmt(row.at(4), digits: 6),
  )).flatten(),
)
#caption([表], [2], [30 期现金流、现值及权重])

== 计算结果

#let bond-price = metric(bond-summary, "price")
#let weight-sum = metric(bond-summary, "weight_sum")
#let d-mac = metric(bond-summary, "macaulay_duration")
#let d-mod = metric(bond-summary, "modified_duration")
#let convexity = metric(bond-summary, "convexity")

#table(
  columns: (2.1fr, 1fr, 2.1fr, 1fr),
  fill: (x, y) => if y == 0 { navy } else if calc.odd(y) { pale } else { white },
  align: (left, right, left, right),
  table.header(
    [#text(fill: white, weight: "bold")[指标]],
    [#text(fill: white, weight: "bold")[结果]],
    [#text(fill: white, weight: "bold")[指标]],
    [#text(fill: white, weight: "bold")[结果]],
  ),
  [理论价格], [#fmt(bond-price) 元],
  [现值权重之和], [#fmt(weight-sum, digits: 8)],
  [Macaulay 久期], [#fmt(d-mac) 年],
  [修正久期], [#fmt(d-mod)],
  [凸性], [#fmt(convexity)],
  [初始到期收益率], [10%],
)
#caption([表], [3], [债券定价、久期与凸性结果])

权重之和为 #fmt(weight-sum, digits: 8)，说明逐期现金流现值已完整归一化。理论价格为 #fmt(bond-price) 元，低于面值 1000 元，原因是票面利率 8% 低于市场要求收益率 10%。Macaulay 久期为 #fmt(d-mac) 年，明显小于 30 年到期期限，反映投资者在到期前持续收到息票现金流。

=== 两种利率变动情景

#table(
  columns: (1.4fr, 0.8fr, 1fr, 1fr, 1fr, 1.15fr),
  fill: (x, y) => if y == 0 { navy } else if calc.odd(y) { pale } else { white },
  align: (left, right, right, right, right, right),
  table.header(
    [#text(fill: white, weight: "bold")[情景]],
    [#text(fill: white, weight: "bold")[新收益率]],
    [#text(fill: white, weight: "bold")[新价格/元]],
    [#text(fill: white, weight: "bold")[精确变化]],
    [#text(fill: white, weight: "bold")[久期近似]],
    [#text(fill: white, weight: "bold")[久期—凸性]],
  ),
  ..bond-scenarios.map(row => (
    row.at(0),
    pct(row.at(1), digits: 1),
    fmt(row.at(2), digits: 4),
    fmt(row.at(3), digits: 4) + "%",
    fmt(row.at(4), digits: 4) + "%",
    fmt(row.at(5), digits: 4) + "%",
  )).flatten(),
)
#caption([表], [4], [精确重定价与近似结果比较])

当收益率从 10% 降至 5% 时，精确价格上升至 1461.1735 元，涨幅为 80.0668%。久期近似仅给出 48.3949%，加入凸性后提高到 69.1341%，方向与幅度均有所改善，但仍低估实际涨幅。这说明久期—凸性公式本质上是价格—收益率曲线在初始点附近的二阶展开，5 个百分点的变动已经超出良好的局部近似范围。

当收益率从 10% 升至 10.5% 时，精确跌幅为 4.6395%，久期近似为 4.8395%，久期—凸性近似为 4.6321%。较小的收益率变动下，凸性修正将绝对误差从约 0.2000 个百分点降到约 0.0074 个百分点。

== 凸性倍数与价格变化关系

#figure(
  image("report_assets/bond_sensitivity.svg", width: 94%),
  caption: [固定修正久期下，不同凸性倍数的债券价格敏感性],
)

四条曲线具有相同的一阶斜率，因此在 $Delta y = 0$ 附近方向一致。凸性越高，曲线向上弯曲越明显：利率下降时价格上涨更多，利率上升时价格下跌被部分抵消。凸性为 0 时退化为纯久期线性近似；凸性为 $C$、$3C$ 和 $5C$ 时，二阶项依次增强。

== 实验一结论

本实验验证了债券价格与到期收益率反向变动，并呈现正凸性。修正久期能够描述初始点的一阶利率敏感度，凸性进一步刻画曲率。对于 0.5 个百分点的小幅变动，久期—凸性近似与精确重定价高度接近；对于 5 个百分点的大幅变动，应直接对现金流重新定价，不能只依赖局部近似。

#pagebreak()
== 实验一核心代码

```python
import numpy as np

face, coupon_rate, maturity, y = 1000.0, 0.08, 30, 0.10
t = np.arange(1, maturity + 1, dtype=float)
cash_flow = np.full(maturity, face * coupon_rate)
cash_flow[-1] += face

discount_factor = 1 / (1 + y) ** t
present_value = cash_flow * discount_factor
price = present_value.sum()
weight = present_value / price

macaulay_duration = (t * weight).sum()
modified_duration = macaulay_duration / (1 + y)
convexity = (
    (t * (t + 1) * present_value).sum()
    / (price * (1 + y) ** 2)
)

def exact_price(new_yield):
    return (cash_flow / (1 + new_yield) ** t).sum()

for new_yield in (0.05, 0.105):
    new_price = exact_price(new_yield)
    dy = new_yield - y
    exact_change = (new_price - price) / price
    duration_change = -modified_duration * dy
    duration_convexity_change = (
        duration_change + 0.5 * convexity * dy ** 2
    )
    print(new_yield, new_price, exact_change,
          duration_change, duration_convexity_change)
```

#pagebreak()
= 实验报告二：A 股组合历史模拟 VaR

== 实验目的与方法

本实验使用三只真实 A 股的历史不复权收盘价，以 501 个共同交易日构造 500 个一日历史情景，估计持有期为 1 个交易日、置信度为 96% 的组合 VaR。历史模拟法不预设收益率服从正态分布，而是假定历史联合变动可以代表未来一天可能出现的市场情景。

组合在每个历史情景中保持初始投资金额不变。第 $s$ 个情景下股票 $i$ 的简单收益率、组合价值及损失分别为：

#align(center)[
  $ r_(i,s) = frac(P_(i,s+1), P_(i,s)) - 1, quad
    V_s = sum_(i=1)^3 V_(i,0)(1+r_(i,s)), quad
    L_s = V_0 - V_s $
  #h(6mm) (5)
]

500 个损失按从大到小排序。96% 置信度对应 4% 尾部，$500 times 4\% = 20$，因此采用第 20 个最坏损失作为 VaR，不使用分位数插值。

== 数据与组合构成

#table(
  columns: (1.3fr, 1.1fr, 1fr, 1fr),
  fill: (x, y) => if y == 0 { navy } else if calc.odd(y) { pale } else { white },
  align: (left, center, right, right),
  table.header(
    [#text(fill: white, weight: "bold")[股票]],
    [#text(fill: white, weight: "bold")[代码]],
    [#text(fill: white, weight: "bold")[初始价值/万元]],
    [#text(fill: white, weight: "bold")[组合占比]],
  ),
  [平安银行], [000001.SZ], [202], [16.7635%],
  [贵州茅台], [600519.SH], [302], [25.0622%],
  [宁德时代], [300750.SZ], [701], [58.1743%],
  [*合计*], [—], [*1205*], [*100.0000%*],
)
#caption([表], [5], [股票组合构成])

#let sample-start = metric(var-summary, "sample_start")
#let sample-end = metric(var-summary, "sample_end")
#let var-value = metric(var-summary, "var_wan")
#let max-loss = metric(var-summary, "max_loss_wan")
#let min-loss = metric(var-summary, "min_loss_wan")
#let mean-loss = metric(var-summary, "mean_loss_wan")
#let data-source = metric(generation-meta, "data_source")

固定数据截止日为 2026-06-19。该日为非交易日，最后一个共同交易日为 #sample-end；取最后 501 个共同有效收盘价后，样本区间为 #sample-start 至 #sample-end。原计划首选 BaoStock，但执行时其数据端口持续返回网络接收错误，东方财富批量接口亦不稳定，因此实际数据来自 #link("https://web.ifzq.gtimg.cn/")[腾讯证券公开 K 线接口]，采用 `day` 字段中的不复权收盘价。原始 CSV 已随报告保留，后续计算和渲染均可离线复现。

#note(
  [数据完整性检查],
  [三只股票按日期内连接后恰好选取 501 个共同交易日；日期无重复，收盘价无缺失且均为正数；由相邻日期得到 500 个同步历史情景。],
  color: green,
)

== 场景构造与 VaR 结果

每个情景对三只股票使用同一对相邻交易日，因而保留股票收益率之间的历史相关关系。组合价值按 202、302、701 万元的固定初始头寸重新估值，损失定义为 1205 万元减去情景组合价值。

#table(
  columns: (1.7fr, 1fr, 1.7fr, 1fr),
  fill: (x, y) => if y == 0 { navy } else if calc.odd(y) { pale } else { white },
  align: (left, right, left, right),
  table.header(
    [#text(fill: white, weight: "bold")[指标]],
    [#text(fill: white, weight: "bold")[结果]],
    [#text(fill: white, weight: "bold")[指标]],
    [#text(fill: white, weight: "bold")[结果]],
  ),
  [收盘价观测数], [501], [历史情景数], [500],
  [置信度], [96%], [尾部顺序], [第 20 个最坏损失],
  [最大损失], [#fmt(max-loss) 万元], [最大盈利], [#fmt(-float(min-loss)) 万元],
  [平均损失], [#fmt(mean-loss) 万元], [96% VaR], [#fmt(var-value) 万元],
)
#caption([表], [6], [历史模拟 VaR 汇总])

#note(
  [核心结果],
  [组合的一日 96% VaR 为 #fmt(var-value, digits: 4) 万元，约占组合初始价值的 #fmt(float(var-value) / 1205 * 100, digits: 4)% 。其含义是：在历史模拟假设下，有 96% 的把握下一交易日损失不超过该数值；仍有约 4% 的历史情景损失更大。],
  color: red,
)

=== 最坏的 20 个历史情景

#table(
  columns: (0.45fr, 1.2fr, 0.9fr, 0.9fr, 0.9fr, 1.1fr, 0.9fr),
  fill: (x, y) => if y == 0 { navy } else if calc.odd(y) { pale } else { white },
  align: (center, center, right, right, right, right, right),
  inset: (x: 3pt, y: 3pt),
  table.header(
    [#text(fill: white, weight: "bold")[排名]],
    [#text(fill: white, weight: "bold")[情景终止日]],
    [#text(fill: white, weight: "bold")[平安银行]],
    [#text(fill: white, weight: "bold")[贵州茅台]],
    [#text(fill: white, weight: "bold")[宁德时代]],
    [#text(fill: white, weight: "bold")[组合价值]],
    [#text(fill: white, weight: "bold")[损失]],
  ),
  ..var-scenarios.slice(0, 20).map(row => (
    row.at(0),
    row.at(2),
    pct(row.at(3), digits: 2),
    pct(row.at(4), digits: 2),
    pct(row.at(5), digits: 2),
    fmt(row.at(6), digits: 2),
    fmt(row.at(7), digits: 2),
  )).flatten(),
)
#caption([表], [7], [损失最大的 20 个历史情景（金额单位：万元）])

第 20 个情景的损失为 #fmt(var-value, digits: 4) 万元，即本实验采用的 VaR。最坏情景发生在 2024-10-09，三只股票同步下跌，组合损失达到 #fmt(max-loss, digits: 4) 万元。组合中宁德时代权重为 58.1743%，因此其较大幅度的日收益变化对组合尾部损失影响最显著。

== 损失分布直方图

#figure(
  image("report_assets/var_loss_histogram.svg", width: 94%),
  caption: [500 个历史情景下的组合损失分布及 96% VaR],
)

损失分布以 0 附近为中心，但左右尾部并不对称，最坏损失的绝对值略大于样本中的最大盈利。直方图中的红色虚线标示第 20 个最坏损失。历史模拟法直接保留了样本中的偏度、厚尾和股票间同步波动，无需假设正态分布；相应地，结果也依赖所选 501 个交易日能否代表未来市场状态。

== 实验二核心代码

```python
import math
from functools import reduce
from pathlib import Path
import numpy as np
import pandas as pd

data_dir = Path("report_data")
stocks = [
    ("000001.SZ", "000001_SZ_raw.csv", 202.0),
    ("600519.SH", "600519_SH_raw.csv", 302.0),
    ("300750.SZ", "300750_SZ_raw.csv", 701.0),
]

frames = []
for code, filename, _ in stocks:
    frame = pd.read_csv(data_dir / filename)
    frame["date"] = pd.to_datetime(frame["date"])
    frame["close"] = pd.to_numeric(frame["close"])
    frame = frame.loc[
        (frame["date"] <= "2026-06-19")
        & (frame["tradeStatus"] == 1)
        & (frame["close"] > 0),
        ["date", "close"],
    ].rename(columns={"close": code})
    frames.append(frame)

common = reduce(lambda left, right: left.merge(right, on="date"), frames)
common = common.sort_values("date").tail(501).reset_index(drop=True)
assert len(common) == 501
assert not common.isna().any().any()

returns = common[[item[0] for item in stocks]].pct_change().iloc[1:]
initial_values = np.array([item[2] for item in stocks])
portfolio_value = ((1 + returns) * initial_values).sum(axis=1)
loss = initial_values.sum() - portfolio_value

scenarios = pd.DataFrame({
    "scenario_start": common["date"].iloc[:-1].to_numpy(),
    "scenario_end": common["date"].iloc[1:].to_numpy(),
    "portfolio_value_wan": portfolio_value.to_numpy(),
    "loss_wan": loss.to_numpy(),
})
scenarios = scenarios.sort_values("loss_wan", ascending=False)
scenarios = scenarios.reset_index(drop=True)
scenarios.insert(0, "rank", np.arange(1, 501))

tail_rank = int(round((1 - 0.96) * 500))  # 第20个最坏损失
var_96 = scenarios.loc[tail_rank - 1, "loss_wan"]
assert tail_rank == 20
assert scenarios["loss_wan"].is_monotonic_decreasing
print(f"96% VaR = {var_96:.6f} 万元")
```

== 实验二结论

基于 2024-05-27 至 2026-06-18 的 501 个共同交易日，本组合产生 500 个同步一日情景。按课程指定的离散排序法，第 20 个最坏损失为 #fmt(var-value, digits: 4) 万元，因此一日 96% VaR 为 #fmt(var-value, digits: 4) 万元。该结果能够反映样本期内三只股票的真实联合波动，但不代表损失上限；极端市场变化、样本外事件及流动性冲击仍需通过压力测试等方法补充评估。

#pagebreak()
#set page(
  width: 297mm,
  height: 210mm,
  margin: (top: 18mm, bottom: 18mm, left: 18mm, right: 18mm),
)
#set text(size: 7.4pt)
#set par(first-line-indent: 0em, leading: 0.5em)

= 附录 A：全部 500 个排序场景

下表按组合损失从大到小列出全部历史情景。收益率以百分比表示，组合价值与损失单位均为万元；负损失表示组合在该情景下盈利。

#table(
  columns: (10mm, 25mm, 25mm, 24mm, 24mm, 24mm, 29mm, 25mm),
  fill: (x, y) => if y == 0 { navy } else if calc.odd(y) { pale } else { white },
  align: (center, center, center, right, right, right, right, right),
  inset: (x: 2.6pt, y: 2.1pt),
  table.header(
    [#text(fill: white, weight: "bold")[排名]],
    [#text(fill: white, weight: "bold")[起始日]],
    [#text(fill: white, weight: "bold")[终止日]],
    [#text(fill: white, weight: "bold")[平安银行]],
    [#text(fill: white, weight: "bold")[贵州茅台]],
    [#text(fill: white, weight: "bold")[宁德时代]],
    [#text(fill: white, weight: "bold")[组合价值]],
    [#text(fill: white, weight: "bold")[损失]],
  ),
  ..var-scenarios.map(row => (
    row.at(0),
    row.at(1),
    row.at(2),
    pct(row.at(3), digits: 3),
    pct(row.at(4), digits: 3),
    pct(row.at(5), digits: 3),
    fmt(row.at(6), digits: 4),
    fmt(row.at(7), digits: 4),
  )).flatten(),
)

#pagebreak()
= 附录 B：完整生成与校验程序

以下为实际生成本文全部 CSV、计算结果和 SVG 图形的完整 Python 程序。为保证代码可读性，每页最多排 48 行；脚本可使用 `--offline` 从已保存的原始 CSV 完整复算。

#let code-lines = read("scripts/generate_report_assets.py").split("\n")
#let first-stop = calc.min(44, code-lines.len())
#raw(code-lines.slice(0, first-stop).join("\n"), lang: "python", block: true)
#if first-stop < code-lines.len() { pagebreak() }
#let starts = range(first-stop, code-lines.len(), step: 48)
#for start in starts {
  let stop = calc.min(start + 48, code-lines.len())
  raw(code-lines.slice(start, stop).join("\n"), lang: "python", block: true)
  if stop < code-lines.len() { pagebreak() }
}
