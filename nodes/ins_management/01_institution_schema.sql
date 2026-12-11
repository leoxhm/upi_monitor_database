-- 机构主表，同一机构可以分别登记为发卡和收单。
CREATE TABLE IF NOT EXISTS institution (
    ins_cd TEXT NOT NULL,                     -- 机构代码，保留前导零
    ins_type TEXT NOT NULL
        CHECK (ins_type IN ('收单', '发卡')),   -- 机构类型
    ins_name TEXT NOT NULL,                   -- 机构名称
    ins_branch TEXT,                          -- 所属分公司
    ins_market TEXT,                          -- 所属市场

    PRIMARY KEY (ins_cd, ins_type)
);

-- 功能开通台账。空字符串表示机构级记录没有对应的 BIN。
CREATE TABLE IF NOT EXISTS institution_function_launch (
    ins_cd TEXT NOT NULL,
    ins_type TEXT NOT NULL,
    function_code TEXT NOT NULL,              -- 功能代码
    function_name TEXT NOT NULL,              -- 功能名称
    card_bin TEXT NOT NULL DEFAULT '',         -- 卡 BIN，保留前导零
    launch_status TEXT NOT NULL DEFAULT '未开通'
        CHECK (launch_status IN ('未开通', '已开通', '已停用')),
    launch_dt TEXT,                            -- 实际开通日期 YYYY-MM-DD
    updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 最后更新时间，UTC

    PRIMARY KEY (ins_cd, ins_type, function_code, card_bin),
    FOREIGN KEY (ins_cd, ins_type) REFERENCES institution (ins_cd, ins_type),
    CHECK (card_bin = TRIM(card_bin))
);
