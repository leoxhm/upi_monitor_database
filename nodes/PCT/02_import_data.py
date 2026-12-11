"""将 PCT 周报的日期列展开为 SQLite 日交易明细。"""

from datetime import date
from pathlib import Path

from openpyxl import load_workbook


def read_pct_weekly(file_path):
    workbook = load_workbook(file_path, read_only=True, data_only=True)
    try:
        rows = workbook["数据"].iter_rows(values_only=True)
        years, months, days, labels = [next(rows) for _ in range(4)]
        if labels[:4] != ("RemittanceMode", "收单分公司", "转发机构代码", "收单会员名称"):
            raise ValueError("PCT 工作表第 4 行的机构表头不符合预期")

        metrics = ("交易笔数", "承兑笔数", "承兑人民币金额")
        columns_by_date = {}
        for index, label in enumerate(labels[4:], 4):
            if label not in metrics:
                continue
            trans_dt = date(
                int(years[index]), int(months[index]), int(days[index])
            ).isoformat()
            columns = columns_by_date.setdefault(trans_dt, {})
            if label in columns:
                raise ValueError(f"{trans_dt} 有重复指标：{label}")
            columns[label] = index

        if not columns_by_date:
            raise ValueError("PCT 工作表没有日期指标列")

        date_columns = []
        for trans_dt, columns in columns_by_date.items():
            missing = set(metrics) - columns.keys()
            if missing:
                raise ValueError(f"{trans_dt} 缺少指标：{', '.join(sorted(missing))}")
            date_columns.append((trans_dt, *(columns[label] for label in metrics)))

        records = []
        for row in rows:
            mode, branch, code, member = row[:4]
            if code is None or not str(code).strip():
                continue
            for trans_dt, total_col, count_col, amount_col in date_columns:
                total, count, amount = (row[i] for i in (total_col, count_col, amount_col))
                records.append((
                    mode, branch, member, str(code).strip(), trans_dt,
                    int(total) if total not in (None, "") else None,
                    int(count) if count not in (None, "") else None,
                    float(amount) if amount not in (None, "") else None,
                ))
        if not records:
            raise ValueError("PCT 工作表没有机构明细")
        return records
    finally:
        workbook.close()


def run(conn, params):
    file_path = Path(__file__).resolve().parent / params["input_file"]
    records = read_pct_weekly(file_path)
    existing_dates = {
        trans_dt for (trans_dt,) in conn.execute(
            "SELECT DISTINCT trans_dt FROM pct_weekly_raw_data"
        )
    }
    new_records = [record for record in records if record[4] not in existing_dates]
    conn.executemany(
        """
        INSERT INTO pct_weekly_raw_data (
            remittance_mode, acquirer_branch, acquirer_member_name, forwarding_code,
            trans_dt, trans_cnt, accepted_trans_cnt, accepted_trans_amount
        )
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        """,
        new_records,
    )
    return len(new_records)
