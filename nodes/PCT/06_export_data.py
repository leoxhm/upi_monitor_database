from pathlib import Path

import pandas as pd


OVERVIEW_TABLES = {
    "北极星": "pct_global_overall",
    "14日活跃机构动态": "pct_global_active_ins_count",
    "日均活跃机构数": "pct_global_active_ins_distribution",
    "14日不活跃机构数": "pct_global_inactive_ins_count",
    "14日不活跃机构各大区分布": "pct_global_inactive_ins_distribution",
    "14日异动机构动态": "pct_global_abnormal_ins",
    "每周异动机构分布": "pct_global_abnormal_ins_distribution",
    "14日承兑笔数动态": "pct_global_trans_cnt",
    "每周承兑笔数趋势": "pct_global_trans_cnt_trend",
    "14日承兑金额动态": "pct_global_trans_amt",
    "每周承兑金额趋势": "pct_global_trans_amt_trend",
    "14日南北汇款承兑情况": "pct_north_south_daily_trans",
    "14日南南汇款承兑情况": "pct_south_south_daily_trans",
    "14日本地转账承兑情况": "pct_local_transfer_daily_trans",
    "14日文件及实时退税承兑情况": "pct_tax_refund_daily_trans",
}


def run(conn, params):
    output_dir = Path(__file__).resolve().parents[2] / params.get("export_dir", "reports")
    output_dir.mkdir(parents=True, exist_ok=True)
    output_path = output_dir / "PCT-全球.xlsx"

    with pd.ExcelWriter(output_path, engine="openpyxl") as writer:
        overview = "监测总览"
        start_col = 0
        for title, table in OVERVIEW_TABLES.items():
            df = pd.read_sql_query(f'SELECT * FROM "{table}"', conn)
            df.to_excel(
                writer, sheet_name=overview, startrow=1, startcol=start_col, index=False
            )
            writer.sheets[overview].cell(row=1, column=start_col + 1, value=title)
            start_col += len(df.columns)

        details = pd.read_sql_query('SELECT * FROM "pct_global_trans_details"', conn)
        details.to_excel(writer, sheet_name="每周机构交易情况", index=False)

    print(f"已导出：{output_path}")
