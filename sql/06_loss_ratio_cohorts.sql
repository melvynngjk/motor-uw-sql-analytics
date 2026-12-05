-- =========================================================
-- 06_loss_ratio_cohorts.sql: Loss ratios by risk cohort (Phase 5, part 1)
-- Uses view v_policy_year_detail (11.3). LEFT JOIN keeps claim-free years (11.1a).
-- LR = freq x severity / avg premium. Credibility standard ~1,082 claims.
-- =========================================================
-- PORTFOLIO   105,555 py | freq 0.395 | sev 389 | LR 48.6%
-- VEHICLE     Car 49.4% | Van 50.7% (high freq, low sev) | Moto 25.3% | Agri 0.3% (1 claim)
-- AGE         25-34 worst LR 59.7% (premium falls faster than risk); 75+ best 22.3%
--             -> cross-subsidy from older to younger-middle drivers
-- PAYMENT     Half-yearly 61.2% vs Annual 41.2%: +85% freq, only +26% premium. Real (11.5b)
-- CHANNEL     Broker 53.4% vs Agent 44.3%
-- 2ND DRIVER  Yes 55.5% vs No 47.5%; explains ~1/3 of the 45-54 frequency bump (11.6)
-- AREA        Urban 52.4% vs Rural 47.1%
-- CAVEAT      All one-way (except 11.6). Confirm with multivariate model (GLM).
-- =========================================================

-- 11.1a: JOIN vs LEFT JOIN (policy_years to claims)
-- Result: JOIN 19,646 rows (claim-free years dropped!) | LEFT JOIN 105,555 rows (all kept).
-- Loss ratios MUST use LEFT JOIN, or premium from claim-free years is lost.

-- Query 1: plain JOIN
SELECT COUNT(*)
FROM policy_years AS py
JOIN claims AS c
    ON  c.policy_id         = py.policy_id
    AND c.date_last_renewal = py.date_last_renewal;
	
-- Query 2: LEFT JOIN
SELECT COUNT(*)
FROM policy_years AS py
LEFT JOIN claims AS c
    ON  c.policy_id         = py.policy_id
    AND c.date_last_renewal = py.date_last_renewal;

-- 11.1b: Portfolio totals: frequency, severity, loss ratio (LEFT JOIN keeps claim-free years)
-- Result: 105,555 policy-years | premium 33,344,038.88 | 41,662 claims | cost 16,208,741.37
--   frequency 0.3947 | avg severity 389.05 | loss ratio 48.6%
-- Check: LR = freq x severity / avg premium (315.89) = 0.486. High freq + low severity
--   suggests many small claims (e.g. glass / assistance).
-- Assumption: each policy-year = 1 year of exposure (see 8.7e for partial-year caveat).
SELECT
    COUNT(*)                                                        AS n_policy_years,
    ROUND(SUM(py.premium_net), 2)                                   AS premium,
    SUM(c.n_claims_year)                                            AS n_claims,
    ROUND(SUM(c.cost_claims_year), 2)                               AS claims_cost,
    ROUND(1.0 * SUM(c.n_claims_year) / COUNT(*), 4)                 AS claim_frequency,
    ROUND(SUM(c.cost_claims_year) / SUM(c.n_claims_year), 2)        AS avg_severity,
    ROUND(100.0 * SUM(c.cost_claims_year) / SUM(py.premium_net), 1) AS loss_ratio_pct
FROM policy_years AS py
LEFT JOIN claims AS c
    ON  c.policy_id         = py.policy_id
    AND c.date_last_renewal = py.date_last_renewal;

-- 11.2: Loss ratio by vehicle type (3-table join: JOIN policies, LEFT JOIN claims)
-- Result:
--   Car     82,990 py | freq 0.397 | sev 416 | LR 49.4%  (79% of exposure)
--   Van     13,212 py | freq 0.568 | sev 293 | LR 50.7%  (high freq, low sev)
--   Moto     8,502 py | freq 0.145 | sev 250 | LR 25.3%  (most profitable)
--   Agri       851 py | 1 claim               | LR  0.3%  (NOT credible)
-- Credibility: full-credibility standard ~1,082 claims (90% / 5%). Agri has 1 claim.	
SELECT
    p.risk_type,
    CASE p.risk_type
        WHEN 1 THEN 'Motorbike'
        WHEN 2 THEN 'Van'
        WHEN 3 THEN 'Car'
        WHEN 4 THEN 'Agricultural'
    END                                                                     AS vehicle_type,
    COUNT(*)                                                                AS n_policy_years,
    ROUND(SUM(py.premium_net), 0)                                           AS premium,
    COALESCE(SUM(c.n_claims_year), 0)                                       AS n_claims,
    ROUND(1.0 * COALESCE(SUM(c.n_claims_year), 0) / COUNT(*), 4)            AS claim_frequency,
    ROUND(SUM(c.cost_claims_year) / SUM(c.n_claims_year), 2)                AS avg_severity,
    ROUND(100.0 * COALESCE(SUM(c.cost_claims_year), 0) / SUM(py.premium_net), 1) AS loss_ratio_pct
FROM policy_years AS py
JOIN policies AS p
    ON p.policy_id = py.policy_id
LEFT JOIN claims AS c
    ON  c.policy_id         = py.policy_id
    AND c.date_last_renewal = py.date_last_renewal
GROUP BY p.risk_type
ORDER BY p.risk_type;

-- 11.3: View v_policy_year_detail: 1 row per policy-year with cohort fields,
--   claims (0 if none, via COALESCE), driver_age (age last birthday) and renewal_year.
-- Test: 105,555 rows | premium 33,344,038.88 | claims 16,208,741.37 (all match).

DROP VIEW IF EXISTS v_policy_year_detail;

CREATE VIEW v_policy_year_detail AS
SELECT
    py.policy_id,
    py.date_last_renewal,
    CAST(SUBSTR(py.date_last_renewal, 1, 4) AS INTEGER)                    AS renewal_year,
    py.premium_net,
    COALESCE(c.n_claims_year, 0)                                           AS n_claims,
    COALESCE(c.cost_claims_year, 0)                                        AS claims_cost,
    p.risk_type,
    p.area_urban,
    p.distribution_channel,
    p.payment_half_yearly,
    p.second_driver,
    p.vehicle_fuel_type,
    CAST((julianday(py.date_last_renewal) - julianday(ph.date_birth)) / 365.25 AS INTEGER)
                                                                           AS driver_age
FROM policy_years AS py
JOIN policies      AS p  ON p.policy_id        = py.policy_id
JOIN policyholders AS ph ON ph.policyholder_id = p.policyholder_id
LEFT JOIN claims   AS c
    ON  c.policy_id         = py.policy_id
    AND c.date_last_renewal = py.date_last_renewal;
	
-- 11.3 test: the view reproduces the source totals.
-- Result: 105,555 | 33,344,038.88 | 16,208,741.37 (exact match).
SELECT COUNT(*) AS n_rows, ROUND(SUM(premium_net), 2) AS premium, ROUND(SUM(claims_cost), 2) AS claims_cost
FROM v_policy_year_detail;

-- 11.4: Loss ratio by driver age band (CASE WHEN banding on driver_age from the view)
-- Result (LR%): 18-24 54.5 | 25-34 59.7 | 35-44 50.8 | 45-54 48.5 | 55-64 40.8
--               | 65-74 36.2 | 75+ 22.3
-- Frequency falls with age (0.522 -> 0.199); severity also highest for young drivers.
-- 25-34: premium drops 26% vs 18-24 but frequency only 17% -> underpriced, worst LR.
-- Cross-subsidy: older drivers profitable, 25-34 loss-making. Flag for rate review.
-- Caveat: one-way analysis; confirm with multivariate model (GLM).
-- 45-54 frequency bump (0.441): possibly young second drivers in household.
SELECT
    CASE
        WHEN driver_age < 25 THEN '18-24'
        WHEN driver_age < 35 THEN '25-34'
        WHEN driver_age < 45 THEN '35-44'
        WHEN driver_age < 55 THEN '45-54'
        WHEN driver_age < 65 THEN '55-64'
        WHEN driver_age < 75 THEN '65-74'
        ELSE '75+'
    END                                                         AS age_band,
    COUNT(*)                                                    AS n_policy_years,
    SUM(n_claims)                                               AS n_claims,
    ROUND(AVG(premium_net), 2)                                  AS avg_premium,
    ROUND(1.0 * SUM(n_claims) / COUNT(*), 4)                    AS claim_frequency,
    ROUND(SUM(claims_cost) / NULLIF(SUM(n_claims), 0), 2)       AS avg_severity,
    ROUND(100.0 * SUM(claims_cost) / SUM(premium_net), 1)       AS loss_ratio_pct
FROM v_policy_year_detail
GROUP BY age_band
ORDER BY age_band;

-- 11.5: One-way loss ratios for binary factors, stacked with UNION ALL
-- Result (freq | LR%):
--   Rural 0.373 | 47.1    Urban 0.453 | 52.4
--   Agent 0.366 | 44.3    Broker 0.430 | 53.4
--   Annual 0.310 | 41.2   Half-yearly 0.575 | 61.2   <- largest gap
--   2nd driver No 0.381 | 47.5   Yes 0.490 | 55.5
-- Each factor sums to 105,555 policy-years.
-- Notes: 2nd driver supports the 45-54 frequency bump hypothesis (young household drivers).
--   Broker gap may be wider on a full-cost basis if commissions are higher (premium is net).

SELECT 'Area' AS factor,
       CASE area_urban WHEN 0 THEN 'Rural' ELSE 'Urban' END AS level,
       COUNT(*) AS n_policy_years, SUM(n_claims) AS n_claims,
       ROUND(1.0 * SUM(n_claims) / COUNT(*), 4) AS claim_frequency,
       ROUND(100.0 * SUM(claims_cost) / SUM(premium_net), 1) AS loss_ratio_pct
FROM v_policy_year_detail
GROUP BY area_urban

UNION ALL

SELECT 'Channel',
       CASE distribution_channel WHEN 0 THEN 'Agent' ELSE 'Broker' END,
       COUNT(*), SUM(n_claims),
       ROUND(1.0 * SUM(n_claims) / COUNT(*), 4),
       ROUND(100.0 * SUM(claims_cost) / SUM(premium_net), 1)
FROM v_policy_year_detail
GROUP BY distribution_channel

UNION ALL

SELECT 'Payment',
       CASE payment_half_yearly WHEN 0 THEN 'Annual' ELSE 'Half-yearly' END,
       COUNT(*), SUM(n_claims),
       ROUND(1.0 * SUM(n_claims) / COUNT(*), 4),
       ROUND(100.0 * SUM(claims_cost) / SUM(premium_net), 1)
FROM v_policy_year_detail
GROUP BY payment_half_yearly

UNION ALL

SELECT 'Second driver',
       CASE second_driver WHEN 0 THEN 'No' ELSE 'Yes' END,
       COUNT(*), SUM(n_claims),
       ROUND(1.0 * SUM(n_claims) / COUNT(*), 4),
       ROUND(100.0 * SUM(claims_cost) / SUM(premium_net), 1)
FROM v_policy_year_detail
GROUP BY second_driver;

-- 11.5b: Sanity check on payment result: premium basis and age confounding
-- Result: avg premium Annual 291.84 | Half-yearly 367.19 (same annual basis, not per instalment)
--   avg driver age Annual 48.0 | Half-yearly 44.4
-- Conclusion: LR gap is REAL. Half-yearly payers pay +26% premium but have +85% frequency
--   -> premium loading too small. Age difference (3.6 yrs) explains little of the gap.
--   Payment method is a strong risk signal; flag for pricing review (confirm in GLM).
SELECT
    CASE payment_half_yearly WHEN 0 THEN 'Annual' ELSE 'Half-yearly' END AS payment,
    ROUND(AVG(premium_net), 2) AS avg_premium,
    ROUND(AVG(driver_age), 1)  AS avg_driver_age
FROM v_policy_year_detail
GROUP BY payment_half_yearly;

-- 11.6: Two-way analysis: age band x second driver (CTE for age_band, pivot via
--   conditional aggregation SUM(CASE WHEN ... END))
-- Result: share with 2nd driver peaks at 45-54 (19.2%) and 55-64 (17.5%) vs 6-9% elsewhere.
--   45-54 with 2nd driver: freq 0.541 (2,820 claims, credible). Without: 0.417.
-- Conclusion: hypothesis PARTLY supported. Higher 2nd-driver share explains ~1/3 of the
--   45-54 bump; both sub-groups also claim more. 2nd driver adds ~+0.1 freq in most bands.
-- Limitation: second driver's age not in data. 18-24 and 75+ cells not credible (<50 claims).
WITH banded AS (
    SELECT
        *,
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
SELECT
    age_band,
    ROUND(100.0 * SUM(second_driver = 1) / COUNT(*), 1)                     AS pct_with_2nd,
    ROUND(1.0 * SUM(CASE WHEN second_driver = 0 THEN n_claims END)
              / SUM(second_driver = 0), 4)                                  AS freq_no_2nd,
    ROUND(1.0 * SUM(CASE WHEN second_driver = 1 THEN n_claims END)
              / SUM(second_driver = 1), 4)                                  AS freq_with_2nd,
    SUM(CASE WHEN second_driver = 1 THEN n_claims END)                      AS claims_with_2nd
FROM banded
GROUP BY age_band
ORDER BY age_band;