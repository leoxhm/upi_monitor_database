from pathlib import Path

import pandas as pd


prefixes = {
    "issuer_global": "发卡侧-全球",
    "issuer_market": "发卡侧-大区",
    "acquirer_global": "收单侧-全球",
    "acquirer_market": "收单侧-大区",
}

sheet_tables = {
    "北极星": "{prefix}_overall",
    "14日活跃机构动态": "{prefix}_active_ins_count",
    "日均活跃机构数": "{prefix}_active_ins_distribution",
    "14日不活跃机构数": "{prefix}_inactive_ins_count",
    "14日不活跃机构各大区分布": "{prefix}_inactive_ins_distribution",
    "14日异动机构动态": "{prefix}_abnormal_ins",
    "每周异动机构分布": "{prefix}_abnormal_ins_distribution",
    "14日承兑笔数动态": "{prefix}_trans_cnt",
    "每周承兑笔数趋势": "{prefix}_trans_cnt_trend",
    "14日承兑金额动态": "{prefix}_trans_amt",
    "每周承兑金额趋势": "{prefix}_trans_amt_trend",
    "每周机构交易情况": "{prefix}_trans_details",
}


def run(conn, params):
    side = params["export_side"]
    if side not in ("issuer", "acquirer", "all"):
        raise ValueError(f"不支持的导出业务侧：{side}")

    output_dir = Path(__file__).resolve().parents[1] / params["export_dir"]
    output_dir.mkdir(parents=True, exist_ok=True)

    for prefix, file_name in prefixes.items():
        if side != "all" and not prefix.startswith(f"{side}_"):
            continue

        output_path = output_dir / f"{file_name}.xlsx"
        with pd.ExcelWriter(output_path, engine="openpyxl") as writer:
            market_report = prefix.endswith("_market")
            market_parts = []
            start_col = 0
            for title, table_template in sheet_tables.items():
                if market_report and title == "每周机构交易情况":
                    continue

                table_name = table_template.format(prefix=prefix)
                df = pd.read_sql_query(f'SELECT * FROM "{table_name}"', conn)

                if market_report:
                    market_parts.append(df.rename(columns={df.columns[0]: "大区"}))
                    continue

                if title == "每周机构交易情况":
                    df.to_excel(writer, sheet_name=title, index=False)
                    continue

                df.to_excel(
                    writer,
                    sheet_name="监测总览",
                    startrow=1,
                    startcol=start_col,
                    index=False,
                )
                writer.sheets["监测总览"].cell(
                    row=1, column=start_col + 1, value=title
                )
                start_col += len(df.columns) + 1

            if market_report:
                combined = pd.concat(market_parts, ignore_index=True)
                combined = combined.sort_values("大区", kind="stable")
                combined.to_excel(writer, sheet_name="监测总览", index=False)

        print(f"已导出：{output_path}")
