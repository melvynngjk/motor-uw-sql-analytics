-- =========================================================
-- 07_window_functions.sql: Trends and rankings (Phase 5, part 2)
-- Window functions: ROW_NUMBER, COUNT/SUM OVER, LAG, RANK, running totals.
-- SQLite 3.46.1 (window functions require 3.25+).
-- =========================================================
-- KEY DATA-QUALITY FINDING
--   Frequency falls 0.711 (2015) -> 0.144 (2018), but by POSITION within a contract,
--   not calendar year (12.3). Claim count goes down:up 23:1 year on year (12.4).
--   -> Claims are front-loaded onto earlier rows by an unknown mechanism.
--   -> Year trends and absolute LR levels are NOT reliable. Cohort RANKINGS are (12.5).
-- ROBUSTNESS (first-year rows only)
--   Half-yearly worse than annual; 25-34 worst age band; 55+ best. Middle bands unstable.
-- RANKING
--   Worst 2 age bands = 21.4% of premium (targeted rate action ~1/5 of book).
-- PREMIUM
--   Renewal increases ~+5%/yr, consistent -> premium field reliable.
-- =========================================================

-- 12.0: SQLite version (window functions need 3.25+). Result: 3.46.1
SELECT sqlite_version();

-- 12.1: Loss ratio by renewal year
-- Result: 2015 freq 0.711 LR 82.9% (4,559 py) | 2016 0.664 / 77.4% | 2017 0.368 / 46.1%
--   | 2018 0.144 / 20.8%. Fivefold frequency drop: too large to be real improvement.
-- Hypotheses: claims development / IBNR; dataset construction; selection of 2015 rows.
-- Risk: Step 11 cohorts pooled all years; year mix may bias comparisons. Investigate.
SELECT
    renewal_year,
    COUNT(*)                                                AS n_policy_years,
    ROUND(SUM(premium_net), 0)                              AS premium,
    ROUND(1.0 * SUM(n_claims) / COUNT(*), 4)                AS claim_frequency,
    ROUND(SUM(claims_cost) / NULLIF(SUM(n_claims), 0), 2)   AS avg_severity,
    ROUND(100.0 * SUM(claims_cost) / SUM(premium_net), 1)   AS loss_ratio_pct
FROM v_policy_year_detail
GROUP BY renewal_year
ORDER BY renewal_year;

-- 12.2: First window functions: ROW_NUMBER() and COUNT(*) OVER (PARTITION BY policy_id)
-- Every row kept; year_no = position of the year within its contract, n_years = contract length.
-- Check: contracts 1 and 3 -> 1..4 of 4; contract 7 -> 1 of 1 (3 claims, then lapsed).
SELECT
    policy_id,
    date_last_renewal,
    n_claims,
    ROW_NUMBER() OVER (PARTITION BY policy_id ORDER BY date_last_renewal) AS year_no,
    COUNT(*)     OVER (PARTITION BY policy_id)                            AS n_years
FROM v_policy_year_detail
WHERE policy_id IN (1, 3, 7)
ORDER BY policy_id, date_last_renewal;

-- 12.3: Frequency by contract length (n_years) x position in contract (year_no)
-- Result: frequency falls by POSITION, not calendar year. First row highest, last lowest.
--   n_years=4: 0.674 -> 0.278 -> 0.099 -> 0.001 | n_years=3: 0.770 -> 0.280 -> 0.078
--   n_years=2: 0.773 -> 0.144 | n_years=1: 0.374
-- Not explained by IBNR (position-driven, not date-driven).
-- Hypothesis: N_claims_year may count claims from renewal until extraction (cumulative),
--   double-counting claims across rows. Test in 12.4 with LAG.
WITH seq AS (
    SELECT
        *,
        ROW_NUMBER() OVER (PARTITION BY policy_id ORDER BY date_last_renewal) AS year_no,
        COUNT(*)     OVER (PARTITION BY policy_id)                            AS n_years
    FROM v_policy_year_detail
)
SELECT
    n_years,
    year_no,
    COUNT(*)                                              AS n_policy_years,
    ROUND(1.0 * SUM(n_claims) / COUNT(*), 4)              AS claim_frequency,
    ROUND(100.0 * SUM(claims_cost) / SUM(premium_net), 1) AS loss_ratio_pct
FROM seq
GROUP BY n_years, year_no
ORDER BY n_years, year_no;

-- 12.4: LAG test: does a contract's claim count ever rise year on year?
-- Result: 52,053 comparable rows | up 602 | same 37,798 | down 13,653 | cost up 2,495
-- Strict cumulative hypothesis DISPROVED (602 increases), but down:up = 23:1.
-- Genuine yearly counts would be roughly balanced -> claims are front-loaded onto
--   earlier rows by an unknown mechanism. Cost rising more often than count suggests
--   cost is as-at-extraction (claims development).
-- Conclusions: 12.1 trend is NOT a real underwriting trend. Overall LR (48.6%) may not be
--   a true annual LR. Mechanism unknown: flag, document, check with data source.
WITH seq AS (
    SELECT
        policy_id,
        date_last_renewal,
        n_claims,
        claims_cost,
        LAG(n_claims)    OVER (PARTITION BY policy_id ORDER BY date_last_renewal) AS prev_claims,
        LAG(claims_cost) OVER (PARTITION BY policy_id ORDER BY date_last_renewal) AS prev_cost
    FROM v_policy_year_detail
)
SELECT
    COUNT(*)                                     AS rows_with_prev_year,
    SUM(n_claims > prev_claims)                  AS claims_went_up,
    SUM(n_claims = prev_claims)                  AS claims_same,
    SUM(n_claims < prev_claims)                  AS claims_went_down,
    SUM(claims_cost > prev_cost)                 AS cost_went_up
FROM seq
WHERE prev_claims IS NOT NULL;

-- 12.5: Robustness check: Step 11 conclusions using first-year rows only (year_no = 1)
-- Result: Payment: Annual LR 67.8% vs Half-yearly 90.1% (freq +67%)
--   Age LR: 18-24 73.2 | 25-34 90.5 | 35-44 79.9 | 45-54 73.6 | 55-64 68.3 | 65-74 61.8 | 75+ 37.1
--   53,502 rows = 1 per contract.
-- Levels higher (front-loading), but RANKINGS unchanged -> Step 11 flags are ROBUST:
--   half-yearly underpriced; 25-34 worst age band; older drivers most profitable.
WITH seq AS (
    SELECT
        *,
        ROW_NUMBER() OVER (PARTITION BY policy_id ORDER BY date_last_renewal) AS year_no,
        CASE
            WHEN driver_age < 25 THEN '18-24'
            WHEN driver_age < 35 THEN '25-34'
            WHEN driver_age < 45 THEN '35-44'
            WHEN driver_age < 55 THEN '45-54'
            WHEN driver_age < 65 THEN '55-64'
            WHEN driver_age < 75 THEN '65-74'
            ELSE '75+'
        END AS age_band
    FROM v_policy_year_detail
)
SELECT 'Payment' AS factor,
       CASE payment_half_yearly WHEN 0 THEN 'Annual' ELSE 'Half-yearly' END AS level,
       COUNT(*) AS n_policy_years,
       ROUND(1.0 * SUM(n_claims) / COUNT(*), 4) AS claim_frequency,
       ROUND(100.0 * SUM(claims_cost) / SUM(premium_net), 1) AS loss_ratio_pct
FROM seq
WHERE year_no = 1
GROUP BY payment_half_yearly

UNION ALL

SELECT 'Age', age_band,
       COUNT(*),
       ROUND(1.0 * SUM(n_claims) / COUNT(*), 4),
       ROUND(100.0 * SUM(claims_cost) / SUM(premium_net), 1)
FROM seq
WHERE year_no = 1
GROUP BY age_band;

-- 12.6: Rank age bands by LR (RANK), share of premium (SUM() OVER ()),
--   running total of premium from worst to best (SUM() OVER (ORDER BY ...))
-- Result (LR% | % premium | cumulative %):
--   25-34 59.7 | 18.6 | 18.6    18-24 54.5 |  2.9 | 21.4    35-44 50.8 | 25.2 | 46.6
--   45-54 48.5 | 25.8 | 72.4    55-64 40.8 | 18.5 | 90.9    65-74 36.2 |  7.9 | 98.8
--   75+   22.3 |  1.2 | 100.0
-- Worst 2 bands = 21.4% of premium -> targeted rate action touches ~1/5 of the book.
-- Robustness vs 12.5: ends of ranking stable (25-34 worst; 55+ best). Middle order
--   (18-24, 35-44, 45-54) NOT stable; 18-24 near credibility threshold (~1,100 claims).
WITH bands AS (
    SELECT
        CASE
            WHEN driver_age < 25 THEN '18-24'
            WHEN driver_age < 35 THEN '25-34'
            WHEN driver_age < 45 THEN '35-44'
            WHEN driver_age < 55 THEN '45-54'
            WHEN driver_age < 65 THEN '55-64'
            WHEN driver_age < 75 THEN '65-74'
            ELSE '75+'
        END                AS age_band,
        SUM(premium_net)   AS premium,
        SUM(claims_cost)   AS claims_cost
    FROM v_policy_year_detail
    GROUP BY age_band
)
SELECT
    age_band,
    ROUND(100.0 * claims_cost / premium, 1)                                   AS loss_ratio_pct,
    RANK() OVER (ORDER BY claims_cost / premium DESC)                         AS lr_rank,
    ROUND(100.0 * premium / SUM(premium) OVER (), 1)                          AS pct_of_premium,
    ROUND(100.0 * SUM(premium) OVER (ORDER BY claims_cost / premium DESC)
                / SUM(premium) OVER (), 1)                                    AS cumulative_pct_premium
FROM bands
ORDER BY lr_rank;

-- 12.7: Year-on-year premium change at renewal (LAG on premium_net)
-- Result: 2016 +5.26% (3,333) | 2017 +5.11% (24,248) | 2018 +4.91% (24,472)
--   Increased 64-74% of renewals; decreases rose to 29% in 2018.
--   Total 52,053 = rows_with_prev_year in 12.4.
-- Premium behaves consistently (~+5%/yr) -> reliable, unlike claims fields.
-- Notes: unweighted average; premium-weighted alternative SUM(new)/SUM(prev) - 1.
--   Change may include cover/vehicle changes, not just pure rate.
WITH changes AS (
    SELECT
        policy_id,
        renewal_year,
        premium_net,
        LAG(premium_net) OVER (PARTITION BY policy_id ORDER BY date_last_renewal) AS prev_premium
    FROM v_policy_year_detail
)
SELECT
    renewal_year,
    COUNT(*)                                                   AS n_renewals,
    ROUND(100.0 * AVG(premium_net / prev_premium - 1), 2)      AS avg_pct_change,
    SUM(premium_net > prev_premium)                            AS n_increased,
    SUM(premium_net < prev_premium)                            AS n_decreased,
    SUM(premium_net = prev_premium)                            AS n_unchanged
FROM changes
WHERE prev_premium IS NOT NULL
GROUP BY renewal_year
ORDER BY renewal_year;