from datetime import date, timedelta
from pathlib import Path
import re

import pandas as pd
from openpyxl import load_workbook


def read_acquirer_weekly(file_path, year):
    workbook = load_workbook(file_path, data_only=True)
    try:
        sheet = workbook.worksheets[0]
        entity_headers = (
            "收单分公司", "收单市场", "收单机构名称", "收单机构代码",
        )
        date_columns = []
        first_row_headers = tuple(cell.value for cell in sheet[1][:4])
        flat_header = (
            first_row_headers == entity_headers
            and re.fullmatch(r"\d{3,4}承兑笔数", str(sheet.cell(1, 5).value)) is not None
        )
        merged_header_row = next(
            (row for row in (1, 3, 6)
             if tuple(cell.value for cell in sheet[row][:4]) == entity_headers),
            None,
        )
        if flat_header:
            first_data_row = 2
            for col in range(5, sheet.max_column, 2):
                header = str(sheet.cell(1, col).value)
                match = re.fullmatch(r"(\d{1,2})(\d{2})承兑笔数", header)
                if match is None:
                    if "无承兑天数" in header:
                        break
                    raise ValueError(f"无法识别日期表头：{header}")
                month, day = map(int, match.groups())
                amount_header = f"{''.join(match.groups())}承兑人民币金额"
                if sheet.cell(1, col + 1).value != amount_header:
                    raise ValueError(f"{header} 缺少对应金额列")
                date_columns.append((date(year, month, day).isoformat(), None, col - 1, col))
        elif merged_header_row is not None:
            first_data_row = merged_header_row + 3
            groups = {}
            month = day = None
            for col in range(5, sheet.max_column + 1):
                month = sheet.cell(merged_header_row, col).value or month
                day = sheet.cell(merged_header_row + 1, col).value or day
                label = str(sheet.cell(merged_header_row + 2, col).value or "").strip()
                if label in {"交易笔数", "承兑笔数", "承兑人民币金额", "承兑金额"}:
                    trans_dt = date(year, int(month), int(day)).isoformat()
                    columns = groups.setdefault(trans_dt, {})
                    if label in columns:
                        raise ValueError(f"{trans_dt} 有重复表头：{label}")
                    columns[label] = col - 1

            for trans_dt, columns in groups.items():
                count = columns.get("承兑笔数")
                total = columns.get("交易笔数")
                amounts = [columns[label] for label in ("承兑人民币金额", "承兑金额")
                           if label in columns]
                if count is None:
                    # 旧文件只有一列笔数，虽叫交易笔数，实际口径是承兑笔数。
                    count, total = total, None
                if count is None or len(amounts) != 1:
                    raise ValueError(f"{trans_dt} 缺少明确的承兑笔数或金额列")
                date_columns.append((trans_dt, total, count, amounts[0]))
        else:
            raise ValueError("找不到收单机构的四列表头，请检查输入文件")
        if not date_columns:
            raise ValueError("收单文件里没有找到交易日期列")

        records = []
        for row in sheet.iter_rows(min_row=first_data_row, values_only=True):
            branch, market, name, code = row[:4]
            if code is None or not str(code).strip():
                continue

            for trans_dt, total_col, count_col, amount_col in date_columns:
                records.append({
                    "acquirer_branch": branch,
                    "acquirer_market": market,
                    "acquirer_name": name,
                    "acquirer_code": str(code).strip(),
                    "trans_dt": trans_dt,
                    "trans_cnt": row[total_col] if total_col is not None else None,
                    "accepted_trans_cnt": row[count_col],
                    "accepted_trans_amount": row[amount_col],
                })

        return pd.DataFrame.from_records(records)
    finally:
        workbook.close()


def run(conn, params):
    file_path = Path(__file__).resolve().parent / params["input_file"]
    df = read_acquirer_weekly(file_path, params["input_year"])
    if df.empty:
        if params.get("overwrite_current_week") is True:
            raise ValueError("输入文件没有明细，停止覆盖")
        return 0

    columns = [
        "acquirer_branch", "acquirer_market", "acquirer_name", "acquirer_code",
        "trans_dt", "trans_cnt", "accepted_trans_cnt", "accepted_trans_amount",
    ]

    # 保留真实的 0，把 Excel 空白写成 SQLite NULL。
    rows = df[columns].copy()
    for column in ("trans_cnt", "accepted_trans_cnt"):
        rows[column] = rows[column].astype("Int64")
    rows = rows.astype(object).where(rows.notna(), None)

    dates = rows["trans_dt"].unique().tolist()
    placeholders = ", ".join("?" for _ in dates)

    existing_dates = {
        row[0]
        for row in conn.execute(
            f"""
            SELECT DISTINCT trans_dt
            FROM acquirer_weekly_raw_data
            WHERE trans_dt IN ({placeholders})
            """,
            dates,
        )
    }
    replace_dates = set()
    if params.get("overwrite_current_week") is True:
        week_dt = date.fromisoformat(params["week_dt"])
        replace_dates = {
            (week_dt - timedelta(days=offset)).isoformat()
            for offset in range(1, 8)
        }
        dates_with_totals = set(rows.loc[rows["trans_cnt"].notna(), "trans_dt"])
        if not replace_dates <= dates_with_totals:
            missing = ", ".join(sorted(replace_dates - dates_with_totals))
            raise ValueError(f"本周缺少交易总笔数：{missing}，停止覆盖")
        conn.executemany(
            "DELETE FROM acquirer_weekly_raw_data WHERE trans_dt = ?",
            [(day,) for day in sorted(replace_dates)],
        )

    kept_dates = existing_dates - replace_dates
    # 补回旧版本排除的俄罗斯明细，已存在的日期分片仍跳过。
    russian_dates = {
        row[0] for row in conn.execute(
            "SELECT DISTINCT trans_dt FROM acquirer_weekly_raw_data WHERE acquirer_branch = ?",
            ("俄罗斯",),
        )
    }
    restore_russian = rows["acquirer_branch"].eq("俄罗斯") & ~rows["trans_dt"].isin(russian_dates)
    rows = rows.loc[~rows["trans_dt"].isin(kept_dates) | restore_russian]
    if kept_dates:
        print(f"跳过 {len(kept_dates)} 个已入库日期")

    conn.executemany(
        """
        INSERT INTO acquirer_weekly_raw_data (
            acquirer_branch, acquirer_market, acquirer_name, acquirer_code,
            trans_dt, trans_cnt, accepted_trans_cnt, accepted_trans_amount
        )
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        """,
        rows.itertuples(index=False, name=None),
    )

    return len(rows)

