# Project 2 Log: Underwriting Pipeline \& Loss Ratio SQL Analytics

### Session 1–2 (11–12 Oct 2026): Setup \& Staging (Phases 1–2)

### Findings

* Source: Kaggle "Actual Motor Vehicle Insurance Portfolio". CSV, 30 columns, ';' separator.
* 105,555 rows; 53,502 distinct contracts (ID). Avg \~1.97 rows per contract.
* One row = one contract-year. ID identifies a contract, NOT a person.
* No duplicates on (ID + Date\_last\_renewal).
* Claims are aggregated per contract-year (total cost and count), not individual claims.
* Dates stored as DD/MM/YYYY text.
* Two kinds of missing values: empty cells (e.g. Date\_lapse) and the text 'NA' (e.g. Length).

##### Decisions

* SQLite + DB Browser for SQLite: serverless, single-file database, easy to share.
* Folder structure: data/raw (untouched source), sql (scripts), db (database), docs (notes).
* Staging table stg\_motor\_raw: all columns TEXT so nothing is altered or hidden on import.
* Column names kept identical to CSV in staging; clearer names (e.g. vehicle\_power\_hp) planned for Phase 4.
* Import with "Trim fields" off, to keep data fully raw.

##### Assumptions / Open Questions

* No customer ID in data. Plan to derive one (e.g. Date\_birth + Date\_driving\_licence). Risk: two different people could share both dates.
* ID 9: Date\_lapse filled while Lapse = 0. Lapse is a customer-level count, so may be expected; to check in Phase 3.
* Premium is NET premium; loss ratios will be on a net basis.
* Value\_vehicle measured at 31/12/2019, not at policy start.
* Duplicate check used TEXT dates; re-run after date cleaning in case of format variations.
* Seniority, Policies\_in\_force etc. change by year; decide in Phase 4 which table they belong in.





### \## Session 3 (12–13 Oct 2026): Data profiling (Phase 3, Step 7)



##### \### Findings

\- Blanks are imported as NULL (not ''). Only Date\_lapse has NULLs: 70,408 (\~67%).

&#x20; These mean "not lapsed", so they are legitimate.

\- Literal 'NA' text: Length 10,329 (\~9.8%), Type\_fuel 1,764 (\~1.7%).

\- Type\_fuel values: D 64,998 | P 38,793 | NA 1,764. No other variants. Portfolio \~63% diesel.

\- Distribution\_channel: 3,416 rows contain '00/01/1900', which is Excel date damage

&#x20; on the value 0. Verified: clean rows of the same contracts show only 0, never 1.

\- All other number columns contain only digits and '.'.

\- All 6 date columns follow DD/MM/YYYY exactly. No 1900 damage in dates.

\- Observation window: last renewals 2015–2018.

\- Birth years range 1918–2000.



##### \### Decisions

\- Convert 'NA' to NULL. Do not impute values.

\- Recode Distribution\_channel '00/01/1900' to 0 (Agent), based on evidence.

\- Keep Date\_lapse NULLs as they are.

\- Check date shape before using SUBSTR, so position-based extraction is reliable.

\- Use 100.0 (not 100) in percentages to avoid integer division.

\- Data quality summary placed at top of 02\_profiling.sql.



##### \### Assumptions / Open Questions

\- Are Length/Type\_fuel NAs concentrated in a vehicle type (e.g. motorbikes)?

\- Disguised missing zeros (e.g. Weight = 0, Value\_vehicle = 0)? Check after conversion.

\- Values like '1.2.3' would pass the GLOB check; conversion will expose them.

\- Plausibility after date conversion: very old (b.1918) / young (b.2000) policyholders,

&#x20; licence before age 18, start date after last renewal.

\- Some damaged Distribution\_channel contracts may have no clean years; recode relies

&#x20; on Excel logic for those.



### \## Session 4 (13 Oct 2026): Cleaning (Phase 3, Step 8)



##### \### Findings

\- Clean table stg\_motor\_clean reconciles with raw: 105,555 rows, 53,502 contracts,

&#x20; NULLs Date\_lapse 70,408 | Type\_fuel 1,764 | Length 10,329. Channel only 0/1.

\- All dates are real calendar dates. Every next renewal = last renewal + 1 year.

\- Ages at renewal 18.1–98.5; 17 policy-years aged 90+. Min age at licence 18.0.

\- 68 rows: start date after last renewal, but always inside the policy year.

&#x20; Mid-year (likely replacement) contracts keeping an inherited renewal anniversary.

\- 31 rows: licence date after renewal. Motorbikes (older riders, likely later

&#x20; motorbike licence) and young car drivers (likely reissued licence).

\- Attributes like start date, licence date and vehicle value are SNAPSHOTS copied

&#x20; to all years of a contract, not point-in-time history.

\- Power = 0 and Type\_fuel NULL are the same 1,764 rows (motorbikes + agricultural).

\- N\_doors = 0: all motorbikes + most agricultural. Genuine.

\- Length is missing for almost all motorbikes and agricultural vehicles.

\- No zero or negative premiums (safe denominator for loss ratios).



##### \### Decisions

\- Preview every fix with SELECT ... LIMIT / GROUP BY before applying.

\- Explicit CREATE TABLE with chosen types, then INSERT INTO ... SELECT

&#x20; (instead of CREATE TABLE AS SELECT, which lets SQLite guess types).

\- Types chosen from evidence: CAST to INTEGER silently truncates decimals.

\- Composite PRIMARY KEY (ID, Date\_last\_renewal) to enforce uniqueness.

\- Power = 0 -> NULL (disguised missing).

\- Keep the 68 start-after-renewal and 31 licence-after-renewal rows.

\- Keep N\_doors = 0 and drivers aged 90+ as real values.



##### \### Assumptions / Open Questions

\- Exposure: the 68 mid-year contracts were on risk < 1 year. Small effect; note in Phase 5.

\- Driving experience: treat negative values (licence after renewal) as NULL in Phase 5.

\- Length only usable as a risk factor for cars and vans.

\- Snapshot attributes mean the data can't show how a policyholder's details changed over time.



##### \### Resolved from earlier sessions

\- Length/Type\_fuel NAs: concentrated in motorbikes and agricultural vehicles (not random).

\- Disguised zeros: found in Power only.

\- Plausibility of ages and date order: checked (see above).



### \## Session 5 (13 Oct 2026): Schema design (Phase 4, Step 9)



##### \### Findings

\- Only 5 of 27 columns change between years of a contract: Premium, Lapse,

&#x20; N\_claims\_year, Cost\_claims\_year, Policies\_in\_force. All others are fixed per contract.

\- Seniority, N\_claims\_history, R\_Claims\_history never change within a contract:

&#x20; they are extraction snapshots, not yearly history.

\- Date\_lapse is the contract's end date copied to every year (resolves ID 9 question).

\- Derived policyholder key (Date\_birth + Date\_driving\_licence): 47,870 persons,

&#x20; 4,713 with 2+ contracts. Conflicts among them: Seniority 341, Max\_policies 239,

&#x20; Max\_products 60.

\- Seniority resets on replacement contracts (e.g. ID 16545 -> 16546, 4 days apart,

&#x20; Seniority 22 -> 2), so it behaves as a contract-level fact.



##### \### Decisions

\- Four tables instead of three: policyholders, policies, policy\_years, claims.

&#x20; The policy-year level needed its own table for yearly premium.

\- claims holds only policy-years WITH claims (0..1 per policy-year);

&#x20; Phase 5 will use LEFT JOIN so claim-free years still count in loss ratios.

\- policyholder\_id is a generated surrogate key.

\- Seniority, Max\_policies, Max\_products placed in policies (consistent per contract).

\- Columns renamed to lowercase with units (e.g. vehicle\_power\_hp).



##### \### Assumptions / Open Questions

\- \[README] Derived policyholder key (Date\_birth + Date\_driving\_licence): random collisions

&#x20; are rare (birthday-problem estimate: a handful), but some combinations may be multiple

&#x20; people or placeholders (e.g. 1940-04-16 / 1980-02-15, 5 contracts). Customer count

&#x20; 47,870 is approximate; age-based analysis unaffected.

\- \[README] Data leakage: N\_claims\_history and R\_Claims\_history are measured at extraction

&#x20; and include the year being analysed. Do not use them to predict yearly claims.

\- \[README] Snapshot attributes: Seniority, licence date, vehicle value etc. are as-at

&#x20; extraction, not point-in-time values.

\- Policies\_in\_force and Lapse are customer-level counts but vary by year;

&#x20; stored in policy\_years as a simplification.



##### \### Resolved from earlier sessions

\- ID 9 (lapse date with Lapse = 0): Date\_lapse is the contract end date on every year.



### \## Session 6: Build and load tables (Phase 4, Step 10)



##### \### Findings

\- All four tables built and loaded:

&#x20; policyholders 47,870 | policies 53,502 | policy\_years 105,555 | claims 19,646.

\- Totals reconcile to the cent: premium 33,344,038.88; claims cost 16,208,741.37.

\- PRAGMA foreign\_key\_check: 0 orphans.

\- Claim count and claim cost always agree: 19,646 policy-years with both > 0,

&#x20; 85,909 with both = 0. No negative costs.

\- 18.6% of policy-years have at least one claim.

\- Overall portfolio loss ratio (preview): 48.6%.



##### \### Decisions

\- Foreign key enforcement confirmed ON (PRAGMA foreign\_keys = 1).

\- Build order: parents before children.

\- policyholder\_id generated with INTEGER PRIMARY KEY; ORDER BY on insert makes IDs reproducible.

\- policy\_id keeps the original contract ID for traceability.

\- policies filled with SELECT DISTINCT on contract-level columns + JOIN to policyholders.

\- claims = policy-years with N\_claims\_year > 0.

\- CHECK constraints: premium\_net > 0 (loss ratio denominator), n\_claims\_year > 0,

&#x20; cost\_claims\_year > 0.

\- Staging tables kept as audit trail.



##### \### Assumptions / Open Questions

\- \[README] No zero-cost claims exist; the dataset likely only counts claims with payment.

&#x20; Claim frequency may not be comparable to industry figures that include nil claims.



### \## Session 7: Loss ratios by cohort (Phase 5, Step 11)



##### \### Findings

\- Portfolio: 105,555 policy-years, 41,662 claims, freq 0.395, severity €389, LR 48.6%.

\- High frequency + low severity: likely many small claims (glass / assistance).

\- Vehicle: Car 49.4%, Van 50.7% (freq 0.568 but cheap claims), Moto 25.3%, Agri 0.3% (1 claim).

\- Age: frequency falls steadily with age (0.522 -> 0.199). LR worst at 25-34 (59.7%):

&#x20; premium drops 26% from 18-24 but frequency only 17%. Older drivers very profitable.

\- Payment: half-yearly LR 61.2% vs annual 41.2%. Premium on same annual basis (11.5b);

&#x20; half-yearly pays +26% but claims +85% more often. Age explains little.

\- Channel: broker 53.4% vs agent 44.3%. Area: urban 52.4% vs rural 47.1%.

\- Second driver: 55.5% vs 47.5%; concentrated at ages 45-64; explains \~1/3 of

&#x20; the 45-54 frequency bump.



##### \### Decisions

\- Always LEFT JOIN claims (plain JOIN drops 85,909 claim-free years).

\- Built view v\_policy\_year\_detail to reuse joins, row-level COALESCE and driver\_age.

\- driver\_age = age last birthday at renewal.

\- Use 1.0 / 100.0 to avoid integer division; NULLIF to avoid divide by zero.

\- Judge cohorts with credibility (\~1,082 claims standard for full credibility).



##### \### Assumptions / Open Questions

\- \[README] Each policy-year treated as 1 year of exposure (68 partial-year contracts, 8.7e).

\- \[README] One-way analysis only; age, payment, channel etc. may be correlated.

&#x20; Recommend GLM to separate effects.

\- \[README] Underwriting flags: 25-34 underpriced; half-yearly payment loading too small;

&#x20; broker business underperforms; agricultural results not credible.

\- Second driver's age not in data; "young household driver" explanation is inferred.



### \## Session 8 (17 Oct 2026): Window functions and data-quality investigation (Phase 5, Step 12)



##### \### Findings

\- Loss ratio by year: 82.9% (2015) -> 20.8% (2018); frequency 0.711 -> 0.144.

&#x20; Too large to be a real underwriting trend.

\- Frequency falls by POSITION within a contract, not by calendar year:

&#x20; 4-year contracts 0.674 -> 0.278 -> 0.099 -> 0.001. Not explained by IBNR.

\- LAG test: claim count year on year: up 602 | same 37,798 | down 13,653.

&#x20; Strict "cumulative count" hypothesis disproved (602 increases), but 23:1 down:up

&#x20; shows claims are front-loaded onto earlier rows. Cost rises more often than count

&#x20; (2,495), suggesting cost is as-at-extraction (claims development).

\- Robustness (first-year rows only): payment and age conclusions hold.

&#x20; Half-yearly 90.1% vs annual 67.8%; 25-34 still worst; 55+ still best.

&#x20; Middle age-band order not stable.

\- Worst 2 age bands (25-34, 18-24) = 21.4% of premium.

\- Renewal premium increases \~+5% a year (2016-2018), consistent. Premium is reliable.



##### \### Decisions

\- Treat claims-based year trends and absolute LR levels as unreliable.

\- Use cohort RANKINGS (robust), not exact LR levels, for conclusions.

\- Robustness check method: restrict to year\_no = 1 so every contract contributes

&#x20; one row from the same position.

\- Window functions need a CTE when grouping by their output (GROUP BY runs first).



##### \### Learning: dealing with flawed data (the key lesson of this project)

\- No real data is perfect. The question is "fit for which purpose?"

\- Process: isolate the issue -> go to the data source -> reconcile to independent

&#x20; totals (e.g. finance ledgers) -> test hypotheses -> decide what is still usable

&#x20; and adapt -> document limitations -> judge materiality for decisions.

\- Professional reference: ASOP No. 23 (Data Quality): review data for reasonableness,

&#x20; disclose limitations and potential impact; not required to audit.

\- Analogy: a scale that reads 2kg heavy can't give your exact weight,

&#x20; but can still compare people.



##### \### Assumptions / Open Questions

\- \[README] DATA QUALITY FINDING: claims fields are front-loaded onto earlier policy-years

&#x20; (frequency falls by position within contract; down:up 23:1). Year trends and absolute

&#x20; loss ratios unreliable; cohort rankings robust (first-year-only check). Mechanism

&#x20; unknown; would confirm with data owner / reconcile to booked claims in practice.

\- \[README] Fit-for-purpose table: database build ✅ | premium analysis ✅ |

&#x20; cohort rankings ✅ | exact LR levels ⚠️ | year trends ❌

\- \[README] Interview story: noticed a too-good-to-be-true trend, tested hypotheses,

&#x20; disproved the simple one, adapted conclusions with a robustness check.

\- \[README] Check the dataset's original documentation / source article for the

&#x20; definition of N\_claims\_year and Cost\_claims\_year.

\- Premium change is unweighted; premium-weighted alternative available.



### \## Session 9 (17 Oct 2026): Source documentation check (Step 13.1)



##### \### Findings

\- Source: Segura-Gisbert, Lledó \& Pavía (2024), "Dataset of an actual motor vehicle

&#x20; insurance portfolio", European Actuarial Journal, DOI 10.1007/s13385-024-00398-0

&#x20; (open access). Data: Mendeley Data, DOI 10.17632/5cxyb5fp4f.2, CC BY 4.0.

\- Confirms: ID = policyholder-product combination; claims include assistance, glass,

&#x20; theft, etc. (explains high freq / low severity); licence age 18; cost = paid + reserves.

\- Observation window Nov 2015 - Dec 2018, extracted 2019: 2018 policy-years are only

&#x20; partly observed (truncated) -> explains near-zero claims on last rows.

\- Authors acknowledge recent claims still developing (run-off).

\- NOT explained: front-loading in earlier, fully observed years (12.3).



##### \### Corrections

\- Premium is net of TAX but INCLUDES internal and commercial expenses.

&#x20; -> LR is on expense-loaded premium; it is not a profit measure on its own.

\- Proper frequency = claims / exposure in days. 1 row = 1 year overstates exposure

&#x20; for truncated 2018 rows.



##### \### Assumptions / Open Questions

\- \[README] Credit authors and link DOI (required by CC BY 4.0).

\- \[README] Data window ends Dec 2018: 2018 policy-years truncated; exposure in days

&#x20; would be the proper denominator (future improvement).

\- \[README] Remaining front-loading unexplained; next step in practice = request

&#x20; raw data / clarification from the authors.



##### \### Step 13.2: Tidy + rebuild test

\- Added DROP ... IF EXISTS to 01, 03, 05 (children before parents), 06 (view) for rerun safety.

\- Rebuild test on a fresh database (01 -> import -> 03 -> 05 -> 06) reproduced all

&#x20; counts and totals exactly: 47,870 | 53,502 | 105,555 | 19,646 |

&#x20; premium 33,344,038.88 | claims 16,208,741.37.

\- Pitfall found: DB Browser defaults the import table name to the CSV file name.

&#x20; Documented in 01\_staging.sql header.

\- \[README] Project is fully reproducible from the raw CSV.



\- README.md drafted (Step 13.3). Remaining: personalise author section, final review,

&#x20; GitHub upload with the Excel VBA and Python projects (Step 13.4).

