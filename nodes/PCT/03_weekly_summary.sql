-- 重跑时重建本期结果，先清理引用本期汇总的告警。
DELETE FROM pct_weekly_alert_data WHERE week_dt = :week_dt;
DELETE FROM pct_weekly_monitor_data WHERE week_dt = :week_dt;

WITH period_data AS (
    SELECT *,
        CASE
            WHEN trans_dt >= date(:week_dt, '-7 days') AND trans_dt < :week_dt
                THEN 'current_week'
            WHEN trans_dt >= date(:week_dt, '-14 days')
             AND trans_dt < date(:week_dt, '-7 days')
                THEN 'prev_week'
            WHEN trans_dt >= :prev_year_week_start
             AND trans_dt < date(:prev_year_week_start, '+7 days')
                THEN 'prev_year_week'
        END AS period
    FROM pct_weekly_raw_data
),
weekly_summary AS (
    SELECT
        COALESCE(remittance_mode, '') AS remittance_mode,
        COALESCE(acquirer_branch, '') AS acquirer_branch,
        COALESCE(acquirer_member_name, '') AS acquirer_member_name,
        COALESCE(forwarding_code, '') AS forwarding_code,
        COALESCE(SUM(CASE WHEN period = 'current_week' THEN trans_cnt END), 0)
            AS current_week_total_count,
        COALESCE(SUM(CASE WHEN period = 'current_week' THEN accepted_trans_cnt END), 0)
            AS current_week_txn_count,
        COALESCE(SUM(CASE WHEN period = 'prev_week' THEN accepted_trans_cnt END), 0)
            AS prev_week_txn_count,
        COALESCE(SUM(CASE WHEN period = 'prev_year_week' THEN accepted_trans_cnt END), 0)
            AS prev_year_same_week_txn_count,
        COALESCE(SUM(CASE WHEN period = 'current_week' THEN accepted_trans_amount END), 0)
            AS current_week_txn_amount,
        COALESCE(SUM(CASE WHEN period = 'prev_week' THEN accepted_trans_amount END), 0)
            AS prev_week_txn_amount,
        COALESCE(SUM(CASE WHEN period = 'prev_year_week' THEN accepted_trans_amount END), 0)
            AS prev_year_same_week_txn_amount
    FROM period_data
    WHERE period IS NOT NULL
    GROUP BY 1, 2, 3, 4
    HAVING COUNT(CASE WHEN period = 'current_week' THEN 1 END) > 0
)
INSERT INTO pct_weekly_monitor_data (
    week_dt, remittance_mode, acquirer_branch, acquirer_member_name, forwarding_code,
    current_week_trans_status, prev_week_trans_status,
    current_week_txn_count, prev_week_txn_count, prev_year_same_week_txn_count,
    txn_count_yoy, txn_count_wow, accepted_trans_cnt_rate,
    current_week_txn_amount, prev_week_txn_amount, prev_year_same_week_txn_amount,
    txn_amount_yoy, txn_amount_wow
)
SELECT
    :week_dt, remittance_mode, acquirer_branch, acquirer_member_name, forwarding_code,
    CASE WHEN current_week_txn_count > 0 THEN '有交易' ELSE '无交易' END,
    CASE WHEN prev_week_txn_count > 0 THEN '有交易' ELSE '无交易' END,
    current_week_txn_count, prev_week_txn_count, prev_year_same_week_txn_count,
    1.0 * (current_week_txn_count - prev_year_same_week_txn_count)
        / NULLIF(prev_year_same_week_txn_count, 0),
    1.0 * (current_week_txn_count - prev_week_txn_count) / NULLIF(prev_week_txn_count, 0),
    1.0 * current_week_txn_count / NULLIF(current_week_total_count, 0),
    current_week_txn_amount, prev_week_txn_amount, prev_year_same_week_txn_amount,
    (current_week_txn_amount - prev_year_same_week_txn_amount)
        / NULLIF(prev_year_same_week_txn_amount, 0),
    (current_week_txn_amount - prev_week_txn_amount) / NULLIF(prev_week_txn_amount, 0)
FROM weekly_summary;
