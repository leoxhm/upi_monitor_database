--首页数据
DROP TABLE IF EXISTS issuer_global_overall;
CREATE TABLE issuer_global_overall AS
WITH alerts AS (
    SELECT
        COUNT(DISTINCT CASE
            WHEN inactive_txn_alert = '正常' THEN issuer_code
        END) AS active_count,
        COUNT(DISTINCT CASE
            WHEN inactive_txn_alert = '不活跃' THEN issuer_code
        END) AS inactive_count,
        COUNT(DISTINCT CASE
            WHEN overall_alert = '红灯' THEN issuer_code
        END) AS abnormal_count
    FROM issuer_weekly_alert_data
    WHERE week_dt = :week_dt
),
totals AS (
    SELECT
        SUM(current_week_txn_count) AS txn_count,
        SUM(current_week_txn_amount) AS txn_amount
    FROM issuer_weekly_monitor_data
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
SELECT '承兑金额', ROUND(txn_amount / 100000000.0, 0) FROM totals;

--全球14日活动机构数
drop table if exists issuer_global_active_ins_count;
create table issuer_global_active_ins_count as
select
    trans_dt,
    count(distinct issuer_code) as ins_count
from
issuer_weekly_raw_data
where accepted_trans_cnt IS NOT NULL AND accepted_trans_cnt > 0 and trans_dt between date(:week_dt, '-14 days') and date(:week_dt, '-1 day')
group by trans_dt;

--日均活动机构数,分布
drop table if exists issuer_global_active_ins_distribution;
create table issuer_global_active_ins_distribution as
with daily_counts as (
    select issuer_branch, trans_dt,
           count(distinct case when accepted_trans_cnt IS NOT NULL AND accepted_trans_cnt > 0 then issuer_code end) as ins_count
    from issuer_weekly_raw_data
    WHERE trans_dt between date(:week_dt, '-14 days') and date(:week_dt, '-1 day')
    AND issuer_branch IS NOT '俄罗斯'
    group by issuer_branch, trans_dt
)
select issuer_branch, ROUND(AVG(ins_count), 0) as ins_count
from daily_counts
group by issuer_branch;

--14日非活动机构数
drop table if exists issuer_global_inactive_ins_count;
create table issuer_global_inactive_ins_count as
select
    '当周' as week_type,
    count(distinct issuer_code) as ins_count
from
issuer_weekly_alert_data
where inactive_txn_alert = '不活跃' and week_dt = :week_dt
union all
select
    '上周' as week_type,
    count(distinct issuer_code) as ins_count
from
issuer_weekly_alert_data
where inactive_txn_alert = '不活跃' and week_dt = date(:week_dt, "-7 days")
;

--14日非活动机构各大区分布
drop table if exists issuer_global_inactive_ins_distribution;
CREATE TABLE issuer_global_inactive_ins_distribution AS
WITH weekly_counts AS (
    SELECT
        issuer_branch,
        week_dt,
        COUNT(DISTINCT CASE WHEN inactive_txn_alert = '不活跃'
                            THEN issuer_code END) AS ins_count
    FROM issuer_weekly_alert_data
    WHERE week_dt IN (:week_dt, date(:week_dt, '-7 days'))
    AND issuer_branch IS NOT '俄罗斯'
    GROUP BY issuer_branch, week_dt
),
branches AS (
    SELECT DISTINCT issuer_branch FROM weekly_counts
)
SELECT b.issuer_branch,
       COALESCE(cur.ins_count, 0) AS "当周",
       COALESCE(prev.ins_count, 0) AS "上周"
FROM branches b
LEFT JOIN weekly_counts cur
    ON cur.issuer_branch IS b.issuer_branch AND cur.week_dt = :week_dt
LEFT JOIN weekly_counts prev
    ON prev.issuer_branch IS b.issuer_branch AND prev.week_dt = date(:week_dt, '-7 days')
WHERE COALESCE(cur.ins_count, 0) > 0
   OR COALESCE(prev.ins_count, 0) > 0
ORDER BY b.issuer_branch;

--14日异动机构动态
drop table if exists issuer_global_abnormal_ins;
create table issuer_global_abnormal_ins as
select
'当周' as week_type,
COUNT(DISTINCT CASE WHEN overall_alert = '黄灯' THEN issuer_code END) AS yellow_alert,
COUNT(DISTINCT CASE WHEN overall_alert = '红灯' THEN issuer_code END) AS red_alert
from
issuer_weekly_alert_data
WHERE week_dt = :week_dt
union all
select
'上周' as week_type,
COUNT(DISTINCT CASE WHEN overall_alert = '黄灯' THEN issuer_code END) AS yellow_alert,
COUNT(DISTINCT CASE WHEN overall_alert = '红灯' THEN issuer_code END) AS red_alert
from
issuer_weekly_alert_data
where week_dt = date(:week_dt, "-7 days")
;

--当周异动机构分布
drop table if exists issuer_global_abnormal_ins_distribution;
create table issuer_global_abnormal_ins_distribution as
select
issuer_branch,
COUNT(DISTINCT CASE WHEN overall_alert = '黄灯' THEN issuer_code END) AS yellow_alert,
COUNT(DISTINCT CASE WHEN overall_alert = '红灯' THEN issuer_code END) AS red_alert
from
issuer_weekly_alert_data
WHERE week_dt = :week_dt
AND issuer_branch IS NOT '俄罗斯'
group by issuer_branch
HAVING yellow_alert > 0 OR red_alert > 0;

--14日承兑笔数动态
drop table if exists issuer_global_trans_cnt;
create table issuer_global_trans_cnt as
select
    trans_dt,
    ROUND(SUM(accepted_trans_cnt) / 10000.0, 2) AS trans_cnt
from
issuer_weekly_raw_data
WHERE trans_dt between date(:week_dt, '-14 days') and date(:week_dt, '-1 day')
group by trans_dt;

--当周承兑笔数趋势
drop table if exists issuer_global_trans_cnt_trend;
create table issuer_global_trans_cnt_trend as
select
    issuer_branch,
    ROUND(1.0 * (sum(current_week_txn_count) - sum(prev_week_txn_count)) / nullif(sum(prev_week_txn_count), 0), 2) as trans_cnt_wow,
    ROUND(1.0 * (sum(current_week_txn_count) - sum(prev_month_same_week_txn_count)) / nullif(sum(prev_month_same_week_txn_count), 0), 2) as trans_cnt_mom
from
issuer_weekly_monitor_data
WHERE week_dt = :week_dt
AND issuer_branch IS NOT '俄罗斯'
group by issuer_branch;

--14日承兑金额动态
drop table if exists issuer_global_trans_amt;
create table issuer_global_trans_amt as
select
    trans_dt,
    ROUND(SUM(accepted_trans_amount) / 100000000.0, 2) AS trans_amt
from
issuer_weekly_raw_data
WHERE trans_dt between date(:week_dt, '-14 days') and date(:week_dt, '-1 day')
group by trans_dt;

--当周承兑金额动态
drop table if exists issuer_global_trans_amt_trend;
create table issuer_global_trans_amt_trend as
select
    issuer_branch,
    ROUND(1.0 * (sum(current_week_txn_amount) - sum(prev_week_txn_amount)) / nullif(sum(prev_week_txn_amount), 0), 2) as trans_amount_wow,
    ROUND(1.0 * (sum(current_week_txn_amount) - sum(prev_month_same_week_txn_amount)) / nullif(sum(prev_month_same_week_txn_amount), 0), 2) as trans_amount_mom
from
issuer_weekly_monitor_data
WHERE week_dt=:week_dt
AND issuer_branch IS NOT '俄罗斯'
group by issuer_branch;

--每周交易情况
drop table if exists issuer_global_trans_details;
create table issuer_global_trans_details as
select
    a.issuer_branch,
    a.issuer_market,
    a.issuer_name,
    a.issuer_code,
    a.current_week_txn_count,
    ROUND(a.txn_count_vs_prev_month, 2) AS txn_count_vs_prev_month,
    ROUND(a.txn_count_wow, 2) AS txn_count_wow,
    a.current_week_txn_amount,
    ROUND(a.accepted_trans_cnt_rate, 2) AS accepted_trans_cnt_rate,
    ROUND(a.txn_amount_wow, 2) AS txn_amount_wow,
    ROUND(a.txn_amount_vs_prev_month, 2) AS txn_amount_vs_prev_month,
    b.current_week_amount_status,
    b.current_week_count_status,
    b.amount_wow_alert,
    b.amount_vs_prev_month_alert,
    b.count_wow_alert,
    b.count_vs_prev_month_alert,
    b.inactive_txn_alert,
    b.txn_drop_alert
from
    issuer_weekly_monitor_data a
 join
    issuer_weekly_alert_data b
ON a.week_dt = b.week_dt
   AND a.issuer_branch IS b.issuer_branch
   AND a.issuer_market IS b.issuer_market
   AND a.issuer_name IS b.issuer_name
   AND a.issuer_code = b.issuer_code
WHERE a.week_dt = :week_dt
  AND a.issuer_branch IS NOT '俄罗斯';
