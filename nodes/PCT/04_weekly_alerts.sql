DELETE FROM pct_weekly_alert_data WHERE week_dt = :week_dt;

WITH thresholds (remittance_mode, amount_threshold, rate_threshold) AS (
    VALUES
        ('南北汇款', 5000000, 0.995),
        ('南南汇款', 1000000, 0.75),
        ('实时退税', 1000000, NULL),
        ('文件退税', 500000, NULL),
        ('本地转账', 500000, 0.75)
),
alerts AS (
    SELECT
        m.week_dt, m.remittance_mode, m.acquirer_branch,
        m.acquirer_member_name, m.forwarding_code,
        CASE
            WHEN m.current_week_txn_amount > t.amount_threshold
             AND m.txn_amount_wow < -0.35 THEN '红灯'
            WHEN m.current_week_txn_amount > t.amount_threshold
             AND m.txn_amount_wow < -0.20 THEN '黄灯'
            ELSE '正常'
        END AS accepted_trans_amount_alert,
        CASE
            WHEN m.accepted_trans_cnt_rate > 0
             AND m.accepted_trans_cnt_rate < t.rate_threshold THEN '红灯'
            ELSE '正常'
        END AS accepted_trans_cnt_rate_alert,
        CASE
            WHEN m.prev_week_trans_status = '无交易'
             AND m.current_week_trans_status = '无交易' THEN '红灯'
            ELSE '正常'
        END AS inactive_txn_alert,
        CASE
            WHEN m.prev_week_trans_status = '有交易'
             AND m.current_week_trans_status = '无交易'
             AND m.prev_week_txn_count > 50 THEN '红灯'
            ELSE '正常'
        END AS txn_drop_alert
    FROM pct_weekly_monitor_data AS m
    LEFT JOIN thresholds AS t ON m.remittance_mode = t.remittance_mode
    WHERE m.week_dt = :week_dt
)
INSERT INTO pct_weekly_alert_data (
    week_dt, remittance_mode, acquirer_branch, acquirer_member_name, forwarding_code,
    accepted_trans_amount_alert, accepted_trans_cnt_rate_alert,
    inactive_txn_alert, txn_drop_alert, overall_alert
)
SELECT
    week_dt, remittance_mode, acquirer_branch, acquirer_member_name, forwarding_code,
    accepted_trans_amount_alert, accepted_trans_cnt_rate_alert,
    inactive_txn_alert, txn_drop_alert,
    CASE
        WHEN '红灯' IN (
            accepted_trans_amount_alert, accepted_trans_cnt_rate_alert,
            inactive_txn_alert, txn_drop_alert
        ) THEN '红灯'
        WHEN '黄灯' IN (
            accepted_trans_amount_alert, accepted_trans_cnt_rate_alert, inactive_txn_alert
        ) THEN '黄灯'
        ELSE '正常'
    END
FROM alerts;
