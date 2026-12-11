--首页数据
DROP TABLE IF EXISTS acquirer_global_overall;
CREATE TABLE acquirer_global_overall AS
WITH alerts AS (
    SELECT
        COUNT(DISTINCT CASE
            WHEN inactive_txn_alert = '正常' THEN acquirer_code
        END) AS active_count,
        COUNT(DISTINCT CASE
            WHEN inactive_txn_alert = '不活跃' THEN acquirer_code
        END) AS inactive_count,
        COUNT(DISTINCT CASE
            WHEN overall_alert = '红灯' THEN acquirer_code
        END) AS abnormal_count
    FROM acquirer_weekly_alert_data
    WHERE week_dt = :week_dt
),
totals AS (
    SELECT
        SUM(current_week_txn_count) AS txn_count,
        SUM(current_week_txn_amount) AS txn_amount
    FROM acquirer_weekly_monitor_data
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
drop table if exists acquirer_global_active_ins_count;
create table acquirer_global_active_ins_count as
select
    trans_dt,
    count(distinct acquirer_code) as ins_count
from
acquirer_weekly_raw_data
where accepted_trans_cnt IS NOT NULL AND accepted_trans_cnt > 0 and trans_dt between date(:week_dt, '-14 days') and date(:week_dt, '-1 day')
group by trans_dt;

--日均活动机构数,分布
drop table if exists acquirer_global_active_ins_distribution;
create table acquirer_global_active_ins_distribution as
with daily_counts as (
    select acquirer_branch, trans_dt,
           count(distinct case when accepted_trans_cnt IS NOT NULL AND accepted_trans_cnt > 0 then acquirer_code end) as ins_count
    from acquirer_weekly_raw_data
    WHERE trans_dt between date(:week_dt, '-14 days') and date(:week_dt, '-1 day')
    AND COALESCE(TRIM(acquirer_branch), '') <> ''
    AND acquirer_branch IS NOT '俄罗斯'
    group by acquirer_branch, trans_dt
)
select acquirer_branch, ROUND(AVG(ins_count), 0) as ins_count
from daily_counts
group by acquirer_branch;

--14日非活动机构数
drop table if exists acquirer_global_inactive_ins_count;
create table acquirer_global_inactive_ins_count as
select
    '当周' as week_type,
    count(distinct acquirer_code) as ins_count
from
acquirer_weekly_alert_data
where inactive_txn_alert = '不活跃' and week_dt = :week_dt
union all
select
    '上周' as week_type,
    count(distinct acquirer_code) as ins_count
from
acquirer_weekly_alert_data
where inactive_txn_alert = '不活跃' and week_dt = date(:week_dt, "-7 days")
;

--14日非活动机构各大区分布
drop table if exists acquirer_global_inactive_ins_distribution;
CREATE TABLE acquirer_global_inactive_ins_distribution AS
WITH weekly_counts AS (
    SELECT
        acquirer_branch,
        week_dt,
        COUNT(DISTINCT CASE WHEN inactive_txn_alert = '不活跃'
                            THEN acquirer_code END) AS ins_count
    FROM acquirer_weekly_alert_data
    WHERE week_dt IN (:week_dt, date(:week_dt, '-7 days'))
      AND COALESCE(TRIM(acquirer_branch), '') <> ''
    AND acquirer_branch IS NOT '俄罗斯'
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
drop table if exists acquirer_global_abnormal_ins;
create table acquirer_global_abnormal_ins as
select
'当周' as week_type,
COUNT(DISTINCT CASE WHEN overall_alert = '黄灯' THEN acquirer_code END) AS yellow_alert,
COUNT(DISTINCT CASE WHEN overall_alert = '红灯' THEN acquirer_code END) AS red_alert
from
acquirer_weekly_alert_data
WHERE week_dt = :week_dt
union all
select
'上周' as week_type,
COUNT(DISTINCT CASE WHEN overall_alert = '黄灯' THEN acquirer_code END) AS yellow_alert,
COUNT(DISTINCT CASE WHEN overall_alert = '红灯' THEN acquirer_code END) AS red_alert
from
acquirer_weekly_alert_data
where week_dt = date(:week_dt, "-7 days")
;

--当周异动机构分布
drop table if exists acquirer_global_abnormal_ins_distribution;
create table acquirer_global_abnormal_ins_distribution as
select
acquirer_branch,
COUNT(DISTINCT CASE WHEN overall_alert = '黄灯' THEN acquirer_code END) AS yellow_alert,
COUNT(DISTINCT CASE WHEN overall_alert = '红灯' THEN acquirer_code END) AS red_alert
from
acquirer_weekly_alert_data
WHERE week_dt = :week_dt
AND COALESCE(TRIM(acquirer_branch), '') <> ''
AND acquirer_branch IS NOT '俄罗斯'
group by acquirer_branch
HAVING yellow_alert > 0 OR red_alert > 0;

--14日承兑笔数动态
drop table if exists acquirer_global_trans_cnt;
create table acquirer_global_trans_cnt as
select
    trans_dt,
    ROUND(SUM(accepted_trans_cnt) / 10000.0, 2) as trans_cnt
from
acquirer_weekly_raw_data
WHERE trans_dt between date(:week_dt, '-14 days') and date(:week_dt, '-1 day')
group by trans_dt;

--当周承兑笔数趋势
drop table if exists acquirer_global_trans_cnt_trend;
create table acquirer_global_trans_cnt_trend as
select
    acquirer_branch,
    round(1.0 * (sum(current_week_txn_count) - sum(prev_week_txn_count)) / nullif(sum(prev_week_txn_count), 0),2) as trans_cnt_wow,
    round(1.0 * (sum(current_week_txn_count) - sum(prev_month_same_week_txn_count)) / nullif(sum(prev_month_same_week_txn_count), 0),2) as trans_cnt_mom
from
acquirer_weekly_monitor_data
WHERE week_dt = :week_dt
AND COALESCE(TRIM(acquirer_branch), '') <> ''
AND acquirer_branch IS NOT '俄罗斯'
group by acquirer_branch;

--14日承兑金额动态
drop table if exists acquirer_global_trans_amt;
create table acquirer_global_trans_amt as
select
    trans_dt,
    ROUND(SUM(accepted_trans_amount) / 100000000.0, 2) as trans_amt
from
acquirer_weekly_raw_data
WHERE trans_dt between date(:week_dt, '-14 days') and date(:week_dt, '-1 day')
group by trans_dt;

--当周承兑金额动态
drop table if exists acquirer_global_trans_amt_trend;
create table acquirer_global_trans_amt_trend as
select
    acquirer_branch,
    round(1.0 * (sum(current_week_txn_amount) - sum(prev_week_txn_amount)) / nullif(sum(prev_week_txn_amount), 0),2) as trans_amount_wow,
    round(1.0 * (sum(current_week_txn_amount) - sum(prev_month_same_week_txn_amount)) / nullif(sum(prev_month_same_week_txn_amount), 0),2) as trans_amount_mom
from
acquirer_weekly_monitor_data
WHERE week_dt=:week_dt
AND COALESCE(TRIM(acquirer_branch), '') <> ''
AND acquirer_branch IS NOT '俄罗斯'
group by acquirer_branch;

--每周交易情况
drop table if exists acquirer_global_trans_details;
create table acquirer_global_trans_details as
select
    a.acquirer_branch,
    a.acquirer_market,
    a.acquirer_name,
    a.acquirer_code,
    a.current_week_txn_count,
    round(a.txn_count_vs_prev_month,2) as txn_count_vs_prev_month,
    round(a.txn_count_wow, 2) as txn_count_wow,
    a.current_week_txn_amount,
    ROUND(a.accepted_trans_cnt_rate, 2) AS accepted_trans_cnt_rate,
    round(a.txn_amount_wow,2) AS txn_amount_wow,
    round(a.txn_amount_vs_prev_month,2) AS txn_amount_vs_prev_month,
    b.current_week_amount_status,
    b.current_week_count_status,
    b.amount_wow_alert,
    b.amount_vs_prev_month_alert,
    b.count_wow_alert,
    b.count_vs_prev_month_alert,
    b.inactive_txn_alert,
    b.txn_drop_alert
from
    acquirer_weekly_monitor_data a
join
    acquirer_weekly_alert_data b
ON a.week_dt = b.week_dt
   AND a.acquirer_branch IS b.acquirer_branch
   AND a.acquirer_market IS b.acquirer_market
   AND a.acquirer_name IS b.acquirer_name
   AND a.acquirer_code = b.acquirer_code
WHERE a.week_dt = :week_dt
  AND a.acquirer_branch IS NOT '俄罗斯';
