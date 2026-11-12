# Motor Insurance Underwriting Pipeline & Loss Ratio Analytics (SQLite)

An end-to-end SQL project on a real Spanish motor insurance portfolio (105,555 rows, 30 columns): from a raw flat CSV, through data profiling and cleaning, to a normalized relational database and actuarial loss ratio analysis.

**Built with:** SQLite 3.46 · DB Browser for SQLite · pure SQL (no Python/Excel in the pipeline)

---

## Project at a glance

| Item | Detail |
|---|---|
| **Input** | 1 flat CSV, 105,555 rows × 30 columns, all stored as text |
| **Output** | 4 normalized tables with primary/foreign keys and integrity rules, a reusable analysis view, and loss ratio analysis by risk cohort |
| **Reconciliation** | Every row and every euro reconciled at each stage (premium €33,344,038.88; claims €16,208,741.37) |
| **Reproducibility** | Full rebuild from the raw CSV tested on a fresh database; all counts and totals reproduced exactly |

---

## Key findings

**Portfolio:** 105,555 policy-years · 41,662 claims · claim frequency 0.395 · average severity €389 · **loss ratio 48.6%**

High frequency with low severity reflects many small claims (e.g. glass, travel assistance), confirmed by the dataset documentation.

| Cohort | Result | Underwriting view |
|---|---|---|
| **Driver age** | Loss ratio worst at **25–34 (59.7%)**, best at **75+ (22.3%)** | Premium falls 26% from 18–24 to 25–34, but frequency only 17%: **25–34 appears underpriced**. Older drivers subsidise younger ones. |
| **Payment method** | **Half-yearly 61.2% vs annual 41.2%** | Half-yearly payers pay +26% premium but claim +85% more often. Checked: same premium basis; age explains little. **Loading looks too small.** |
| **Distribution channel** | Broker 53.4% vs agent 44.3% | Broker business underperforms. |
| **Second driver** | Yes 55.5% vs no 47.5% | Second drivers cluster at ages 45–64 and explain ~1/3 of a frequency bump at 45–54. |
| **Area** | Urban 52.4% vs rural 47.1% | As expected. |
| **Vehicle type** | Car 49.4%, van 50.7%, motorbike 25.3% | Vans claim most often but cheaply. Agricultural (0.3%) is based on **1 claim**: not credible. |

**Rankings are robust** (re-tested on first-year rows only; see data quality below). The worst two age bands hold 21.4% of premium, so a targeted rate action would touch about a fifth of the book.

Renewal premiums rose about **+5% per year** (2016–2018), consistently.

> All cohort results are **one-way** analyses. Factors such as age and payment method may be correlated; a multivariate model (GLM) would be the next step to separate their effects.

---

## The most important finding: a data quality issue

Loss ratio by year dropped from **82.9% (2015) to 20.8% (2018)**, with claim frequency falling fivefold. That is too large to be a real underwriting trend, so I investigated:

1. **Window functions** showed frequency falls by a row's **position within its contract**, not by calendar year (e.g. 4-year contracts: 0.674 → 0.278 → 0.099 → 0.001). This rules out simple late reporting (IBNR).
2. **Hypothesis:** claim counts are cumulative to the extraction date. **Tested with `LAG`:** 602 year-on-year increases exist, so the strict hypothesis is **disproved**. But decreases outnumber increases **23 to 1**, so claims are clearly front-loaded onto earlier rows.
3. **Source documentation** (see Data source) partly explains this: observation ends in December 2018, so 2018 policy-years are only partly observed, and recent claims were still developing. Front-loading in earlier, fully observed years remains **unexplained**.
4. **Robustness check:** I re-ran the key cohort comparisons using only each contract's first row. **Rankings held** (half-yearly still worse; 25–34 still worst; 55+ still best), while the middle age bands reordered.

**Fit-for-purpose assessment:**

| Use | Fit? |
|---|---|
| Database build and validation | ✅ |
| Premium analysis, portfolio mix | ✅ |
| Cohort rankings (which group is riskier) | ✅ (robustness-tested) |
| Exact loss ratio levels | ⚠️ Use with caution |
| Year-on-year claims trends | ❌ Not reliable |

This follows the spirit of actuarial data quality practice (e.g. ASOP No. 23): review data for reasonableness, test it, and disclose limitations and their impact rather than discard the data.

---

## Database design

The flat file was split into four tables based on **evidence**: I measured which of the 27 non-key columns change between years of the same contract. Only 5 do (premium, lapse count, policies in force, claim count, claim cost), which defined the policy-year level.

```mermaid
erDiagram
    POLICYHOLDERS ||--o{ POLICIES : holds
    POLICIES ||--o{ POLICY_YEARS : "renews as"
    POLICY_YEARS ||--o| CLAIMS : "may have"

    POLICYHOLDERS {
        INTEGER policyholder_id PK
        TEXT date_birth
        TEXT date_driving_licence
    }
    POLICIES {
        INTEGER policy_id PK
        INTEGER policyholder_id FK
        TEXT date_start_contract
        TEXT date_lapse
        INTEGER risk_type
        INTEGER payment_half_yearly
        REAL vehicle_value
        TEXT other_contract_and_vehicle_fields
    }
    POLICY_YEARS {
        INTEGER policy_id PK, FK
        TEXT date_last_renewal PK
        TEXT date_next_renewal
        REAL premium_net
        INTEGER policies_in_force
        INTEGER n_lapses
    }
    CLAIMS {
        INTEGER policy_id PK, FK
        TEXT date_last_renewal PK, FK
        INTEGER n_claims_year
        REAL cost_claims_year
    }
```

| Table | Rows | Grain | Integrity rules |
|---|---|---|---|
| `policyholders` | 47,870 | One per derived person | Auto-numbered surrogate key; `UNIQUE (date_birth, date_driving_licence)` |
| `policies` | 53,502 | One per contract | FK → policyholders |
| `policy_years` | 105,555 | One per contract-year | Composite PK; FK → policies; `CHECK (premium_net > 0)` |
| `claims` | 19,646 | One per policy-year **with** claims | Composite PK = composite FK → policy_years; `CHECK`s on count and cost |

`PRAGMA foreign_key_check` returns zero orphans. Analysis uses `LEFT JOIN` to claims so that claim-free years (which still earned premium) stay in every loss ratio.

---

## Data cleaning highlights

| Issue | Rows | Action |
|---|---|---|
| `Distribution_channel` = `00/01/1900` (the value 0 damaged by Excel date formatting) | 3,416 | Recoded to 0, **verified** from other years of the same contracts (only 0, never 1) |
| `'NA'` text used for missing (`Length`, `Type_fuel`) | 10,329 / 1,764 | Converted to `NULL` |
| `Power` = 0 (disguised missing; the same rows as missing fuel type) | 1,764 | Converted to `NULL` |
| Dates stored as `DD/MM/YYYY` text | all | Converted to ISO `YYYY-MM-DD`; all validated as real calendar dates |
| Numbers stored as text | all | Cast to `INTEGER`/`REAL`, types chosen from evidence (casting decimals to `INTEGER` silently truncates) |
| Start date after renewal date | 68 | **Kept:** all fall inside the policy year (mid-year contracts on an inherited renewal date) |
| Licence date after renewal date | 31 | **Kept:** consistent with a later licence overwriting the original |
| `Date_lapse` blank | 70,408 | **Kept:** blank means "not lapsed" |

---

## Assumptions & limitations

- **No customer ID exists.** Policyholders are derived from date of birth + licence date. Random collisions are rare, but some combinations may represent several people or placeholder values (e.g. one pair has 5 contracts with conflicting details). The customer count of 47,870 is approximate; age analysis is unaffected.
- **Snapshot attributes.** Seniority, licence date, vehicle value, claims history etc. are recorded once at extraction and copied to every year of a contract; they are not point-in-time history.
- **Data leakage risk.** `N_claims_history` and `R_Claims_history` are measured at extraction and include the year being analysed; they should not be used to predict yearly claims.
- **Exposure.** Each policy-year is treated as one year of exposure. 2018 policy-years are truncated by the December 2018 cut-off, and 68 contracts started mid-year; exposure in days would be more accurate.
- **Premium basis.** Premium is net of tax but **includes** administrative and commercial expenses, so loss ratios are on an expense-loaded premium.
- **Claims definition.** No zero-cost claims exist; the data likely counts only claims with a payment or reserve, so frequency may not be comparable with sources that include nil claims.
- **Claims front-loading** (see data quality section): year trends and absolute loss ratio levels are not reliable; rankings are.
- **Credibility.** Small cohorts (e.g. agricultural vehicles, 1 claim) are reported but not relied on. A full-credibility standard of ~1,082 claims (90% / 5%, limited fluctuation credibility) was used as a guide.

---

## Pipeline & repository structure

```
motor-uw-sql-analytics/
├── README.md
├── sql/
│   ├── 01_staging.sql            Raw staging table (all TEXT) + first checks
│   ├── 02_profiling.sql          Data quality profile: missing values, Excel damage, formats
│   ├── 03_cleaning.sql           Typed clean table + plausibility checks
│   ├── 04_schema_design.sql      Evidence for the normalized design
│   ├── 05_build_tables.sql       Build & load 4 tables with keys and constraints
│   ├── 06_loss_ratio_cohorts.sql Analysis view + loss ratios by cohort
│   └── 07_window_functions.sql   Trends, data quality investigation, rankings, renewals
├── docs/
│   ├── project_log.md            Session-by-session findings, decisions, open questions
│   └── data_dictionary.xlsx      Variable descriptions from the data source
├── data/raw/                     (not included: download the CSV, see below)
└── db/                           (not included: rebuilt by the SQL scripts)
```

**SQL techniques used:** staging tables, `CASE WHEN`, `NULLIF`, `COALESCE`, `CAST`, `GLOB`/`LIKE` pattern checks, date handling with `julianday`/`date`, `INSERT ... SELECT`, `UPDATE`, composite primary and foreign keys, `CHECK` and `UNIQUE` constraints, `INNER` vs `LEFT JOIN`, subqueries, CTEs, views, `UNION ALL`, conditional-aggregation pivots, and window functions (`ROW_NUMBER`, `LAG`, `RANK`, `SUM() OVER`, running totals).

---

## How to reproduce

1. Install [DB Browser for SQLite](https://sqlitebrowser.org) and download the dataset CSV (see Data source) into `data/raw/`.
2. Create a new database, e.g. `db/motor_portfolio.db`. Confirm `PRAGMA foreign_keys;` returns 1 (DB Browser: *Edit Pragmas* tab).
3. Run `sql/01_staging.sql`.
4. Import the CSV: *File → Import → Table from CSV file*. Table name **`stg_motor_raw`** (DB Browser defaults to the file name), separator `;`, column names in first line ticked, *Trim fields* off. Import into the existing table.
5. Run `03_cleaning.sql`, `05_build_tables.sql`, then `06_loss_ratio_cohorts.sql` (creates the analysis view). `02`, `04` and `07` are read-only analyses.
6. Check: `policyholders` 47,870 · `policies` 53,502 · `policy_years` 105,555 · `claims` 19,646 · premium 33,344,038.88 · claims 16,208,741.37.

Each build script starts with `DROP ... IF EXISTS`, so it can be rerun safely.

---

## Next steps

- Request the raw data / field definitions from the dataset authors to explain the claims front-loading.
- Rebuild frequency on exposure in days.
- Fit a GLM (Poisson frequency, Gamma severity) to separate correlated rating factors.
- Apply credibility weighting to small cohorts.

---

## Data source & licence

Segura-Gisbert, J., Lledó, J. & Pavía, J.M. (2024). *Dataset of an actual motor vehicle insurance portfolio.* European Actuarial Journal, 15, 241–253. https://doi.org/10.1007/s13385-024-00398-0

Data: Lledó, J. & Pavía, J.M. (2024). *Dataset of an actual motor vehicle insurance portfolio* (Version 2). Mendeley Data. https://doi.org/10.17632/5cxyb5fp4f.2 — licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The data was cleaned, restructured and analysed in this project; all findings and any errors are my own.

---

## Author

Melvyn Ng Jun Kang · Entry-level actuarial candidate (CAS exam track), Singapore · [LinkedIn] · [melvyn.ng.jun.kang@gmail.com]
