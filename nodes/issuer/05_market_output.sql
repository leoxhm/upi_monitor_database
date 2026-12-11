--首页数据
DROP TABLE IF EXISTS issuer_market_overall;
CREATE TABLE issuer_market_overall AS
WITH alerts AS (
    SELECT
        issuer_branch,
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
      AND COALESCE(TRIM(issuer_branch), '') <> '' AND issuer_branch IS NOT '俄罗斯'
    GROUP BY issuer_branch
),
totals AS (
    SELECT
        issuer_branch,
        SUM(current_week_txn_count) AS txn_count,
        SUM(current_week_txn_amount) AS txn_amount
    FROM issuer_weekly_monitor_data
    WHERE week_dt = :week_dt
      AND COALESCE(TRIM(issuer_branch), '') <> '' AND issuer_branch IS NOT '俄罗斯'
    GROUP BY issuer_branch
)
SELECT issuer_branch, '活跃机构数' AS indicator, active_count AS value FROM alerts
UNION ALL
SELECT issuer_branch, '不活跃机构数', inactive_count FROM alerts
UNION ALL
SELECT issuer_branch, '异动机构数', abnormal_count FROM alerts
UNION ALL
SELECT issuer_branch, '承兑笔数', ROUND(txn_count / 10000.0, 0) FROM totals
UNION ALL
SELECT issuer_branch, '承兑金额', ROUND(txn_amount / 10000.0, 0) FROM totals;

--全球14日活动机构数
drop table if exists issuer_market_active_ins_count;
create table issuer_market_active_ins_count as
select
    issuer_branch,
    trans_dt,
    count(distinct issuer_code) as ins_count
from
issuer_weekly_raw_data
where COALESCE(TRIM(issuer_branch), '') <> '' AND issuer_branch IS NOT '俄罗斯' and accepted_trans_cnt IS NOT NULL AND accepted_trans_cnt > 0 and trans_dt between date(:week_dt, '-14 days') and date(:week_dt, '-1 day')
GROUP BY issuer_branch, trans_dt;

--日均活动机构数,分布
drop table if exists issuer_market_active_ins_distribution;
create table issuer_market_active_ins_distribution as
with daily_counts as (
    select issuer_branch, issuer_market, trans_dt,
           count(distinct case when accepted_trans_cnt IS NOT NULL AND accepted_trans_cnt > 0 then issuer_code end) as ins_count
    from issuer_weekly_raw_data
    WHERE COALESCE(TRIM(issuer_branch), '') <> '' AND issuer_branch IS NOT '俄罗斯' and trans_dt between date(:week_dt, '-14 days') and date(:week_dt, '-1 day')
    group by issuer_branch, issuer_market, trans_dt
)
select issuer_branch, issuer_market, ROUND(AVG(ins_count), 0) as ins_count
from daily_counts
group by issuer_branch, issuer_market;

--14日非活动机构数
drop table if exists issuer_market_inactive_ins_count;
CREATE TABLE issuer_market_inactive_ins_count AS
WITH weeks(week_type, week_dt) AS (
    VALUES ('当周', :week_dt), ('上周', date(:week_dt, '-7 days'))
),
branches AS (
    SELECT DISTINCT issuer_branch
    FROM issuer_weekly_alert_data
    WHERE week_dt IN (SELECT week_dt FROM weeks)
      AND COALESCE(TRIM(issuer_branch), '') <> '' AND issuer_branch IS NOT '俄罗斯'
)
SELECT b.issuer_branch, w.week_type,
       COUNT(DISTINCT CASE WHEN a.inactive_txn_alert = '不活跃' THEN a.issuer_code END) AS ins_count
FROM branches b
CROSS JOIN weeks w
LEFT JOIN issuer_weekly_alert_data a
    ON a.issuer_branch = b.issuer_branch AND a.week_dt = w.week_dt
GROUP BY b.issuer_branch, w.week_type
ORDER BY b.issuer_branch, w.week_dt DESC;

--14日非活动机构各大区分布
drop table if exists issuer_market_inactive_ins_distribution;
CREATE TABLE issuer_market_inactive_ins_distribution AS
SELECT
    issuer_branch,
    issuer_market,
    COUNT(DISTINCT CASE WHEN week_dt = :week_dt THEN issuer_code END) AS "当周",
    COUNT(DISTINCT CASE WHEN week_dt = date(:week_dt, '-7 days') THEN issuer_code END) AS "上周"
FROM issuer_weekly_alert_data
WHERE week_dt IN (:week_dt, date(:week_dt, '-7 days'))
  AND COALESCE(TRIM(issuer_branch), '') <> '' AND issuer_branch IS NOT '俄罗斯'
  AND inactive_txn_alert = '不活跃'
GROUP BY issuer_branch, issuer_market;

--14日异动机构动态
drop table if exists issuer_market_abnormal_ins;
CREATE TABLE issuer_market_abnormal_ins AS
WITH weeks(week_type, week_dt) AS (
    VALUES ('当周', :week_dt), ('上周', date(:week_dt, '-7 days'))
),
branches AS (
    SELECT DISTINCT issuer_branch
    FROM issuer_weekly_alert_data
    WHERE week_dt IN (SELECT week_dt FROM weeks)
      AND COALESCE(TRIM(issuer_branch), '') <> '' AND issuer_branch IS NOT '俄罗斯'
)
SELECT b.issuer_branch, w.week_type,
       COUNT(DISTINCT CASE WHEN a.overall_alert = '黄灯' THEN a.issuer_code END) AS yellow_alert,
       COUNT(DISTINCT CASE WHEN a.overall_alert = '红灯' THEN a.issuer_code END) AS red_alert
FROM branches b
CROSS JOIN weeks w
LEFT JOIN issuer_weekly_alert_data a
    ON a.issuer_branch = b.issuer_branch AND a.week_dt = w.week_dt
GROUP BY b.issuer_branch, w.week_type
ORDER BY b.issuer_branch, w.week_dt DESC;

--当周异动机构分布
drop table if exists issuer_market_abnormal_ins_distribution;
create table issuer_market_abnormal_ins_distribution as
select
issuer_branch,
issuer_market,
COUNT(DISTINCT CASE WHEN overall_alert = '黄灯' THEN issuer_code END) AS yellow_alert,
COUNT(DISTINCT CASE WHEN overall_alert = '红灯' THEN issuer_code END) AS red_alert
from
issuer_weekly_alert_data
WHERE COALESCE(TRIM(issuer_branch), '') <> '' AND issuer_branch IS NOT '俄罗斯' and week_dt = :week_dt
group by issuer_branch, issuer_market
HAVING yellow_alert > 0 OR red_alert > 0;

--14日承兑笔数动态
drop table if exists issuer_market_trans_cnt;
create table issuer_market_trans_cnt as
select
    issuer_branch,
    trans_dt,
    ROUND(SUM(accepted_trans_cnt) / 10000.0, 2) AS trans_cnt
from
issuer_weekly_raw_data
WHERE COALESCE(TRIM(issuer_branch), '') <> '' AND issuer_branch IS NOT '俄罗斯' and trans_dt between date(:week_dt, '-14 days') and date(:week_dt, '-1 day')
GROUP BY issuer_branch, trans_dt;

--当周承兑笔数趋势
drop table if exists issuer_market_trans_cnt_trend;
create table issuer_market_trans_cnt_trend as
select
    issuer_branch,
    issuer_market,
    ROUND(1.0 * (sum(current_week_txn_count) - sum(prev_week_txn_count)) / nullif(sum(prev_week_txn_count), 0), 2) as trans_cnt_wow,
    ROUND(1.0 * (sum(current_week_txn_count) - sum(prev_month_same_week_txn_count)) / nullif(sum(prev_month_same_week_txn_count), 0), 2) as trans_cnt_mom
from
issuer_weekly_monitor_data
WHERE COALESCE(TRIM(issuer_branch), '') <> '' AND issuer_branch IS NOT '俄罗斯' and week_dt = :week_dt
group by issuer_branch, issuer_market;

--14日承兑金额动态
drop table if exists issuer_market_trans_amt;
create table issuer_market_trans_amt as
select
    issuer_branch,
    trans_dt,
    ROUND(SUM(accepted_trans_amount) / 10000.0, 2) AS trans_amt
from
issuer_weekly_raw_data
WHERE COALESCE(TRIM(issuer_branch), '') <> '' AND issuer_branch IS NOT '俄罗斯' and trans_dt between date(:week_dt, '-14 days') and date(:week_dt, '-1 day')
GROUP BY issuer_branch, trans_dt;

--当周承兑金额动态
drop table if exists issuer_market_trans_amt_trend;
create table issuer_market_trans_amt_trend as
select
    issuer_branch,
    issuer_market,
    ROUND(1.0 * (sum(current_week_txn_amount) - sum(prev_week_txn_amount)) / nullif(sum(prev_week_txn_amount), 0), 2) as trans_amount_wow,
    ROUND(1.0 * (sum(current_week_txn_amount) - sum(prev_month_same_week_txn_amount)) / nullif(sum(prev_month_same_week_txn_amount), 0), 2) as trans_amount_mom
from
issuer_weekly_monitor_data
WHERE COALESCE(TRIM(issuer_branch), '') <> '' AND issuer_branch IS NOT '俄罗斯' and week_dt=:week_dt
group by issuer_branch, issuer_market;
