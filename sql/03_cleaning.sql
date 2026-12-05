-- =========================================================
-- 03_cleaning.sql: Build stg_motor_clean from stg_motor_raw
-- =========================================================
-- FIXES APPLIED
--   Dates (6 cols)         DD/MM/YYYY text -> YYYY-MM-DD (SUBSTR + ||)
--   Length, Type_fuel      'NA' -> NULL (NULLIF)
--   Distribution_channel   '00/01/1900' -> 0 (CASE WHEN; evidence 7.3d)
--   Number columns         TEXT -> INTEGER (18) / REAL (5), types chosen from evidence (8.5a)
--   Power                  0 -> NULL (disguised missing, same rows as Type_fuel NULL)
--   PRIMARY KEY            (ID, Date_last_renewal)
-- VERIFIED
--   105,555 rows | 53,502 contracts | NULL counts reconcile | all dates real calendar dates
-- KEPT AS-IS (explained, not errors)
--   68 rows start after last renewal (mid-year contracts, inherited anniversary)
--   31 rows licence after renewal (licence date overwritten by later licence)
--   17 policy-years aged 90+ | N_doors = 0 for motorbikes/agricultural
-- =========================================================

-- Rerun safety: rebuild the clean table from scratch.
DROP TABLE IF EXISTS stg_motor_clean;

-- 8.1: Preview pattern. Raw vs cleaned side by side, typeof() proves the type.
-- Result: ID converts text -> integer correctly.
SELECT
    ID                    AS raw_id,
    CAST(ID AS INTEGER)   AS clean_id,
    typeof(ID)                  AS raw_type,
    typeof(CAST(ID AS INTEGER)) AS clean_type
FROM stg_motor_raw
LIMIT 5;

-- 8.2: Date conversion DD/MM/YYYY -> YYYY-MM-DD (SUBSTR to cut, || to glue)
-- SQLite has no DATE type; ISO text YYYY-MM-DD is the standard and works with date functions.
-- Result: 15/04/1956 -> 1956-04-15. Same expression will be used for all 6 date columns.
SELECT
    Date_birth AS raw_birth,
    SUBSTR(Date_birth, 7, 4) || '-' ||
    SUBSTR(Date_birth, 4, 2) || '-' ||
    SUBSTR(Date_birth, 1, 2) AS clean_birth
FROM stg_motor_raw
LIMIT 5;

-- 8.3: 'NA' -> NULL using NULLIF(col, 'NA') for Length and Type_fuel
-- Result: NA rows become NULL; real values (e.g. 3.999) unchanged.
SELECT
    Length                 AS raw_length,
    NULLIF(Length, 'NA')   AS clean_length,
    Type_fuel              AS raw_fuel,
    NULLIF(Type_fuel, 'NA') AS clean_fuel
FROM stg_motor_raw
LIMIT 10;

-- 8.4: Recode Distribution_channel. '00/01/1900' -> 0 (evidence: 7.3d), others CAST to INTEGER.
-- Preview via GROUP BY verifies all rows: 0->0 (54,501) | 00/01/1900->0 (3,416) | 1->1 (47,638)
SELECT
    Distribution_channel AS raw_channel,
    CASE
        WHEN Distribution_channel = '00/01/1900' THEN 0
        ELSE CAST(Distribution_channel AS INTEGER)
    END AS clean_channel,
    COUNT(*) AS n_rows
FROM stg_motor_raw
GROUP BY Distribution_channel;

-- 8.5a: Which number columns contain decimals? (decides INTEGER vs REAL)
-- CAST to INTEGER silently truncates decimals, so type must be chosen from evidence.
-- Result: REAL -> Premium (104,455), Cost_claims_year (17,492), R_Claims_history (47,476),
--                 Value_vehicle (30,988), Length (95,086)
--         INTEGER -> remaining 18 number columns (0 decimals found)
SELECT
    SUM(ID LIKE '%.%')                   AS ID,
	SUM(Distribution_channel LIKE '%.%') AS Distribution_channel,
	SUM(Seniority LIKE '%.%')            AS Seniority,
	SUM(Policies_in_force LIKE '%.%')    AS Policies_in_force,
	SUM(Max_policies LIKE '%.%')         AS Max_policies,
	SUM(Max_products LIKE '%.%')         AS Max_products,
	SUM(Lapse LIKE '%.%')                AS Lapse,
	SUM(Payment LIKE '%.%')              AS Payment,
	SUM(Premium LIKE '%.%')              AS Premium,
	SUM(Cost_claims_year LIKE '%.%')     AS Cost_claims_year,
	SUM(N_claims_year LIKE '%.%')        AS N_claims_year,
	SUM(N_claims_history LIKE '%.%')     AS N_claims_history,
	SUM(R_Claims_history LIKE '%.%')     AS R_Claims_history,
	SUM(Type_risk LIKE '%.%')            AS Type_risk,
	SUM(Area LIKE '%.%')                 AS Area,
	SUM(Second_driver LIKE '%.%')        AS Second_driver,
	SUM(Year_matriculation LIKE '%.%')   AS Year_matriculation,
	SUM(Power LIKE '%.%')                AS Power,
	SUM(Cylinder_capacity LIKE '%.%')    AS Cylinder_capacity,
	SUM(Value_vehicle LIKE '%.%')        AS Value_vehicle,
	SUM(N_doors LIKE '%.%')              AS N_doors,
	SUM(Length LIKE '%.%')               AS Length,
	SUM(Weight LIKE '%.%')               AS Weight	
FROM stg_motor_raw;

-- 8.5b: Clean table with explicit types (chosen from 8.5a evidence).
-- Composite PRIMARY KEY (ID, Date_last_renewal) enforces the uniqueness proven in 6.3.
CREATE TABLE stg_motor_clean (
    ID                    INTEGER,
    Date_start_contract   TEXT,
    Date_last_renewal     TEXT,
	Date_next_renewal     TEXT,
	Date_birth            TEXT,
	Date_driving_licence  TEXT,
	Distribution_channel  INTEGER,
	Seniority             INTEGER,
	Policies_in_force     INTEGER,
	Max_policies          INTEGER,
	Max_products          INTEGER,
	Lapse                 INTEGER,
	Date_lapse            TEXT,
	Payment               INTEGER,
	Premium               REAL,
	Cost_claims_year      REAL,
	N_claims_year         INTEGER,
	N_claims_history      INTEGER,
	R_Claims_history      REAL,
	Type_risk             INTEGER,
	Area                  INTEGER,
	Second_driver         INTEGER,
	Year_matriculation    INTEGER,
	Power                 INTEGER,
	Cylinder_capacity     INTEGER,
	Value_vehicle         REAL,
	N_doors               INTEGER,
	Type_fuel             TEXT,
	Length                REAL,
    Weight                INTEGER,
    PRIMARY KEY (ID, Date_last_renewal)
);

-- 8.5c: Fill clean table using the fixes previewed in 8.1-8.4.
-- Values go into columns by POSITION, so order must match CREATE TABLE exactly.
INSERT INTO stg_motor_clean
SELECT
    CAST(ID AS INTEGER),                                                                                                          -- ID
    SUBSTR(Date_start_contract, 7, 4)  || '-' || SUBSTR(Date_start_contract, 4, 2)  || '-' || SUBSTR(Date_start_contract, 1, 2),  -- Date_start_contract
    SUBSTR(Date_last_renewal, 7, 4)    || '-' || SUBSTR(Date_last_renewal, 4, 2)    || '-' || SUBSTR(Date_last_renewal, 1, 2),    -- Date_last_renewal
    SUBSTR(Date_next_renewal, 7, 4)    || '-' || SUBSTR(Date_next_renewal, 4, 2)    || '-' || SUBSTR(Date_next_renewal, 1, 2),    -- Date_next_renewal
    SUBSTR(Date_birth, 7, 4)           || '-' || SUBSTR(Date_birth, 4, 2)           || '-' || SUBSTR(Date_birth, 1, 2),           -- Date_birth
    SUBSTR(Date_driving_licence, 7, 4) || '-' || SUBSTR(Date_driving_licence, 4, 2) || '-' || SUBSTR(Date_driving_licence, 1, 2), -- Date_driving_licence
    CASE
        WHEN Distribution_channel = '00/01/1900' THEN 0
        ELSE CAST(Distribution_channel AS INTEGER)
    END,                                                                                                                          -- Distribution_channel
    CAST(Seniority AS INTEGER),                                                                                                   -- Seniority
    CAST(Policies_in_force AS INTEGER),                                                                                           -- Policies_in_force
    CAST(Max_policies AS INTEGER),                                                                                                -- Max_policies
    CAST(Max_products AS INTEGER),                                                                                                -- Max_products
    CAST(Lapse AS INTEGER),                                                                                                       -- Lapse
    SUBSTR(Date_lapse, 7, 4)           || '-' || SUBSTR(Date_lapse, 4, 2)           || '-' || SUBSTR(Date_lapse, 1, 2),           -- Date_lapse (NULL stays NULL)
    CAST(Payment AS INTEGER),                                                                                                     -- Payment
    CAST(Premium AS REAL),                                                                                                        -- Premium
    CAST(Cost_claims_year AS REAL),                                                                                               -- Cost_claims_year
    CAST(N_claims_year AS INTEGER),                                                                                               -- N_claims_year
    CAST(N_claims_history AS INTEGER),                                                                                            -- N_claims_history
    CAST(R_Claims_history AS REAL),                                                                                               -- R_Claims_history
    CAST(Type_risk AS INTEGER),                                                                                                   -- Type_risk
    CAST(Area AS INTEGER),                                                                                                        -- Area
    CAST(Second_driver AS INTEGER),                                                                                               -- Second_driver
    CAST(Year_matriculation AS INTEGER),                                                                                          -- Year_matriculation
    CAST(Power AS INTEGER),                                                                                                       -- Power
    CAST(Cylinder_capacity AS INTEGER),                                                                                           -- Cylinder_capacity
    CAST(Value_vehicle AS REAL),                                                                                                  -- Value_vehicle
    CAST(N_doors AS INTEGER),                                                                                                     -- N_doors
    NULLIF(Type_fuel, 'NA'),                                                                                                      -- Type_fuel
    CAST(NULLIF(Length, 'NA') AS REAL),                                                                                           -- Length
    CAST(Weight AS INTEGER)                                                                                                       -- Weight (no comma: last)
FROM stg_motor_raw;

-- 8.6a: Reconciliation of stg_motor_clean against Step 7 findings
-- Result: 105,555 rows | 53,502 contracts | Date_lapse NULL 70,408 | Type_fuel NULL 1,764
--         | Length NULL 10,329 | bad channel 0. All match Step 6-7 findings.
SELECT
    COUNT(*)                                  AS n_rows,
    COUNT(DISTINCT ID)                        AS n_contracts,
    COUNT(*) - COUNT(Date_lapse)              AS null_date_lapse,
    COUNT(*) - COUNT(Type_fuel)               AS null_type_fuel,
    COUNT(*) - COUNT(Length)                  AS null_length,
    SUM(Distribution_channel NOT IN (0, 1))   AS bad_channel
FROM stg_motor_clean;

-- 8.6b: Invalid calendar dates (date(col) IS NOT col flags dates that don't exist)
-- Result: 0 in all 6 date columns. Date_lapse NULLs correctly not flagged (IS NOT treats NULL = NULL).
SELECT
    SUM(date(Date_birth) IS NOT Date_birth) AS Date_birth,
	SUM(date(Date_driving_licence) IS NOT Date_driving_licence) AS Date_driving_licence,
	SUM(date(Date_lapse) IS NOT Date_lapse) AS Date_lapse,
	SUM(date(Date_last_renewal) IS NOT Date_last_renewal) AS Date_last_renewal,
	SUM(date(Date_next_renewal) IS NOT Date_next_renewal) AS Date_next_renewal,
	SUM(date(Date_start_contract) IS NOT Date_start_contract) AS Date_start_contract
FROM stg_motor_clean;

-- 8.7a: Age at last renewal = (julianday(renewal) - julianday(birth)) / 365.25
-- Result: min 18.1, max 98.5. No under-18s. Very old drivers plausible but checked in 8.7b.
SELECT
    MIN((julianday(Date_last_renewal) - julianday(Date_birth)) / 365.25) AS min_age_at_renewal,
    MAX((julianday(Date_last_renewal) - julianday(Date_birth)) / 365.25) AS max_age_at_renewal
FROM stg_motor_clean;

-- 8.7b: Very old drivers and age at licence
-- Result: 17 policy-years aged 90+ (0.016%, plausible, kept) | min age at licence 18.0
--         | 0 licensed under 18. No licence-before-birth errors.
SELECT
    SUM((julianday(Date_last_renewal)    - julianday(Date_birth)) / 365.25 >= 90) AS n_age_90_plus,
    ROUND(MIN((julianday(Date_driving_licence) - julianday(Date_birth)) / 365.25), 1) AS min_age_at_licence,
    SUM((julianday(Date_driving_licence) - julianday(Date_birth)) / 365.25 < 18) AS n_licence_under_18
FROM stg_motor_clean;

-- 8.7c: Date order logic checks (ISO text dates compare correctly with < and >)
-- Result: start_after_renewal 68 | next_not_plus_1yr 0 | lapse_before_start 0
--         | licence_after_renewal 31. Investigated in 8.7d onwards.
SELECT
    SUM(Date_start_contract  > Date_last_renewal)                 AS start_after_renewal,
    SUM(date(Date_last_renewal, '+1 year') IS NOT Date_next_renewal) AS next_not_plus_1yr,
    SUM(Date_lapse           < Date_start_contract)               AS lapse_before_start,
    SUM(Date_driving_licence > Date_last_renewal)                 AS licence_after_renewal
FROM stg_motor_clean;

-- 8.7d: Inspect rows where Date_start_contract > Date_last_renewal (first 15 of 68)
-- Result: gaps range from 1 day to ~4 months, never years. Start dates appear to fall
-- inside the policy year (between last and next renewal).
-- Theory: mid-year contracts (likely replacements) keeping an inherited renewal
-- anniversary. Tested in 8.7e.
SELECT ID, Date_start_contract, Date_last_renewal, Date_next_renewal, Date_lapse
FROM stg_motor_clean
WHERE Date_start_contract > Date_last_renewal
ORDER BY ID, Date_last_renewal
LIMIT 15;

-- 8.7e: Test: do all start-after-renewal rows start INSIDE the policy year?
-- Result: 68 of 68 start before Date_next_renewal.
-- Interpretation: mid-year contracts (likely replacements) keeping an inherited renewal
-- anniversary. Not errors -> rows KEPT. Caveat: true exposure < 1 year for these rows.
SELECT
    COUNT(*) AS n_start_after_renewal,
    SUM(Date_start_contract < Date_next_renewal) AS n_start_within_policy_year
FROM stg_motor_clean
WHERE Date_start_contract > Date_last_renewal;

-- 8.7f: Inspect rows where Date_driving_licence > Date_last_renewal (first 15 of 31)
-- Result: two groups:
--   Type_risk 1 (motorbike), age at licence 28-58: likely a later motorbike licence
--     overwriting the original (car licence B allows small motorbikes in Spain).
--   Type_risk 3 (car), age at licence 18-22: likely licence reissue date overwriting original.
-- Wider finding: start date, licence date, vehicle value etc. are SNAPSHOTS copied to all
-- years of a contract, not point-in-time history (dictionary confirms for Value_vehicle).
-- Decision: rows KEPT. In Phase 5, negative driving experience -> treat as NULL.
SELECT
    ID,
    Date_birth,
    Date_driving_licence,
    Date_last_renewal,
    ROUND((julianday(Date_driving_licence) - julianday(Date_birth)) / 365.25, 1) AS age_at_licence,
    Type_risk
FROM stg_motor_clean
WHERE Date_driving_licence > Date_last_renewal
ORDER BY ID, Date_last_renewal
LIMIT 15;

-- 8.7g: Disguised missing zeros / negatives
-- Result: Premium, Value_vehicle, Cylinder_capacity, Weight, Length: 0 (clean).
--         Power = 0: 1,764 rows | N_doors = 0: 9,274 rows. Investigated in 8.7h.
SELECT
    SUM(Premium           <= 0) AS premium_zero_or_neg,
    SUM(Value_vehicle     <= 0) AS value_zero_or_neg,
    SUM(Power             <= 0) AS power_zero_or_neg,
    SUM(Cylinder_capacity <= 0) AS cylinder_zero_or_neg,
    SUM(Weight            <= 0) AS weight_zero_or_neg,
    SUM(Length            <= 0) AS length_zero_or_neg,
    SUM(N_doors            = 0) AS doors_zero
FROM stg_motor_clean;

-- 8.7h: Zeros and missing values by Type_risk (1 moto, 2 van, 3 car, 4 agri)
-- Result:
--   N_doors = 0: all 8,502 motorbikes + 772 agricultural. Genuine -> KEPT as 0.
--   Power = 0 and Type_fuel NULL are the SAME 1,764 rows (1,645 moto + 119 agri).
--     Power 0 = disguised missing -> convert to NULL (8.7i).
--   Length NULL: moto 8,500/8,502, agri 828/851, car 743, van 258.
--     Length effectively not recorded for moto/agri; usable only for cars/vans.
SELECT
    Type_risk,
    COUNT(*)                                AS n_rows,
    SUM(N_doors = 0)                        AS doors_zero,
    SUM(Power = 0)                          AS power_zero,
    SUM(Type_fuel IS NULL)                  AS fuel_null,
    SUM(Power = 0 AND Type_fuel IS NULL)    AS power_zero_and_fuel_null,
    SUM(Length IS NULL)                     AS length_null
FROM stg_motor_clean
GROUP BY Type_risk
ORDER BY Type_risk;

-- 8.7i: Convert disguised missing Power = 0 to NULL (UPDATE with WHERE; count checked first)
-- Result: 1,764 rows affected, as expected from 8.7g/8.7h.
UPDATE stg_motor_clean
SET Power = NULL
WHERE Power = 0;

-- 8.7i check: Power zeros gone, now NULL
SELECT SUM(Power = 0) AS power_zero, COUNT(*) - COUNT(Power) AS power_null
FROM stg_motor_clean;