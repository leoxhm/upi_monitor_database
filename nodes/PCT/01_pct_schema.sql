-- PCT 日交易明细
CREATE TABLE IF NOT EXISTS pct_weekly_raw_data (
    id INTEGER PRIMARY KEY,

    remittance_mode TEXT,                     -- 汇款方式
    acquirer_branch TEXT,                     -- 收单分公司
    acquirer_member_name TEXT,                -- 收单会员名称
    forwarding_code TEXT,                       -- 转发机构代码

    trans_dt TEXT NOT NULL,                   -- 清算日期 YYYY-MM-DD
    trans_cnt INTEGER,                        -- 交易笔数
    accepted_trans_cnt INTEGER,               -- 承兑笔数
    accepted_trans_amount REAL                -- 承兑金额，人民币元
);

-- PCT 周交易汇总
CREATE TABLE IF NOT EXISTS pct_weekly_monitor_data (
    week_dt TEXT NOT NULL,                    -- 统计基准日期 YYYY-MM-DD
    remittance_mode TEXT NOT NULL,            -- 汇款方式
    acquirer_branch TEXT NOT NULL,            -- 收单分公司
    acquirer_member_name TEXT NOT NULL,       -- 收单会员名称
    forwarding_code TEXT NOT NULL,              -- 转发机构代码

    -- 交易状态
    current_week_trans_status TEXT,           -- 当周交易情况
    prev_week_trans_status TEXT,              -- 上周交易情况

    -- 笔数汇总及比率
    current_week_txn_count INTEGER,           -- 当周笔数合计
    prev_week_txn_count INTEGER,              -- 上周笔数合计
    prev_year_same_week_txn_count INTEGER,    -- 去年同周笔数合计
    txn_count_yoy REAL,                       -- 笔数同比增长率
    txn_count_wow REAL,                       -- 笔数周环比增长率
    accepted_trans_cnt_rate REAL,             -- 笔数承兑率

    -- 金额汇总及增长率
    current_week_txn_amount REAL,             -- 当周金额合计，人民币元
    prev_week_txn_amount REAL,                -- 上周金额合计，人民币元
    prev_year_same_week_txn_amount REAL,      -- 去年同周金额合计，人民币元
    txn_amount_yoy REAL,                      -- 金额同比增长率
    txn_amount_wow REAL,                      -- 金额周环比增长率

    PRIMARY KEY (
        week_dt, remittance_mode, acquirer_branch, acquirer_member_name, forwarding_code
    )
);

-- PCT 周监测结果
CREATE TABLE IF NOT EXISTS pct_weekly_alert_data (
    week_dt TEXT NOT NULL,                    -- 统计基准日期 YYYY-MM-DD
    remittance_mode TEXT NOT NULL,            -- 汇款方式
    acquirer_branch TEXT NOT NULL,            -- 收单分公司
    acquirer_member_name TEXT NOT NULL,       -- 收单会员名称
    forwarding_code TEXT NOT NULL,              -- 转发机构代码

    accepted_trans_amount_alert TEXT,         -- 承兑金额异常
    accepted_trans_cnt_rate_alert TEXT,       -- 笔数承兑率异常
    inactive_txn_alert TEXT,                  -- 非活跃交易
    txn_drop_alert TEXT,                      -- 交易突降
    overall_alert TEXT,                       -- 异常总览

    PRIMARY KEY (
        week_dt, remittance_mode, acquirer_branch, acquirer_member_name, forwarding_code
    ),
    FOREIGN KEY (
        week_dt, remittance_mode, acquirer_branch, acquirer_member_name, forwarding_code
    ) REFERENCES pct_weekly_monitor_data (
        week_dt, remittance_mode, acquirer_branch, acquirer_member_name, forwarding_code
    )
);
