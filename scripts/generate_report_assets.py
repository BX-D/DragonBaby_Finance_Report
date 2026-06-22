#!/usr/bin/env python3
"""Generate all data tables and vector figures for the Typst reports.

The script is deliberately deterministic after the raw BaoStock CSV files have
been downloaded. Re-run with ``--offline`` to rebuild every derived artifact
without network access.
"""

from __future__ import annotations

import argparse
import json
import math
import subprocess
from dataclasses import dataclass
from pathlib import Path
from urllib.parse import urlencode
from urllib.request import Request, urlopen

import matplotlib as mpl
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd


ROOT = Path(__file__).resolve().parents[1]
DATA_DIR = ROOT / "report_data"
ASSET_DIR = ROOT / "report_assets"
DEFAULT_END_DATE = "2026-06-19"
DOWNLOAD_START_DATE = "2023-01-01"
SAMPLE_SIZE = 501
SCENARIO_COUNT = SAMPLE_SIZE - 1
CONFIDENCE_LEVEL = 0.96
TAIL_RANK = int(round((1.0 - CONFIDENCE_LEVEL) * SCENARIO_COUNT))


@dataclass(frozen=True)
class Stock:
    code: str
    report_code: str
    name: str
    initial_value_wan: float
    return_column: str

    @property
    def raw_path(self) -> Path:
        filename = self.report_code.replace(".", "_") + "_raw.csv"
        return DATA_DIR / filename

    @property
    def close_column(self) -> str:
        return self.report_code + "_close"


STOCKS = (
    Stock("sz.000001", "000001.SZ", "平安银行", 202.0, "return_000001_SZ"),
    Stock("sh.600519", "600519.SH", "贵州茅台", 302.0, "return_600519_SH"),
    Stock("sz.300750", "300750.SZ", "宁德时代", 701.0, "return_300750_SZ"),
)


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--offline",
        action="store_true",
        help="reuse saved raw CSV files and do not contact BaoStock",
    )
    parser.add_argument(
        "--end-date",
        default=DEFAULT_END_DATE,
        help="inclusive sample cutoff date (YYYY-MM-DD)",
    )
    parser.add_argument(
        "--source",
        choices=("auto", "baostock", "eastmoney", "tencent"),
        default="auto",
        help="online data source; auto tries BaoStock, Eastmoney, then Tencent",
    )
    return parser.parse_args()


def configure_matplotlib() -> None:
    mpl.rcParams.update(
        {
            "font.family": "sans-serif",
            "font.sans-serif": [
                "Songti SC",
                "STSong",
                "PingFang SC",
                "DejaVu Sans",
            ],
            "axes.unicode_minus": False,
            "svg.fonttype": "none",
            "figure.dpi": 160,
            "savefig.bbox": "tight",
        }
    )


def download_from_baostock(end_date: str) -> str:
    try:
        import baostock as bs
    except ImportError as exc:
        raise RuntimeError(
            "BaoStock is required for online mode; install requirements.txt"
        ) from exc

    login = bs.login()
    if login.error_code != "0":
        raise RuntimeError(
            f"BaoStock login failed: {login.error_code} {login.error_msg}"
        )

    try:
        for stock in STOCKS:
            result = bs.query_history_k_data_plus(
                stock.code,
                "date,code,close,tradeStatus",
                start_date=DOWNLOAD_START_DATE,
                end_date=end_date,
                frequency="d",
                adjustflag="3",
            )
            if result.error_code != "0":
                raise RuntimeError(
                    f"BaoStock query failed for {stock.code}: "
                    f"{result.error_code} {result.error_msg}"
                )

            rows: list[list[str]] = []
            while result.next():
                rows.append(result.get_row_data())
            frame = pd.DataFrame(rows, columns=result.fields)
            if frame.empty:
                raise RuntimeError(f"BaoStock returned no data for {stock.code}")
            frame["data_source"] = "BaoStock"
            frame.to_csv(stock.raw_path, index=False, encoding="utf-8")
    finally:
        bs.logout()
    return "BaoStock"


def download_from_eastmoney(end_date: str) -> str:
    """Download unadjusted daily closes from Eastmoney's K-line endpoint."""
    endpoint = "https://push2his.eastmoney.com/api/qt/stock/kline/get"
    end_compact = end_date.replace("-", "")
    for stock in STOCKS:
        market = "1" if stock.code.startswith("sh.") else "0"
        numeric_code = stock.code.split(".", maxsplit=1)[1]
        params = {
            "secid": f"{market}.{numeric_code}",
            "klt": "101",
            "fqt": "0",
            "lmt": "1000",
            "end": end_compact,
            "iscca": "1",
            "fields1": "f1,f2,f3,f4,f5,f6,f7,f8",
            "fields2": "f51,f52,f53,f54,f55,f56,f57,f58,f59,f60,f61",
        }
        url = endpoint + "?" + urlencode(params)
        request = Request(
            url,
            headers={
                "User-Agent": "Mozilla/5.0 report-data-generator/1.0",
                "Referer": "https://quote.eastmoney.com/",
                "Connection": "close",
            },
        )
        try:
            with urlopen(request, timeout=30) as response:
                payload = json.load(response)
        except Exception as urllib_error:
            # Some network paths terminate Python's TLS connection while the
            # same public endpoint remains reachable through curl.
            completed = subprocess.run(
                [
                    "curl",
                    "--fail",
                    "--silent",
                    "--show-error",
                    "--max-time",
                    "30",
                    url,
                ],
                check=False,
                capture_output=True,
                text=True,
            )
            if completed.returncode != 0:
                raise RuntimeError(
                    f"Eastmoney download failed for {stock.report_code}; "
                    f"urllib={urllib_error}; curl={completed.stderr.strip()}"
                ) from urllib_error
            payload = json.loads(completed.stdout)
        data = payload.get("data")
        if payload.get("rc") != 0 or not data or not data.get("klines"):
            raise RuntimeError(
                f"Eastmoney returned no usable data for {stock.report_code}: "
                f"rc={payload.get('rc')}"
            )
        rows: list[dict[str, str | int]] = []
        for record in data["klines"]:
            fields = record.split(",")
            if len(fields) < 3:
                raise ValueError(
                    f"malformed Eastmoney K-line for {stock.report_code}: {record}"
                )
            if fields[0] < DOWNLOAD_START_DATE or fields[0] > end_date:
                continue
            rows.append(
                {
                    "date": fields[0],
                    "code": stock.code,
                    "close": fields[2],
                    "tradeStatus": 1,
                    "data_source": "Eastmoney",
                }
            )
        frame = pd.DataFrame(rows)
        if frame.empty:
            raise RuntimeError(
                f"Eastmoney returned no rows in range for {stock.report_code}"
            )
        frame.to_csv(stock.raw_path, index=False, encoding="utf-8")
    return "Eastmoney"


def download_from_tencent(end_date: str) -> str:
    """Download unadjusted daily closes from Tencent's K-line endpoint."""
    endpoint = "https://web.ifzq.gtimg.cn/appstock/app/kline/kline"
    for stock in STOCKS:
        symbol = stock.code.replace(".", "")
        url = endpoint + "?" + urlencode(
            {"param": f"{symbol},day,,,900"}
        )
        completed = subprocess.run(
            [
                "curl",
                "--fail",
                "--silent",
                "--show-error",
                "--max-time",
                "30",
                url,
            ],
            check=False,
            capture_output=True,
            text=True,
        )
        if completed.returncode != 0:
            raise RuntimeError(
                f"Tencent download failed for {stock.report_code}: "
                f"{completed.stderr.strip()}"
            )
        payload = json.loads(completed.stdout)
        security_data = payload.get("data", {}).get(symbol, {})
        records = security_data.get("day")
        if payload.get("code") != 0 or not records:
            raise RuntimeError(
                f"Tencent returned no usable data for {stock.report_code}: "
                f"code={payload.get('code')}"
            )
        rows: list[dict[str, str | int]] = []
        for fields in records:
            if len(fields) < 3:
                raise ValueError(
                    f"malformed Tencent K-line for {stock.report_code}: {fields}"
                )
            if fields[0] < DOWNLOAD_START_DATE or fields[0] > end_date:
                continue
            rows.append(
                {
                    "date": fields[0],
                    "code": stock.code,
                    "close": fields[2],
                    "tradeStatus": 1,
                    "data_source": "Tencent",
                }
            )
        frame = pd.DataFrame(rows)
        if frame.empty:
            raise RuntimeError(
                f"Tencent returned no rows in range for {stock.report_code}"
            )
        frame.to_csv(stock.raw_path, index=False, encoding="utf-8")
    return "Tencent"


def download_stock_data(end_date: str, source: str) -> str:
    if source == "baostock":
        return download_from_baostock(end_date)
    if source == "eastmoney":
        return download_from_eastmoney(end_date)
    if source == "tencent":
        return download_from_tencent(end_date)
    try:
        return download_from_baostock(end_date)
    except Exception as exc:
        print(f"BaoStock unavailable ({exc}); falling back to Eastmoney.")
    try:
        return download_from_eastmoney(end_date)
    except Exception as exc:
        print(f"Eastmoney unavailable ({exc}); falling back to Tencent.")
        return download_from_tencent(end_date)


def load_and_validate_raw(stock: Stock, end_date: str) -> pd.DataFrame:
    if not stock.raw_path.exists():
        raise FileNotFoundError(
            f"missing {stock.raw_path}; run without --offline first"
        )
    frame = pd.read_csv(stock.raw_path, dtype={"code": str})
    required = {"date", "code", "close", "tradeStatus"}
    missing = required.difference(frame.columns)
    if missing:
        raise ValueError(f"{stock.raw_path} lacks columns: {sorted(missing)}")

    frame["date"] = pd.to_datetime(frame["date"], errors="raise")
    frame["close"] = pd.to_numeric(frame["close"], errors="raise")
    frame["tradeStatus"] = pd.to_numeric(
        frame["tradeStatus"], errors="raise"
    ).astype(int)
    frame = frame.loc[
        (frame["date"] <= pd.Timestamp(end_date))
        & (frame["tradeStatus"] == 1)
        & (frame["close"] > 0),
        ["date", "close"],
    ].copy()
    frame = frame.sort_values("date")
    if frame["date"].duplicated().any():
        duplicates = frame.loc[frame["date"].duplicated(), "date"].tolist()
        raise ValueError(f"duplicate dates for {stock.report_code}: {duplicates}")
    if len(frame) < SAMPLE_SIZE:
        raise ValueError(
            f"{stock.report_code} has only {len(frame)} usable observations"
        )
    return frame.rename(columns={"close": stock.close_column})


def build_common_closes(end_date: str) -> pd.DataFrame:
    merged: pd.DataFrame | None = None
    for stock in STOCKS:
        current = load_and_validate_raw(stock, end_date)
        merged = current if merged is None else merged.merge(current, on="date")
    assert merged is not None
    merged = merged.sort_values("date").tail(SAMPLE_SIZE).reset_index(drop=True)

    close_columns = [stock.close_column for stock in STOCKS]
    if len(merged) != SAMPLE_SIZE:
        raise ValueError(
            f"only {len(merged)} common trading days; {SAMPLE_SIZE} required"
        )
    if merged["date"].duplicated().any():
        raise AssertionError("common sample contains duplicate dates")
    if merged[close_columns].isna().any().any():
        raise AssertionError("common sample contains missing closes")
    if not (merged[close_columns] > 0).all().all():
        raise AssertionError("common sample contains non-positive closes")

    export = merged.copy()
    export["date"] = export["date"].dt.strftime("%Y-%m-%d")
    export.to_csv(
        DATA_DIR / "common_closes_501.csv",
        index=False,
        encoding="utf-8",
        float_format="%.6f",
    )
    return merged


def bond_price(cash_flows: np.ndarray, yield_rate: float) -> float:
    periods = np.arange(1, len(cash_flows) + 1, dtype=float)
    return float(np.sum(cash_flows / (1.0 + yield_rate) ** periods))


def build_bond_outputs() -> dict[str, float]:
    face_value = 1000.0
    coupon_rate = 0.08
    maturity = 30
    yield_rate = 0.10
    coupon = face_value * coupon_rate
    periods = np.arange(1, maturity + 1, dtype=float)
    cash_flows = np.full(maturity, coupon, dtype=float)
    cash_flows[-1] += face_value
    discount_factors = 1.0 / (1.0 + yield_rate) ** periods
    present_values = cash_flows * discount_factors
    price = float(np.sum(present_values))
    weights = present_values / price
    macaulay_duration = float(np.sum(periods * weights))
    modified_duration = macaulay_duration / (1.0 + yield_rate)
    convexity = float(
        np.sum(periods * (periods + 1.0) * present_values)
        / (price * (1.0 + yield_rate) ** 2)
    )

    cash_flow_table = pd.DataFrame(
        {
            "period": periods.astype(int),
            "cash_flow_yuan": cash_flows,
            "discount_factor": discount_factors,
            "present_value_yuan": present_values,
            "weight": weights,
        }
    )
    cash_flow_table.to_csv(
        DATA_DIR / "bond_cashflows.csv",
        index=False,
        encoding="utf-8",
        float_format="%.10f",
    )

    scenario_rows: list[dict[str, float | str]] = []
    for label, new_yield in (
        ("收益率降至5%", 0.05),
        ("收益率升至10.5%", 0.105),
    ):
        new_price = bond_price(cash_flows, new_yield)
        delta_yield = new_yield - yield_rate
        exact_change = (new_price - price) / price
        duration_change = -modified_duration * delta_yield
        duration_convexity_change = (
            duration_change + 0.5 * convexity * delta_yield**2
        )
        scenario_rows.append(
            {
                "scenario": label,
                "new_yield": new_yield,
                "new_price_yuan": new_price,
                "exact_change_pct": exact_change * 100.0,
                "duration_change_pct": duration_change * 100.0,
                "duration_convexity_change_pct": (
                    duration_convexity_change * 100.0
                ),
            }
        )
    pd.DataFrame(scenario_rows).to_csv(
        DATA_DIR / "bond_rate_scenarios.csv",
        index=False,
        encoding="utf-8",
        float_format="%.10f",
    )

    summary = {
        "face_value": face_value,
        "coupon_rate": coupon_rate,
        "maturity": float(maturity),
        "yield_rate": yield_rate,
        "price": price,
        "weight_sum": float(np.sum(weights)),
        "macaulay_duration": macaulay_duration,
        "modified_duration": modified_duration,
        "convexity": convexity,
    }
    pd.DataFrame(
        [{"metric": key, "value": value} for key, value in summary.items()]
    ).to_csv(
        DATA_DIR / "bond_summary.csv",
        index=False,
        encoding="utf-8",
        float_format="%.10f",
    )

    assert len(cash_flow_table) == 30
    assert math.isclose(summary["weight_sum"], 1.0, abs_tol=1e-12)
    assert math.isclose(price, 811.4617106602329, rel_tol=0, abs_tol=1e-9)
    assert math.isclose(
        macaulay_duration,
        10.646880730487327,
        rel_tol=0,
        abs_tol=1e-9,
    )
    assert math.isclose(
        convexity,
        165.91377629828128,
        rel_tol=0,
        abs_tol=1e-9,
    )
    return summary


def build_bond_figure(summary: dict[str, float]) -> None:
    x_percentage_points = np.linspace(-0.60, 0.60, 241)
    delta_yield = x_percentage_points / 100.0
    duration = summary["modified_duration"]
    base_convexity = summary["convexity"]
    curves = (
        ("凸性 = 0", 0.0, "#4C78A8"),
        ("凸性 = C", base_convexity, "#F58518"),
        ("凸性 = 3C", 3.0 * base_convexity, "#54A24B"),
        ("凸性 = 5C", 5.0 * base_convexity, "#B279A2"),
    )

    fig, ax = plt.subplots(figsize=(8.8, 5.1))
    for label, convexity, color in curves:
        price_change_pct = (
            -duration * delta_yield + 0.5 * convexity * delta_yield**2
        ) * 100.0
        ax.plot(
            x_percentage_points,
            price_change_pct,
            label=label,
            linewidth=2.2,
            color=color,
        )
    ax.axhline(0, color="#6B7280", linewidth=0.8)
    ax.axvline(0, color="#6B7280", linewidth=0.8)
    ax.set_xlabel("到期收益率变动（百分点）")
    ax.set_ylabel("债券价格近似变动（%）")
    ax.set_title("固定修正久期下，不同凸性倍数的价格敏感性")
    ax.grid(alpha=0.25, linewidth=0.7)
    ax.legend(frameon=False, ncol=2)
    fig.tight_layout()
    fig.savefig(ASSET_DIR / "bond_sensitivity.svg")
    plt.close(fig)


def build_var_outputs(common: pd.DataFrame) -> tuple[pd.DataFrame, float]:
    close_columns = [stock.close_column for stock in STOCKS]
    returns = common[close_columns].pct_change().iloc[1:].reset_index(drop=True)
    scenario_start = common["date"].iloc[:-1].reset_index(drop=True)
    scenario_end = common["date"].iloc[1:].reset_index(drop=True)

    chronological = pd.DataFrame(
        {
            "scenario_start": scenario_start.dt.strftime("%Y-%m-%d"),
            "scenario_end": scenario_end.dt.strftime("%Y-%m-%d"),
        }
    )
    for stock, close_column in zip(STOCKS, close_columns, strict=True):
        chronological[stock.return_column] = returns[close_column]

    initial_total = sum(stock.initial_value_wan for stock in STOCKS)
    portfolio_value = np.zeros(SCENARIO_COUNT, dtype=float)
    for stock in STOCKS:
        portfolio_value += stock.initial_value_wan * (
            1.0 + chronological[stock.return_column].to_numpy()
        )
    chronological["portfolio_value_wan"] = portfolio_value
    chronological["loss_wan"] = initial_total - portfolio_value
    chronological.to_csv(
        DATA_DIR / "var_scenarios_chronological.csv",
        index=False,
        encoding="utf-8",
        float_format="%.10f",
    )

    sorted_scenarios = chronological.sort_values(
        ["loss_wan", "scenario_end"],
        ascending=[False, True],
        kind="mergesort",
    ).reset_index(drop=True)
    sorted_scenarios.insert(0, "rank", np.arange(1, SCENARIO_COUNT + 1))
    var_value = float(sorted_scenarios.loc[TAIL_RANK - 1, "loss_wan"])
    sorted_scenarios.to_csv(
        DATA_DIR / "var_scenarios_sorted.csv",
        index=False,
        encoding="utf-8",
        float_format="%.10f",
    )

    summary_rows: list[dict[str, str | float]] = [
        {"metric": "sample_start", "value": common["date"].iloc[0].strftime("%Y-%m-%d")},
        {"metric": "sample_end", "value": common["date"].iloc[-1].strftime("%Y-%m-%d")},
        {"metric": "close_observations", "value": float(len(common))},
        {"metric": "scenario_count", "value": float(len(chronological))},
        {"metric": "confidence_level", "value": CONFIDENCE_LEVEL},
        {"metric": "tail_rank", "value": float(TAIL_RANK)},
        {"metric": "initial_total_wan", "value": float(initial_total)},
        {"metric": "var_wan", "value": var_value},
        {"metric": "max_loss_wan", "value": float(sorted_scenarios["loss_wan"].max())},
        {"metric": "min_loss_wan", "value": float(sorted_scenarios["loss_wan"].min())},
        {"metric": "mean_loss_wan", "value": float(sorted_scenarios["loss_wan"].mean())},
    ]
    pd.DataFrame(summary_rows).to_csv(
        DATA_DIR / "var_summary.csv",
        index=False,
        encoding="utf-8",
    )

    assert len(common) == SAMPLE_SIZE
    assert len(chronological) == SCENARIO_COUNT
    assert math.isclose(initial_total, 1205.0, abs_tol=1e-12)
    assert chronological.isna().sum().sum() == 0
    assert sorted_scenarios["loss_wan"].is_monotonic_decreasing
    assert math.isclose(
        var_value,
        float(sorted_scenarios.iloc[TAIL_RANK - 1]["loss_wan"]),
        abs_tol=1e-12,
    )
    return sorted_scenarios, var_value


def build_var_figure(sorted_scenarios: pd.DataFrame, var_value: float) -> None:
    losses = sorted_scenarios["loss_wan"].to_numpy()
    fig, ax = plt.subplots(figsize=(8.8, 5.1))
    counts, bins, _ = ax.hist(
        losses,
        bins=22,
        color="#4C78A8",
        edgecolor="white",
        linewidth=0.7,
        alpha=0.9,
    )
    ax.axvline(
        var_value,
        color="#D62728",
        linestyle="--",
        linewidth=2.2,
        label=f"96% VaR = {var_value:.4f} 万元",
    )
    ax.text(
        var_value,
        max(counts) * 0.82,
        "  第20个最坏损失",
        color="#D62728",
        ha="left",
        va="center",
    )
    ax.set_xlabel("组合一日损失（万元；负值表示盈利）")
    ax.set_ylabel("历史情景数")
    ax.set_title("500 个历史情景下的组合损失分布")
    ax.grid(axis="y", alpha=0.25, linewidth=0.7)
    ax.legend(frameon=False)
    ax.set_xlim(min(bins[0], losses.min()), max(bins[-1], losses.max()))
    fig.tight_layout()
    fig.savefig(ASSET_DIR / "var_loss_histogram.svg")
    plt.close(fig)


def detect_raw_source() -> str:
    sources: set[str] = set()
    for stock in STOCKS:
        frame = pd.read_csv(stock.raw_path, nrows=1)
        if "data_source" in frame.columns and not frame.empty:
            sources.add(str(frame.loc[0, "data_source"]))
    return "+".join(sorted(sources)) if sources else "Unknown"


def write_generation_metadata(
    end_date: str,
    offline: bool,
    data_source: str,
) -> None:
    lines = [
        "key,value",
        f"data_source,{data_source}",
        f"adjustment,unadjusted",
        f"download_start_date,{DOWNLOAD_START_DATE}",
        f"fixed_end_date,{end_date}",
        f"generation_mode,{'offline' if offline else 'online'}",
    ]
    (DATA_DIR / "generation_metadata.csv").write_text(
        "\n".join(lines) + "\n",
        encoding="utf-8",
    )


def main() -> None:
    args = parse_args()
    DATA_DIR.mkdir(parents=True, exist_ok=True)
    ASSET_DIR.mkdir(parents=True, exist_ok=True)
    configure_matplotlib()

    if not args.offline:
        data_source = download_stock_data(args.end_date, args.source)
    else:
        data_source = detect_raw_source()
    common = build_common_closes(args.end_date)
    bond_summary = build_bond_outputs()
    build_bond_figure(bond_summary)
    sorted_scenarios, var_value = build_var_outputs(common)
    build_var_figure(sorted_scenarios, var_value)
    write_generation_metadata(args.end_date, args.offline, data_source)

    print(
        "Generated report artifacts: "
        f"source={data_source}, "
        f"sample={common['date'].iloc[0].date()}..{common['date'].iloc[-1].date()}, "
        f"scenarios={len(sorted_scenarios)}, "
        f"96% VaR={var_value:.6f} 万元"
    )


if __name__ == "__main__":
    main()
