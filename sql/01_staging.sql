-- =========================================================
-- 01_staging.sql: Raw staging table and first checks (Phases 1-2)
-- Source: "Dataset of an actual motor vehicle insurance portfolio"
--   Segura-Gisbert, Lledo & Pavia (2024), Mendeley Data, DOI 10.17632/5cxyb5fp4f.2
-- =========================================================
-- DESIGN
--   stg_motor_raw: 30 columns, ALL TEXT, no keys or constraints.
--   Purpose: receive the CSV exactly as delivered, so no value is altered or hidden
--   on import. Cleaning happens later (03_cleaning.sql).
-- IMPORT (manual step in DB Browser for SQLite)
--   File > Import > Table from CSV file
--   Separator ';' | Column names in first line: ticked | Trim fields: OFF
--   Import into existing table stg_motor_raw, then Write Changes.
--   Check Table name = stg_motor_raw (DB Browser defaults to the CSV file name).
-- CHECKS
--   6.1 Total rows: 105,555
--   6.2 Distinct contracts (ID): 53,502 (~1.97 rows per contract)
--   6.3 Duplicates on (ID + Date_last_renewal): none
-- KEY FACT
--   One row = one contract-year. ID identifies a contract, not a person.
-- =========================================================

-- Phase 2: Staging table (all TEXT, see header).

-- Rerun safety: removes the old staging table. NOTE: the CSV import is a manual step
-- (File > Import > Table from CSV; separator ';'; header row ticked; Trim fields OFF).
-- After running this file, re-import the CSV before running 02 onwards.
DROP TABLE IF EXISTS stg_motor_raw;

CREATE TABLE stg_motor_raw (
    ID                    TEXT,
    Date_start_contract   TEXT,
    Date_last_renewal     TEXT,
	Date_next_renewal     TEXT,
	Date_birth            TEXT,
	Date_driving_licence  TEXT,
	Distribution_channel  TEXT,
	Seniority             TEXT,
	Policies_in_force     TEXT,
	Max_policies          TEXT,
	Max_products          TEXT,
	Lapse                 TEXT,
	Date_lapse            TEXT,
	Payment               TEXT,
	Premium               TEXT,
	Cost_claims_year      TEXT,
	N_claims_year         TEXT,
	N_claims_history      TEXT,
	R_Claims_history      TEXT,
	Type_risk             TEXT,
	Area                  TEXT,
	Second_driver         TEXT,
	Year_matriculation    TEXT,
	Power                 TEXT,
	Cylinder_capacity     TEXT,
	Value_vehicle         TEXT,
	N_doors               TEXT,
	Type_fuel             TEXT,
	Length                TEXT,
	Weight                TEXT
	);
	
-- Run the checks below after importing the CSV.

-- 6.1: Total rows. Result: 105,555
SELECT COUNT(*) AS n_rows
FROM stg_motor_raw;

-- 6.2: Distinct contracts. Result: 53,502 (~1.97 rows per contract)
SELECT COUNT(DISTINCT ID) AS n_contracts
FROM stg_motor_raw;

-- 6.3: Duplicates on ID + Date_last_renewal (GROUP BY + HAVING). Result: none (0 rows)
SELECT ID, Date_last_renewal, COUNT(*) AS n_rows
FROM stg_motor_raw
GROUP BY ID, Date_last_renewal
HAVING COUNT(*) > 1;
