---
name: build-and-verify
description: Builds the dbt project in Snowflake and checks fct_encounters against the expected Diabetes 130 numbers (101,766 encounters, 71,518 patients, 11,357 readmitted within 30 days). Use when asked to build, rebuild, verify or sanity-check the project, or after changing models or seeds.
---

# Build and verify

Run every command from the project root in PowerShell.

## 1. Rules

- **Never open, print or edit `~/.dbt/profiles.yml`** or any other credentials file. The user manages the `diabetes_followup` profile.
- Always call the project venv's dbt, `.\.venv\Scripts\dbt.exe`. Never use the global `dbt`: it's a beta without the Snowflake adapter.
- Everything in steps 2–5 is read-only apart from `dbt build` itself. Don't edit models, seeds or YAML in this skill without asking.

## 2. Preflight

```powershell
if (-not (Test-Path dbt_packages)) { .\.venv\Scripts\dbt.exe deps }
.\.venv\Scripts\dbt.exe debug
```

If `dbt debug` fails (for example the `diabetes_followup` profile is missing or the connection is refused), **stop**. Tell the user which check failed and that they need to restore or fix the profile. Don't try to fix credentials.

## 3. Build

```powershell
.\.venv\Scripts\dbt.exe build
```

`dbt build` runs seeds first, and the staging `relationships` tests need them.

- Report the summary line's counts: PASS, WARN, ERROR, SKIP and the total.
- **WARN** on the staging → seed `relationships` tests is expected (they are `severity: warn`). List those tests, but don't treat them as failures.
- On any **ERROR**, show each failing node, its error message and its compiled SQL path under `target/compiled/`, then **stop** without running the spot checks.

## 4. Spot checks

Run this single read-only query:

```powershell
.\.venv\Scripts\dbt.exe show --inline "select count(*) as row_count, count(distinct patient_nbr) as patients, count_if(is_first_encounter) as first_encounters, count_if(is_readmitted_30d) as readmitted_30d, count_if(race is null) as null_race, count_if(weight_band is null) as null_weight, count_if(not is_eligible_for_readmission) as ineligible from {{ ref('fct_encounters') }}"
```

| Check              | Expected                   |
|--------------------|----------------------------|
| `row_count`        | 101,766                    |
| `patients`         | 71,518                     |
| `first_encounters` | 71,518                     |
| `readmitted_30d`   | 11,357                     |
| `null_race`        | 2,273                      |
| `null_weight`      | 98,569                     |
| `ineligible`       | about 2,400 (record the exact number) |

## 5. Report

Show a table with the columns check, expected, actual and ✅ or ❌. `ineligible` passes if it's within a few hundred of 2,400.

If a check fails, look for the cause with read-only `dbt show` queries (for example compare the counts in `stg_diabetic_encounters` and `int_encounters_enriched`). Explain what you find and propose a fix, but don't apply it without asking.

## 6. Record the results (only if every check passes)

Ask the user before editing. Then:

- **CLAUDE.md, "Status" section:** replace the bullet saying intermediate and `fct_encounters` have never been built, and the "Next" bullet, with a bullet stating that everything was built and verified on today's date, with the total test count and the exact ineligible count. Update the date in the section heading.
- **README.md, "Project status" section:** change the 🚧 line to ✅ and include the test count and the key numbers.
- Don't commit unless the user asks.
