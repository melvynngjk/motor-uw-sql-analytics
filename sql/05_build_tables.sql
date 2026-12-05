-- =========================================================
-- 05_build_tables.sql: Build and load normalised tables (Phase 4)
-- Source: stg_motor_clean | Design: 04_schema_design.sql
-- Build order: parents before children
--   policyholders -> policies -> policy_years -> claims
-- =========================================================
-- TABLE          ROWS     KEY / INTEGRITY RULES
-- policyholders  47,870   PK policyholder_id (auto-number); UNIQUE (birth, licence)
-- policies       53,502   PK policy_id (= original ID); FK -> policyholders
-- policy_years  105,555   PK (policy_id, date_last_renewal); FK -> policies;
--                         CHECK premium_net > 0
-- claims         19,646   PK = FK (policy_id, date_last_renewal) -> policy_years;
--                         CHECK n_claims_year > 0, cost_claims_year > 0
-- VERIFIED: counts match source; premium 33,344,038.88 and claims cost 16,208,741.37
--   reconcile to the cent; PRAGMA foreign_key_check returns 0 orphans.
-- =========================================================

-- Rerun safety: drop CHILDREN before PARENTS (reverse of build order),
-- otherwise foreign keys block the drop.
DROP TABLE IF EXISTS claims;
DROP TABLE IF EXISTS policy_years;
DROP TABLE IF EXISTS policies;
DROP TABLE IF EXISTS policyholders;

-- 10.1: Check foreign key enforcement (SQLite default is OFF; DB Browser turns it ON)
-- Result: 1 (ON)
PRAGMA foreign_keys;

-- 10.2: policyholders table. INTEGER PRIMARY KEY = auto-numbered surrogate key.
-- UNIQUE (date_birth, date_driving_licence) enforces one row per derived person (9.4).
CREATE TABLE policyholders (
    policyholder_id       INTEGER PRIMARY KEY,
    date_birth            TEXT NOT NULL,
    date_driving_licence  TEXT NOT NULL,
    UNIQUE (date_birth, date_driving_licence)
);

-- 10.3: Fill policyholders with DISTINCT birth + licence pairs.
-- ORDER BY makes policyholder_id reproducible on rebuild.
-- Result: 47,870 rows (matches 9.4a).
INSERT INTO policyholders (date_birth, date_driving_licence)
SELECT DISTINCT Date_birth, Date_driving_licence
FROM stg_motor_clean
ORDER BY Date_birth, Date_driving_licence;

-- 10.4: policies table (1 row per contract). policy_id keeps original ID for traceability.
-- FOREIGN KEY policyholder_id -> policyholders. NULLs allowed only where genuine (lapse, power, fuel, length).
CREATE TABLE policies (
    policy_id                INTEGER PRIMARY KEY,
    policyholder_id          INTEGER NOT NULL,
    date_start_contract      TEXT    NOT NULL,
    date_lapse               TEXT,
    distribution_channel     INTEGER,
    payment_half_yearly      INTEGER,
    seniority_years          INTEGER,
    max_policies             INTEGER,
    max_products             INTEGER,
    risk_type                INTEGER,
    area_urban               INTEGER,
    second_driver            INTEGER,
    vehicle_year_registered  INTEGER,
    vehicle_power_hp         INTEGER,
    vehicle_cylinder_cc      INTEGER,
    vehicle_value            REAL,
    vehicle_doors            INTEGER,
    vehicle_fuel_type        TEXT,
    vehicle_length_m         REAL,
    vehicle_weight_kg        INTEGER,
    n_claims_history         INTEGER,
    r_claims_history         REAL,
    FOREIGN KEY (policyholder_id) REFERENCES policyholders (policyholder_id)
);

-- 10.5a: Preview JOIN lookup of policyholder_id (match on birth + licence dates)
-- Result: IDs 1 and 2 both map to policyholder 6803 (same person, 2 contracts).
SELECT s.ID, s.Date_birth, s.Date_driving_licence, p.policyholder_id
FROM stg_motor_clean AS s
JOIN policyholders AS p
    ON  p.date_birth           = s.Date_birth
    AND p.date_driving_licence = s.Date_driving_licence
LIMIT 6;

-- 10.5b: Fill policies (1 row per contract) via JOIN lookup of policyholder_id.
-- SELECT DISTINCT on contract-level columns only collapses yearly rows (valid per 9.2b).
-- Result: 53,502 rows (matches 6.2). No PK violations.
INSERT INTO policies
SELECT DISTINCT
    s.ID,
    p.policyholder_id,
    s.Date_start_contract,
    s.Date_lapse,
    s.Distribution_channel,
    s.Payment,
    s.Seniority,
    s.Max_policies,
    s.Max_products,
    s.Type_risk,
    s.Area,
    s.Second_driver,
    s.Year_matriculation,
    s.Power,
    s.Cylinder_capacity,
    s.Value_vehicle,
    s.N_doors,
    s.Type_fuel,
    s.Length,
    s.Weight,
    s.N_claims_history,
    s.R_Claims_history
FROM stg_motor_clean AS s
JOIN policyholders AS p
    ON  p.date_birth           = s.Date_birth
    AND p.date_driving_licence = s.Date_driving_licence;

-- 10.6: policy_years table (1 row per contract-year).
-- PK (policy_id, date_last_renewal); policy_id also FK -> policies.
-- CHECK (premium_net > 0) protects the loss ratio denominator.	
CREATE TABLE policy_years (
    policy_id           INTEGER NOT NULL,
    date_last_renewal   TEXT    NOT NULL,
    date_next_renewal   TEXT    NOT NULL,
    premium_net         REAL    NOT NULL CHECK (premium_net > 0),
    policies_in_force   INTEGER,
    n_lapses            INTEGER,
    PRIMARY KEY (policy_id, date_last_renewal),
    FOREIGN KEY (policy_id) REFERENCES policies (policy_id)
);

-- 10.7: Fill policy_years directly from stg_motor_clean (already 1 row per policy-year).
-- Result: 105,555 rows. All passed PK, FK -> policies, and CHECK premium_net > 0.
INSERT INTO policy_years
SELECT
    ID,
    Date_last_renewal,
    Date_next_renewal,
    Premium,
    Policies_in_force,
    Lapse
FROM stg_motor_clean;

-- 10.8a: Define "policy-year with claims"
-- Result: count & cost 19,646 | count no cost 0 | cost no count 0 | no claims 85,909
--         (total 105,555) | negative cost 0.
-- Count and cost always agree -> claims = policy-years with N_claims_year > 0 (18.6%).
-- Note: no zero-cost claims exist; dataset likely counts only claims with payment.
SELECT
    SUM(N_claims_year > 0 AND Cost_claims_year > 0)  AS count_and_cost,
    SUM(N_claims_year > 0 AND Cost_claims_year = 0)  AS count_no_cost,
    SUM(N_claims_year = 0 AND Cost_claims_year > 0)  AS cost_no_count,
    SUM(N_claims_year = 0 AND Cost_claims_year = 0)  AS no_claims,
    SUM(Cost_claims_year < 0)                        AS negative_cost
FROM stg_motor_clean;

-- 10.8b: claims table (1 row per policy-year WITH claims).
-- Composite FK (policy_id, date_last_renewal) -> policy_years: points to exactly one year.
-- CHECKs enforce n_claims_year > 0 and cost_claims_year > 0 (per 10.8a evidence).
CREATE TABLE claims (
    policy_id           INTEGER NOT NULL,
    date_last_renewal   TEXT    NOT NULL,
    n_claims_year       INTEGER NOT NULL CHECK (n_claims_year > 0),
    cost_claims_year    REAL    NOT NULL CHECK (cost_claims_year > 0),
    PRIMARY KEY (policy_id, date_last_renewal),
    FOREIGN KEY (policy_id, date_last_renewal)
        REFERENCES policy_years (policy_id, date_last_renewal)
);

-- 10.8c: Fill claims with policy-years where N_claims_year > 0.
-- Result: 19,646 rows (matches 10.8a). All passed PK, composite FK and CHECKs.
INSERT INTO claims
SELECT
    ID,
    Date_last_renewal,
    N_claims_year,
    Cost_claims_year
FROM stg_motor_clean
WHERE N_claims_year > 0;

-- 10.9a: Final reconciliation (scalar subqueries)
-- Result: policyholders 47,870 | policies 53,502 | policy_years 105,555 | claims 19,646
--   Premium total 33,344,038.88 (new = old) | Claims cost total 16,208,741.37 (new = old)
-- Overall loss ratio preview: 48.6%
SELECT
    (SELECT COUNT(*) FROM policyholders)                    AS n_policyholders,
    (SELECT COUNT(*) FROM policies)                         AS n_policies,
    (SELECT COUNT(*) FROM policy_years)                     AS n_policy_years,
    (SELECT COUNT(*) FROM claims)                           AS n_claims,
    (SELECT ROUND(SUM(premium_net), 2)      FROM policy_years)    AS premium_new,
    (SELECT ROUND(SUM(Premium), 2)          FROM stg_motor_clean) AS premium_old,
    (SELECT ROUND(SUM(cost_claims_year), 2) FROM claims)          AS cost_new,
    (SELECT ROUND(SUM(Cost_claims_year), 2) FROM stg_motor_clean) AS cost_old;

-- 10.9b: Re-check every foreign key in the database
-- Result: 0 rows (no orphans). All links valid.	
PRAGMA foreign_key_check;