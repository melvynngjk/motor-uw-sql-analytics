-- =========================================================
-- 02_profiling.sql: Data quality profile of stg_motor_raw
-- 105,555 rows | 53,502 contracts | 30 columns (all TEXT)
-- =========================================================
-- ISSUE                          COLUMN                ROWS    ACTION (Step 8)
-- Blank (NULL), legitimate       Date_lapse            70,408  Keep NULL (= not lapsed)
-- Text 'NA' as missing           Length                10,329  Convert to NULL
-- Text 'NA' as missing           Type_fuel              1,764  Convert to NULL
-- Excel date damage on value 0   Distribution_channel   3,416  Recode to 0 (verified 7.3d)
-- Dates stored as DD/MM/YYYY     6 date columns        all     Convert to YYYY-MM-DD
-- Numbers stored as TEXT         23 number columns     all     Convert to INTEGER / REAL
-- Duplicates (ID + renewal)      -                     0       None needed
-- Plausibility (ages, zeros,     various               TBC     Check after conversion
--   date order)
-- =========================================================

-- =========================================================
-- 7.1 MISSING VALUES (blanks)
-- =========================================================

-- 7.1a: Are blanks stored as NULL or empty string ''?
-- Result: Date_lapse has 70,408 NULL and 0 ''. Import stores blanks as NULL,
-- so later checks only need IS NULL.
SELECT
    SUM(CASE WHEN Date_lapse IS NULL THEN 1 ELSE 0 END) AS n_null,
    SUM(CASE WHEN Date_lapse = ''    THEN 1 ELSE 0 END) AS n_empty
FROM stg_motor_raw;

-- 7.1b: NULL count per column (COUNT(*) - COUNT(col) = number of NULLs)
-- Result: All columns 0 except Date_lapse (70,408).
-- Date_lapse NULL = contract has not lapsed. Legitimate, NOT to be filled.
SELECT
    COUNT(*) - COUNT(ID)                  AS ID,
    COUNT(*) - COUNT(Date_start_contract) AS Date_start_contract,
    COUNT(*) - COUNT(Date_last_renewal)   AS Date_last_renewal,
    COUNT(*) - COUNT(Date_next_renewal)   AS Date_next_renewal,
	COUNT(*) - COUNT(Date_birth)          AS Date_birth,
	COUNT(*) - COUNT(Date_driving_licence) AS Date_driving_licence,
	COUNT(*) - COUNT(Distribution_channel) AS Distribution_channel,
	COUNT(*) - COUNT(Seniority)           AS Seniority,
	COUNT(*) - COUNT(Policies_in_force)   AS Policies_in_force,
	COUNT(*) - COUNT(Max_policies)        AS Max_policies,
	COUNT(*) - COUNT(Max_products)        AS Max_products,
	COUNT(*) - COUNT(Lapse)               AS Lapse,
	COUNT(*) - COUNT(Date_lapse)          AS Date_lapse,
	COUNT(*) - COUNT(Payment)             AS Payment,
	COUNT(*) - COUNT(Premium)             AS Premium,
	COUNT(*) - COUNT(Cost_claims_year)    AS Cost_claims_year,
	COUNT(*) - COUNT(N_claims_year)       AS N_claims_year,
	COUNT(*) - COUNT(N_claims_history)    AS N_claims_history,
	COUNT(*) - COUNT(R_Claims_history)    AS R_Claims_history,
	COUNT(*) - COUNT(Type_risk)           AS Type_risk,
	COUNT(*) - COUNT(Area)                AS Area,
	COUNT(*) - COUNT(Second_driver)       AS Second_driver,
	COUNT(*) - COUNT(Year_matriculation)  AS Year_matriculation,
	COUNT(*) - COUNT(Power)               AS Power,
	COUNT(*) - COUNT(Cylinder_capacity)   AS Cylinder_capacity,
	COUNT(*) - COUNT(Value_vehicle)       AS Value_vehicle,
	COUNT(*) - COUNT(N_doors)             AS N_doors,
	COUNT(*) - COUNT(Type_fuel)           AS Type_fuel,
	COUNT(*) - COUNT(Length)              AS Length,
	COUNT(*) - COUNT(Weight)              AS Weight	
FROM stg_motor_raw;

-- 7.2: Count of literal 'NA' text per column (SQLite: TRUE = 1, so SUM counts matches)
-- Result: All columns 0 except:
--   Type_fuel  1,764  (~1.7% of rows)
--   Length    10,329  (~9.8% of rows)
-- 'NA' is TEXT, so the NULL check in 7.1b could not see it.
-- Plan for cleaning: convert 'NA' to NULL (true missing), do not guess values.
SELECT
    SUM(ID = 'NA')                   AS ID,
    SUM(Date_start_contract = 'NA')  AS Date_start_contract,
    SUM(Date_last_renewal = 'NA')    AS Date_last_renewal,
    SUM(Date_next_renewal = 'NA')    AS Date_next_renewal,
	SUM(Date_birth = 'NA')           AS Date_birth,
	SUM(Date_driving_licence = 'NA') AS Date_driving_licence,
	SUM(Distribution_channel = 'NA') AS Distribution_channel,
	SUM(Seniority = 'NA')            AS Seniority,
	SUM(Policies_in_force = 'NA')    AS Policies_in_force,
	SUM(Max_policies = 'NA')         AS Max_policies,
	SUM(Max_products = 'NA')         AS Max_products,
	SUM(Lapse = 'NA')                AS Lapse,
	SUM(Date_lapse = 'NA')           AS Date_lapse,
	SUM(Payment = 'NA')              AS Payment,
	SUM(Premium = 'NA')              AS Premium,
	SUM(Cost_claims_year = 'NA')     AS Cost_claims_year,
	SUM(N_claims_year = 'NA')        AS N_claims_year,
	SUM(N_claims_history = 'NA')     AS N_claims_history,
	SUM(R_Claims_history = 'NA')     AS R_Claims_history,
	SUM(Type_risk = 'NA')            AS Type_risk,
	SUM(Area = 'NA')                 AS Area,
	SUM(Second_driver = 'NA')        AS Second_driver,
	SUM(Year_matriculation = 'NA')   AS Year_matriculation,
	SUM(Power = 'NA')                AS Power,
	SUM(Cylinder_capacity = 'NA')    AS Cylinder_capacity,
	SUM(Value_vehicle = 'NA')        AS Value_vehicle,
	SUM(N_doors = 'NA')              AS N_doors,
	SUM(Type_fuel = 'NA')            AS Type_fuel,
	SUM(Length = 'NA')               AS Length,
	SUM(Weight = 'NA')               AS Weight	
FROM stg_motor_raw;

-- 7.2b: Distinct values in Type_fuel (only text column; not covered by 7.3/7.4)
-- Result: D 64,998 | P 38,793 | NA 1,764. Total 105,555.
-- No other variants (case, spaces). Only 'NA' needs cleaning (-> NULL).
SELECT Type_fuel, COUNT(*) AS n_rows
FROM stg_motor_raw
GROUP BY Type_fuel
ORDER BY n_rows DESC;

-- =========================================================
-- 7.3 NON-NUMERIC VALUES IN NUMBER COLUMNS
-- =========================================================

-- 7.3a/b: Values containing any character other than digits or '.'
-- GLOB '*[^0-9.]*' = "contains at least one forbidden character"
-- Result: All 23 number columns 0, except:
--   Length               10,329 (the known 'NA' values)
--   Distribution_channel  3,416 (new)
SELECT
    SUM(ID GLOB '*[^0-9.]*')                   AS ID,
	SUM(Distribution_channel GLOB '*[^0-9.]*') AS Distribution_channel,
	SUM(Seniority GLOB '*[^0-9.]*')            AS Seniority,
	SUM(Policies_in_force GLOB '*[^0-9.]*')    AS Policies_in_force,
	SUM(Max_policies GLOB '*[^0-9.]*')         AS Max_policies,
	SUM(Max_products GLOB '*[^0-9.]*')         AS Max_products,
	SUM(Lapse GLOB '*[^0-9.]*')                AS Lapse,
	SUM(Payment GLOB '*[^0-9.]*')              AS Payment,
	SUM(Premium GLOB '*[^0-9.]*')              AS Premium,
	SUM(Cost_claims_year GLOB '*[^0-9.]*')     AS Cost_claims_year,
	SUM(N_claims_year GLOB '*[^0-9.]*')        AS N_claims_year,
	SUM(N_claims_history GLOB '*[^0-9.]*')     AS N_claims_history,
	SUM(R_Claims_history GLOB '*[^0-9.]*')     AS R_Claims_history,
	SUM(Type_risk GLOB '*[^0-9.]*')            AS Type_risk,
	SUM(Area GLOB '*[^0-9.]*')                 AS Area,
	SUM(Second_driver GLOB '*[^0-9.]*')        AS Second_driver,
	SUM(Year_matriculation GLOB '*[^0-9.]*')   AS Year_matriculation,
	SUM(Power GLOB '*[^0-9.]*')                AS Power,
	SUM(Cylinder_capacity GLOB '*[^0-9.]*')    AS Cylinder_capacity,
	SUM(Value_vehicle GLOB '*[^0-9.]*')        AS Value_vehicle,
	SUM(N_doors GLOB '*[^0-9.]*')              AS N_doors,
	SUM(Length GLOB '*[^0-9.]*')               AS Length,
	SUM(Weight GLOB '*[^0-9.]*')               AS Weight	
FROM stg_motor_raw;

-- 7.3c: Distinct values in Distribution_channel
-- Result: 0 = 54,501 | 1 = 47,638 | '00/01/1900' = 3,416. Total 105,555.
-- '00/01/1900' is Excel damage: the number 0 formatted as a date (Excel day 0).
SELECT Distribution_channel, COUNT(*) AS n_rows
FROM stg_motor_raw
GROUP BY Distribution_channel
ORDER BY n_rows DESC;

-- 7.3d: Other rows of the damaged contracts (subquery with WHERE ID IN)
-- Result: clean rows show only 0 (2,392 rows), never 1.
-- Conclusion: recode '00/01/1900' -> 0 (Agent) during cleaning.
SELECT Distribution_channel, COUNT(*) AS n_rows
FROM stg_motor_raw
WHERE ID IN (
    SELECT ID
    FROM stg_motor_raw
    WHERE Distribution_channel = '00/01/1900'
)
GROUP BY Distribution_channel;

-- 7.4a: Date values not matching DD/MM/YYYY shape
-- Result: 0 in all 6 date columns (Date_lapse NULLs are ignored, as intended).
SELECT
    SUM(Date_start_contract NOT GLOB '[0-9][0-9]/[0-9][0-9]/[0-9][0-9][0-9][0-9]') AS Date_start_contract,
	SUM(Date_last_renewal NOT GLOB '[0-9][0-9]/[0-9][0-9]/[0-9][0-9][0-9][0-9]') AS Date_last_renewal,
	SUM(Date_next_renewal NOT GLOB '[0-9][0-9]/[0-9][0-9]/[0-9][0-9][0-9][0-9]') AS Date_next_renewal,
	SUM(Date_birth NOT GLOB '[0-9][0-9]/[0-9][0-9]/[0-9][0-9][0-9][0-9]') AS Date_birth,
	SUM(Date_driving_licence NOT GLOB '[0-9][0-9]/[0-9][0-9]/[0-9][0-9][0-9][0-9]') AS Date_driving_licence,
	SUM(Date_lapse NOT GLOB '[0-9][0-9]/[0-9][0-9]/[0-9][0-9][0-9][0-9]') AS Date_lapse
FROM stg_motor_raw;

-- 7.4b: Min and max year per date column (SUBSTR extracts YYYY from DD/MM/YYYY)
-- Result:
--   start_contract 1980-2018 | last_renewal 2015-2018 | next_renewal 2016-2019
--   birth 1918-2000          | licence 1942-2018      | lapse 2015-2019
-- Observation window = renewals 2015-2018. No '1900' Excel damage in dates.
-- Flags for later (after date conversion): very old (b.1918) and very young (b.2000)
-- policyholders; age at licence; start date vs last renewal order.
SELECT
    MIN(SUBSTR(Date_start_contract, 7, 4)) AS start_min_year,
    MAX(SUBSTR(Date_start_contract, 7, 4)) AS start_max_year,
	MIN(SUBSTR(Date_last_renewal, 7, 4)) AS last_renewal_min_year,
    MAX(SUBSTR(Date_last_renewal, 7, 4)) AS last_renewal_max_year,
	MIN(SUBSTR(Date_next_renewal, 7, 4)) AS next_renewal_min_year,
    MAX(SUBSTR(Date_next_renewal, 7, 4)) AS next_renewal_max_year,
	MIN(SUBSTR(Date_birth, 7, 4)) AS birth_min_year,
    MAX(SUBSTR(Date_birth, 7, 4)) AS birth_max_year,
	MIN(SUBSTR(Date_driving_licence, 7, 4)) AS licence_min_year,
    MAX(SUBSTR(Date_driving_licence, 7, 4)) AS licence_max_year,
	MIN(SUBSTR(Date_lapse, 7, 4)) AS lapse_min_year,
    MAX(SUBSTR(Date_lapse, 7, 4)) AS lapse_max_year
FROM stg_motor_raw;