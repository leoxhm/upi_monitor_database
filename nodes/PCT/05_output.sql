-- 首页数据，金额单位为万元，承兑笔数单位为万笔。
DROP TABLE IF EXISTS pct_global_overall;
CREATE TABLE pct_global_overall AS
WITH alerts AS (
    SELECT
        COUNT(CASE WHEN inactive_txn_alert = '正常'
                            THEN NULLIF(TRIM(acquirer_member_name), '') END) AS active_count,
        COUNT(CASE WHEN inactive_txn_alert = '红灯'
                            THEN NULLIF(TRIM(acquirer_member_name), '') END) AS inactive_count,
        COUNT(CASE WHEN overall_alert = '红灯'
                            THEN NULLIF(TRIM(acquirer_member_name), '') END) AS abnormal_count
    FROM pct_weekly_alert_data
    WHERE week_dt = :week_dt
),
totals AS (
    SELECT
        COALESCE(SUM(current_week_txn_count), 0) AS txn_count,
        COALESCE(SUM(current_week_txn_amount), 0) AS txn_amount,
        COALESCE(SUM(CASE WHEN remittance_mode = '南北汇款' THEN current_week_txn_amount END), 0)
            AS north_south_amount,
        COALESCE(SUM(CASE WHEN remittance_mode = '南南汇款' THEN current_week_txn_amount END), 0)
            AS south_south_amount,
        COALESCE(SUM(CASE WHEN remittance_mode = '本地转账' THEN current_week_txn_amount END), 0)
            AS local_transfer_amount,
        COALESCE(SUM(CASE WHEN remittance_mode IN ('文件退税', '实时退税')
                   THEN current_week_txn_amount END), 0) AS tax_refund_amount
    FROM pct_weekly_monitor_data
    WHERE week_dt = :week_dt
)
SELECT '活跃机构数' AS indicator, active_count AS value FROM alerts
UNION ALL
SELECT '不活跃机构数', inactive_count FROM alerts
UNION ALL
SELECT '异动机构数', abnormal_count FROM alerts
UNION ALL
SELECT '承兑笔数', ROUND(txn_count / 10000.0, 0) FROM totals
UNION ALL
SELECT '承兑金额', ROUND(txn_amount / 10000.0, 0) FROM totals
UNION ALL
SELECT '南北汇款承兑金额', ROUND(north_south_amount / 10000.0, 0) FROM totals
UNION ALL
SELECT '南南汇款承兑金额', ROUND(south_south_amount / 10000.0, 0) FROM totals
UNION ALL
SELECT '本地转账承兑金额', ROUND(local_transfer_amount / 10000.0, 0) FROM totals
UNION ALL
SELECT '文件/实时退税承兑金额', ROUND(tax_refund_amount / 10000.0, 0) FROM totals;

-- 全球 14 日活动机构数
drop table if exists pct_global_active_ins_count;
create table pct_global_active_ins_count as
select
    trans_dt,
    COUNT(CASE WHEN accepted_trans_cnt > 0
                        THEN NULLIF(TRIM(acquirer_member_name), '') END) AS ins_count
from
pct_weekly_raw_data
where trans_dt between date(:week_dt, '-14 days') and date(:week_dt, '-1 day')
group by trans_dt;

--日均活动机构数,分布
drop table if exists pct_global_active_ins_distribution;
create table pct_global_active_ins_distribution as
with daily_counts as (
    select acquirer_branch, trans_dt,
           count(case when accepted_trans_cnt > 0 then NULLIF(TRIM(acquirer_member_name), '') end) as ins_count
    from pct_weekly_raw_data
    WHERE trans_dt between date(:week_dt, '-14 days') and date(:week_dt, '-1 day')
    group by acquirer_branch, trans_dt
)
select acquirer_branch, ROUND(AVG(ins_count), 0) as ins_count
from daily_counts
group by acquirer_branch;

--14日非活动机构数
drop table if exists pct_global_inactive_ins_count;
create table pct_global_inactive_ins_count as
select
    '当周' as week_type,
    count(NULLIF(TRIM(acquirer_member_name), '')) as ins_count
from
pct_weekly_alert_data
where inactive_txn_alert = '红灯' and week_dt = :week_dt
union all
select
    '上周' as week_type,
    count(NULLIF(TRIM(acquirer_member_name), '')) as ins_count
from
pct_weekly_alert_data
where inactive_txn_alert = '红灯' and week_dt = date(:week_dt, "-7 days")
;

--14日非活动机构各大区分布
drop table if exists pct_global_inactive_ins_distribution;
CREATE TABLE pct_global_inactive_ins_distribution AS
WITH weekly_counts AS (
    SELECT
        acquirer_branch,
        week_dt,
        COUNT(CASE WHEN inactive_txn_alert = '红灯'
                            THEN NULLIF(TRIM(acquirer_member_name), '') END) AS ins_count
    FROM pct_weekly_alert_data
    WHERE week_dt IN (:week_dt, date(:week_dt, '-7 days'))
    GROUP BY acquirer_branch, week_dt
),
branches AS (
    SELECT DISTINCT acquirer_branch FROM weekly_counts
)
SELECT b.acquirer_branch,
       COALESCE(cur.ins_count, 0) AS "当周",
       COALESCE(prev.ins_count, 0) AS "上周"
FROM branches b
LEFT JOIN weekly_counts cur
    ON cur.acquirer_branch IS b.acquirer_branch AND cur.week_dt = :week_dt
LEFT JOIN weekly_counts prev
    ON prev.acquirer_branch IS b.acquirer_branch AND prev.week_dt = date(:week_dt, '-7 days')
WHERE COALESCE(cur.ins_count, 0) > 0
   OR COALESCE(prev.ins_count, 0) > 0
ORDER BY b.acquirer_branch;

--14日异动机构动态
drop table if exists pct_global_abnormal_ins;
create table pct_global_abnormal_ins as
select
'当周' as week_type,
COUNT(CASE WHEN overall_alert = '黄灯' THEN NULLIF(TRIM(acquirer_member_name), '') END) AS yellow_alert,
COUNT(CASE WHEN overall_alert = '红灯' THEN NULLIF(TRIM(acquirer_member_name), '') END) AS red_alert
from
pct_weekly_alert_data
WHERE week_dt = :week_dt
union all
select
'上周' as week_type,
COUNT(CASE WHEN overall_alert = '黄灯' THEN NULLIF(TRIM(acquirer_member_name), '') END) AS yellow_alert,
COUNT(CASE WHEN overall_alert = '红灯' THEN NULLIF(TRIM(acquirer_member_name), '') END) AS red_alert
from
pct_weekly_alert_data
where week_dt = date(:week_dt, "-7 days")
;

--当周异动机构分布
drop table if exists pct_global_abnormal_ins_distribution;
create table pct_global_abnormal_ins_distribution as
select
acquirer_branch,
COUNT(CASE WHEN overall_alert = '黄灯' THEN NULLIF(TRIM(acquirer_member_name), '') END) AS yellow_alert,
COUNT(CASE WHEN overall_alert = '红灯' THEN NULLIF(TRIM(acquirer_member_name), '') END) AS red_alert
from
pct_weekly_alert_data
WHERE week_dt = :week_dt
group by acquirer_branch
HAVING yellow_alert > 0 OR red_alert > 0;

--14日承兑笔数动态
drop table if exists pct_global_trans_cnt;
create table pct_global_trans_cnt as
select
    trans_dt,
    COALESCE(SUM(accepted_trans_cnt), 0) AS trans_cnt
from
pct_weekly_raw_data
WHERE trans_dt between date(:week_dt, '-14 days') and date(:week_dt, '-1 day')
group by trans_dt;

--当周承兑笔数趋势
drop table if exists pct_global_trans_cnt_trend;
create table pct_global_trans_cnt_trend as
select
    acquirer_branch,
    ROUND(1.0 * (sum(current_week_txn_count) - sum(prev_week_txn_count)) / nullif(sum(prev_week_txn_count), 0), 2) as trans_cnt_wow,
    ROUND(1.0 * (sum(current_week_txn_count) - sum(prev_year_same_week_txn_count)) / nullif(sum(prev_year_same_week_txn_count), 0), 2) as trans_cnt_yoy
from
pct_weekly_monitor_data
WHERE week_dt = :week_dt
group by acquirer_branch;

--14日承兑金额动态
drop table if exists pct_global_trans_amt;
create table pct_global_trans_amt as
select
    trans_dt,
    ROUND(COALESCE(SUM(accepted_trans_amount), 0) / 10000.0, 2) AS trans_amt
from
pct_weekly_raw_data
WHERE trans_dt between date(:week_dt, '-14 days') and date(:week_dt, '-1 day')
group by trans_dt;

--当周承兑金额动态
drop table if exists pct_global_trans_amt_trend;
create table pct_global_trans_amt_trend as
select
    acquirer_branch,
    ROUND(1.0 * (sum(current_week_txn_amount) - sum(prev_week_txn_amount)) / nullif(sum(prev_week_txn_amount), 0), 2) as trans_amount_wow,
    ROUND(1.0 * (sum(current_week_txn_amount) - sum(prev_year_same_week_txn_amount)) / nullif(sum(prev_year_same_week_txn_amount), 0), 2) as trans_amount_yoy
from
pct_weekly_monitor_data
WHERE week_dt=:week_dt
group by acquirer_branch;

-- 14 日南北汇款承兑情况，金额为人民币万元，笔数为笔。
DROP TABLE IF EXISTS pct_north_south_daily_trans;
CREATE TABLE pct_north_south_daily_trans AS
SELECT
    trans_dt,
    ROUND(COALESCE(SUM(accepted_trans_amount), 0) / 10000.0, 2) AS accepted_trans_amt,
    COALESCE(SUM(accepted_trans_cnt), 0) AS accepted_trans_cnt
FROM pct_weekly_raw_data
WHERE trans_dt BETWEEN date(:week_dt, '-14 days') AND date(:week_dt, '-1 day')
  AND remittance_mode IN ('南北汇款')
GROUP BY trans_dt
ORDER BY trans_dt;

-- 14 日南南汇款承兑情况，金额为人民币万元，笔数为笔。
DROP TABLE IF EXISTS pct_south_south_daily_trans;
CREATE TABLE pct_south_south_daily_trans AS
SELECT
    trans_dt,
    ROUND(COALESCE(SUM(accepted_trans_amount), 0) / 10000.0, 2) AS accepted_trans_amt,
    COALESCE(SUM(accepted_trans_cnt), 0) AS accepted_trans_cnt
FROM pct_weekly_raw_data
WHERE trans_dt BETWEEN date(:week_dt, '-14 days') AND date(:week_dt, '-1 day')
  AND remittance_mode IN ('南南汇款')
GROUP BY trans_dt
ORDER BY trans_dt;

-- 14 日本地转账承兑情况，金额为人民币万元，笔数为笔。
DROP TABLE IF EXISTS pct_local_transfer_daily_trans;
CREATE TABLE pct_local_transfer_daily_trans AS
SELECT
    trans_dt,
    ROUND(COALESCE(SUM(accepted_trans_amount), 0) / 10000.0, 2) AS accepted_trans_amt,
    COALESCE(SUM(accepted_trans_cnt), 0) AS accepted_trans_cnt
FROM pct_weekly_raw_data
WHERE trans_dt BETWEEN date(:week_dt, '-14 days') AND date(:week_dt, '-1 day')
  AND remittance_mode IN ('本地转账')
GROUP BY trans_dt
ORDER BY trans_dt;

-- 14 日文件退税及实时退税承兑情况，金额为人民币万元，笔数为笔。
DROP TABLE IF EXISTS pct_tax_refund_daily_trans;
CREATE TABLE pct_tax_refund_daily_trans AS
SELECT
    trans_dt,
    ROUND(COALESCE(SUM(accepted_trans_amount), 0) / 10000.0, 2) AS accepted_trans_amt,
    COALESCE(SUM(accepted_trans_cnt), 0) AS accepted_trans_cnt
FROM pct_weekly_raw_data
WHERE trans_dt BETWEEN date(:week_dt, '-14 days') AND date(:week_dt, '-1 day')
  AND remittance_mode IN ('文件退税', '实时退税')
GROUP BY trans_dt
ORDER BY trans_dt;

-- 当周交易情况，沿用汇总表原值，金额单位为人民币元。
DROP TABLE IF EXISTS pct_global_trans_details;
CREATE TABLE pct_global_trans_details AS
SELECT
    m.acquirer_branch AS "收单分公司",
    m.acquirer_member_name AS "收单会员名称",
    m.remittance_mode AS "汇款模式",
    m.current_week_txn_count AS "当周笔数",
    m.txn_count_wow AS "笔数环比",
    m.txn_count_yoy AS "笔数同比",
    m.current_week_txn_amount AS "当周金额",
    m.txn_amount_wow AS "金额环比",
    m.txn_amount_yoy AS "金额同比",
    m.accepted_trans_cnt_rate AS "当周承兑率",
    a.accepted_trans_amount_alert AS "承兑金额异常",
    a.accepted_trans_cnt_rate_alert AS "承兑率异常",
    a.inactive_txn_alert AS "不活跃交易",
    a.txn_drop_alert AS "交易突降"
FROM pct_weekly_monitor_data AS m
LEFT JOIN pct_weekly_alert_data AS a
    USING (week_dt, remittance_mode, acquirer_branch, acquirer_member_name, forwarding_code)
WHERE m.week_dt = :week_dt
ORDER BY m.acquirer_branch, m.acquirer_member_name, m.remittance_mode, m.forwarding_code;
