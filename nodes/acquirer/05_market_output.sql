--首页数据
DROP TABLE IF EXISTS acquirer_market_overall;
CREATE TABLE acquirer_market_overall AS
WITH alerts AS (
    SELECT
        acquirer_branch,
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
      AND COALESCE(TRIM(acquirer_branch), '') <> '' AND acquirer_branch IS NOT '俄罗斯'
    GROUP BY acquirer_branch
),
totals AS (
    SELECT
        acquirer_branch,
        SUM(current_week_txn_count) AS txn_count,
        SUM(current_week_txn_amount) AS txn_amount
    FROM acquirer_weekly_monitor_data
    WHERE week_dt = :week_dt
      AND COALESCE(TRIM(acquirer_branch), '') <> '' AND acquirer_branch IS NOT '俄罗斯'
    GROUP BY acquirer_branch
)
SELECT acquirer_branch, '活跃机构数' AS indicator, active_count AS value FROM alerts
UNION ALL
SELECT acquirer_branch, '不活跃机构数', inactive_count FROM alerts
UNION ALL
SELECT acquirer_branch, '异动机构数', abnormal_count FROM alerts
UNION ALL
SELECT acquirer_branch, '承兑笔数', ROUND(txn_count / 10000.0, 0) FROM totals
UNION ALL
SELECT acquirer_branch, '承兑金额', ROUND(txn_amount / 10000.0, 0) FROM totals;

--全球14日活动机构数
drop table if exists acquirer_market_active_ins_count;
create table acquirer_market_active_ins_count as
select
    acquirer_branch,
    trans_dt,
    count(distinct acquirer_code) as ins_count
from
acquirer_weekly_raw_data
where COALESCE(TRIM(acquirer_branch), '') <> '' AND acquirer_branch IS NOT '俄罗斯' and accepted_trans_cnt IS NOT NULL AND accepted_trans_cnt > 0 and trans_dt between date(:week_dt, '-14 days') and date(:week_dt, '-1 day')
GROUP BY acquirer_branch, trans_dt;

--日均活动机构数,分布
drop table if exists acquirer_market_active_ins_distribution;
create table acquirer_market_active_ins_distribution as
with daily_counts as (
    select acquirer_branch, acquirer_market, trans_dt,
           count(distinct case when accepted_trans_cnt IS NOT NULL AND accepted_trans_cnt > 0 then acquirer_code end) as ins_count
    from acquirer_weekly_raw_data
    WHERE COALESCE(TRIM(acquirer_branch), '') <> '' AND acquirer_branch IS NOT '俄罗斯' and trans_dt between date(:week_dt, '-14 days') and date(:week_dt, '-1 day')
    group by acquirer_branch, acquirer_market, trans_dt
)
select acquirer_branch, acquirer_market, ROUND(AVG(ins_count), 0) as ins_count
from daily_counts
group by acquirer_branch, acquirer_market;

--14日非活动机构数
drop table if exists acquirer_market_inactive_ins_count;
CREATE TABLE acquirer_market_inactive_ins_count AS
WITH weeks(week_type, week_dt) AS (
    VALUES ('当周', :week_dt), ('上周', date(:week_dt, '-7 days'))
),
branches AS (
    SELECT DISTINCT acquirer_branch
    FROM acquirer_weekly_alert_data
    WHERE week_dt IN (SELECT week_dt FROM weeks)
      AND COALESCE(TRIM(acquirer_branch), '') <> '' AND acquirer_branch IS NOT '俄罗斯'
)
SELECT b.acquirer_branch, w.week_type,
       COUNT(DISTINCT CASE WHEN a.inactive_txn_alert = '不活跃' THEN a.acquirer_code END) AS ins_count
FROM branches b
CROSS JOIN weeks w
LEFT JOIN acquirer_weekly_alert_data a
    ON a.acquirer_branch = b.acquirer_branch AND a.week_dt = w.week_dt
GROUP BY b.acquirer_branch, w.week_type
ORDER BY b.acquirer_branch, w.week_dt DESC;

--14日非活动机构各大区分布
drop table if exists acquirer_market_inactive_ins_distribution;
CREATE TABLE acquirer_market_inactive_ins_distribution AS
SELECT
    acquirer_branch,
    acquirer_market,
    COUNT(DISTINCT CASE WHEN week_dt = :week_dt THEN acquirer_code END) AS "当周",
    COUNT(DISTINCT CASE WHEN week_dt = date(:week_dt, '-7 days') THEN acquirer_code END) AS "上周"
FROM acquirer_weekly_alert_data
WHERE week_dt IN (:week_dt, date(:week_dt, '-7 days'))
  AND COALESCE(TRIM(acquirer_branch), '') <> '' AND acquirer_branch IS NOT '俄罗斯'
  AND inactive_txn_alert = '不活跃'
GROUP BY acquirer_branch, acquirer_market;

--14日异动机构动态
drop table if exists acquirer_market_abnormal_ins;
CREATE TABLE acquirer_market_abnormal_ins AS
WITH weeks(week_type, week_dt) AS (
    VALUES ('当周', :week_dt), ('上周', date(:week_dt, '-7 days'))
),
branches AS (
    SELECT DISTINCT acquirer_branch
    FROM acquirer_weekly_alert_data
    WHERE week_dt IN (SELECT week_dt FROM weeks)
      AND COALESCE(TRIM(acquirer_branch), '') <> '' AND acquirer_branch IS NOT '俄罗斯'
)
SELECT b.acquirer_branch, w.week_type,
       COUNT(DISTINCT CASE WHEN a.overall_alert = '黄灯' THEN a.acquirer_code END) AS yellow_alert,
       COUNT(DISTINCT CASE WHEN a.overall_alert = '红灯' THEN a.acquirer_code END) AS red_alert
FROM branches b
CROSS JOIN weeks w
LEFT JOIN acquirer_weekly_alert_data a
    ON a.acquirer_branch = b.acquirer_branch AND a.week_dt = w.week_dt
GROUP BY b.acquirer_branch, w.week_type
ORDER BY b.acquirer_branch, w.week_dt DESC;

--当周异动机构分布
drop table if exists acquirer_market_abnormal_ins_distribution;
create table acquirer_market_abnormal_ins_distribution as
select
acquirer_branch,
acquirer_market,
COUNT(DISTINCT CASE WHEN overall_alert = '黄灯' THEN acquirer_code END) AS yellow_alert,
COUNT(DISTINCT CASE WHEN overall_alert = '红灯' THEN acquirer_code END) AS red_alert
from
acquirer_weekly_alert_data
WHERE COALESCE(TRIM(acquirer_branch), '') <> '' AND acquirer_branch IS NOT '俄罗斯' and week_dt = :week_dt
group by acquirer_branch, acquirer_market
HAVING yellow_alert > 0 OR red_alert > 0;

--14日承兑笔数动态
drop table if exists acquirer_market_trans_cnt;
create table acquirer_market_trans_cnt as
select
    acquirer_branch,
    trans_dt,
    ROUND(SUM(accepted_trans_cnt) / 10000.0, 2) AS trans_cnt
from
acquirer_weekly_raw_data
WHERE COALESCE(TRIM(acquirer_branch), '') <> '' AND acquirer_branch IS NOT '俄罗斯' and trans_dt between date(:week_dt, '-14 days') and date(:week_dt, '-1 day')
GROUP BY acquirer_branch, trans_dt;

--当周承兑笔数趋势
drop table if exists acquirer_market_trans_cnt_trend;
create table acquirer_market_trans_cnt_trend as
select
    acquirer_branch,
    acquirer_market,
    ROUND(1.0 * (sum(current_week_txn_count) - sum(prev_week_txn_count)) / nullif(sum(prev_week_txn_count), 0), 2) as trans_cnt_wow,
    ROUND(1.0 * (sum(current_week_txn_count) - sum(prev_month_same_week_txn_count)) / nullif(sum(prev_month_same_week_txn_count), 0), 2) as trans_cnt_mom
from
acquirer_weekly_monitor_data
WHERE COALESCE(TRIM(acquirer_branch), '') <> '' AND acquirer_branch IS NOT '俄罗斯' and  week_dt = :week_dt
group by acquirer_branch, acquirer_market;

--14日承兑金额动态
drop table if exists acquirer_market_trans_amt;
create table acquirer_market_trans_amt as
select
    acquirer_branch,
    trans_dt,
    ROUND(SUM(accepted_trans_amount) / 10000.0, 2) AS trans_amt
from
acquirer_weekly_raw_data
WHERE COALESCE(TRIM(acquirer_branch), '') <> '' AND acquirer_branch IS NOT '俄罗斯' and trans_dt between date(:week_dt, '-14 days') and date(:week_dt, '-1 day')
GROUP BY acquirer_branch, trans_dt;

--当周承兑金额动态
drop table if exists acquirer_market_trans_amt_trend;
create table acquirer_market_trans_amt_trend as
select
    acquirer_branch,
    acquirer_market,
    ROUND(1.0 * (sum(current_week_txn_amount) - sum(prev_week_txn_amount)) / nullif(sum(prev_week_txn_amount), 0), 2) as trans_amount_wow,
    ROUND(1.0 * (sum(current_week_txn_amount) - sum(prev_month_same_week_txn_amount)) / nullif(sum(prev_month_same_week_txn_amount), 0), 2) as trans_amount_mom
from
acquirer_weekly_monitor_data
WHERE COALESCE(TRIM(acquirer_branch), '') <> '' AND acquirer_branch IS NOT '俄罗斯' and week_dt=:week_dt
group by acquirer_branch, acquirer_market;
