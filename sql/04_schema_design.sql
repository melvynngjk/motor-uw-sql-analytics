-- =========================================================
-- 04_schema_design.sql: Normalised schema design (Phase 4)
-- Evidence: 9.2b (which columns vary within a contract), 9.4 (policyholder key)
-- =========================================================
-- policyholders  (1 row per derived person, ~47,870)
--   policyholder_id PK (generated) | date_birth | date_driving_licence
--
-- policies  (1 row per contract, 53,502)
--   policy_id PK (= ID) | policyholder_id FK -> policyholders
--   date_start_contract | date_lapse | distribution_channel | payment_half_yearly
--   seniority_years | max_policies | max_products
--   risk_type | area_urban | second_driver
--   vehicle_year_registered | vehicle_power_hp | vehicle_cylinder_cc | vehicle_value
--   vehicle_doors | vehicle_fuel_type | vehicle_length_m | vehicle_weight_kg
--   n_claims_history | r_claims_history
--
-- policy_years  (1 row per contract-year, 105,555)
--   PK (policy_id, date_last_renewal) | policy_id FK -> policies
--   date_next_renewal | premium_net | policies_in_force | n_lapses
--
-- claims  (1 row per policy-year WITH claims)
--   PK (policy_id, date_last_renewal) | FK (policy_id, date_last_renewal) -> policy_years
--   n_claims_year | cost_claims_year
--
-- Relationships:
--   policyholders 1-<many policies 1-<many policy_years 1-<0..1 claims
-- Column check: 2 + 21 + 5 + 2 = 30 original columns, each in exactly one table.
-- =========================================================

-- 9.2a: Test: does a column change between years of the same contract?
-- Result: Date_birth varies in 0 contracts | Premium varies in 31,615 contracts.
SELECT
    SUM(n_birth   > 1) AS contracts_where_birth_varies,
    SUM(n_premium > 1) AS contracts_where_premium_varies
FROM (
    SELECT
        ID,
        COUNT(DISTINCT Date_birth) AS n_birth,
        COUNT(DISTINCT Premium)    AS n_premium
    FROM stg_motor_clean
    GROUP BY ID
);

-- 9.2b: Number of contracts where each column changes across years
-- COALESCE(col, 'missing') so a change from/to NULL is also detected
-- Result: only 5 columns vary within a contract:
--   Premium 31,615 | Lapse 12,192 | N_claims_year 11,678 | Cost_claims_year 11,662
--   | Policies_in_force 8,035. All other 22 columns: 0 (fixed per contract).
-- Notes: Seniority, N_claims_history, R_Claims_history are extraction snapshots
--   (leakage risk if used to predict yearly claims). Date_lapse = contract end date
--   copied to all years (explains ID 9).
SELECT
    SUM(Date_start_contract  > 1) AS Date_start_contract,
    SUM(Date_birth           > 1) AS Date_birth,
    SUM(Date_driving_licence > 1) AS Date_driving_licence,
    SUM(Distribution_channel > 1) AS Distribution_channel,
    SUM(Seniority            > 1) AS Seniority,
    SUM(Policies_in_force    > 1) AS Policies_in_force,
    SUM(Max_policies         > 1) AS Max_policies,
    SUM(Max_products         > 1) AS Max_products,
    SUM(Lapse                > 1) AS Lapse,
    SUM(Date_lapse           > 1) AS Date_lapse,
    SUM(Payment              > 1) AS Payment,
    SUM(Premium              > 1) AS Premium,
    SUM(Cost_claims_year     > 1) AS Cost_claims_year,
    SUM(N_claims_year        > 1) AS N_claims_year,
    SUM(N_claims_history     > 1) AS N_claims_history,
    SUM(R_Claims_history     > 1) AS R_Claims_history,
    SUM(Type_risk            > 1) AS Type_risk,
    SUM(Area                 > 1) AS Area,
    SUM(Second_driver        > 1) AS Second_driver,
    SUM(Year_matriculation   > 1) AS Year_matriculation,
    SUM(Power                > 1) AS Power,
    SUM(Cylinder_capacity    > 1) AS Cylinder_capacity,
    SUM(Value_vehicle        > 1) AS Value_vehicle,
    SUM(N_doors              > 1) AS N_doors,
    SUM(Type_fuel            > 1) AS Type_fuel,
    SUM(Length               > 1) AS Length,
    SUM(Weight               > 1) AS Weight
FROM (
    SELECT
        ID,
        COUNT(DISTINCT COALESCE(Date_start_contract,  'missing')) AS Date_start_contract,
        COUNT(DISTINCT COALESCE(Date_birth,           'missing')) AS Date_birth,
        COUNT(DISTINCT COALESCE(Date_driving_licence, 'missing')) AS Date_driving_licence,
        COUNT(DISTINCT COALESCE(Distribution_channel, 'missing')) AS Distribution_channel,
        COUNT(DISTINCT COALESCE(Seniority,            'missing')) AS Seniority,
        COUNT(DISTINCT COALESCE(Policies_in_force,    'missing')) AS Policies_in_force,
        COUNT(DISTINCT COALESCE(Max_policies,         'missing')) AS Max_policies,
        COUNT(DISTINCT COALESCE(Max_products,         'missing')) AS Max_products,
        COUNT(DISTINCT COALESCE(Lapse,                'missing')) AS Lapse,
        COUNT(DISTINCT COALESCE(Date_lapse,           'missing')) AS Date_lapse,
        COUNT(DISTINCT COALESCE(Payment,              'missing')) AS Payment,
        COUNT(DISTINCT COALESCE(Premium,              'missing')) AS Premium,
        COUNT(DISTINCT COALESCE(Cost_claims_year,     'missing')) AS Cost_claims_year,
        COUNT(DISTINCT COALESCE(N_claims_year,        'missing')) AS N_claims_year,
        COUNT(DISTINCT COALESCE(N_claims_history,     'missing')) AS N_claims_history,
        COUNT(DISTINCT COALESCE(R_Claims_history,     'missing')) AS R_Claims_history,
        COUNT(DISTINCT COALESCE(Type_risk,            'missing')) AS Type_risk,
        COUNT(DISTINCT COALESCE(Area,                 'missing')) AS Area,
        COUNT(DISTINCT COALESCE(Second_driver,        'missing')) AS Second_driver,
        COUNT(DISTINCT COALESCE(Year_matriculation,   'missing')) AS Year_matriculation,
        COUNT(DISTINCT COALESCE(Power,                'missing')) AS Power,
        COUNT(DISTINCT COALESCE(Cylinder_capacity,    'missing')) AS Cylinder_capacity,
        COUNT(DISTINCT COALESCE(Value_vehicle,        'missing')) AS Value_vehicle,
        COUNT(DISTINCT COALESCE(N_doors,              'missing')) AS N_doors,
        COUNT(DISTINCT COALESCE(Type_fuel,            'missing')) AS Type_fuel,
        COUNT(DISTINCT COALESCE(Length,               'missing')) AS Length,
        COUNT(DISTINCT COALESCE(Weight,               'missing')) AS Weight
    FROM stg_motor_clean
    GROUP BY ID
);

-- 9.3: Design decision: FOUR tables, based on 9.2b evidence
--   Policyholders  (1 row per person)        -- derived key, see 9.4
--   Policies       (1 row per contract, ID)  -- fixed contract + vehicle attributes
--   Policy_years   (1 row per ID + renewal)  -- premium and yearly counts
--   Claims         (1 row per policy-year WITH claims) -- 0 or 1 per policy-year
-- Relationships: Policyholders 1-<many Policies 1-<many Policy_years 1-<0..1 Claims

-- 9.4a: Test derived policyholder key (Date_birth + Date_driving_licence)
-- Result: 47,870 persons | 4,713 with 2+ contracts | conflicts among them:
--   Seniority 341 (~7%) | Max_policies 239 (~5%) | Max_products 60 (~1%)
-- Key mostly consistent. Conflicts investigated in 9.4b.
SELECT
    COUNT(*)                AS n_persons,
    SUM(n_contracts > 1)    AS persons_with_multiple_contracts,
    SUM(n_seniority > 1)    AS seniority_conflicts,
    SUM(n_max_policies > 1) AS max_policies_conflicts,
    SUM(n_max_products > 1) AS max_products_conflicts
FROM (
    SELECT
        Date_birth,
        Date_driving_licence,
        COUNT(DISTINCT ID)           AS n_contracts,
        COUNT(DISTINCT Seniority)    AS n_seniority,
        COUNT(DISTINCT Max_policies) AS n_max_policies,
        COUNT(DISTINCT Max_products) AS n_max_products
    FROM stg_motor_clean
    GROUP BY Date_birth, Date_driving_licence
);

-- 9.4b: Inspect persons with Seniority conflicts (first 20 contracts)
-- Result: mixed evidence.
--   Same person, different snapshot: e.g. ID 16545 lapsed 2016-02-14, ID 16546 started
--     2016-02-18 (replacement), Seniority 22 -> 2. Seniority resets with new contract.
--   Possibly different people / placeholder: birth 1940-04-16 + licence 1980-02-15 has
--     5 contracts, Seniority 23-39, Max_policies 2-5, Area 0 and 1.
-- Decision: Seniority, Max_policies, Max_products move to Policies (contract level,
--   always consistent per 9.2b). Policyholders = Date_birth + Date_driving_licence only.
-- Limitation: no customer ID exists. Random collisions of both dates are rare, but some
--   combinations may represent multiple people or placeholder values. Customer count
--   (47,870) is approximate. Age-based analysis unaffected.
SELECT
    ID, Date_birth, Date_driving_licence, Seniority, Max_policies,
    Date_start_contract, MAX(Date_last_renewal) AS last_seen, Date_lapse, Area
FROM stg_motor_clean
WHERE (Date_birth, Date_driving_licence) IN (
    SELECT Date_birth, Date_driving_licence
    FROM stg_motor_clean
    GROUP BY Date_birth, Date_driving_licence
    HAVING COUNT(DISTINCT Seniority) > 1
)
GROUP BY ID
ORDER BY Date_birth, Date_driving_licence, ID
LIMIT 20;