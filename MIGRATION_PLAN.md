# SSIS → AWS Glue Migration Plan (multi-target)

## 1. Summary
We migrate 65 SSIS packages to AWS Glue (PySpark) using our **AWS Transform custom** transformation definition, `ssis-to-glue-pyspark`, driven from our local **Migration UI**. The packages write to three kinds of destination:

| Destination | Packages |
|---|---|
| PostgreSQL | 50 |
| CSV files | 10 |
| SQL Server | 5 |

We use **one** transformation definition for all of them. The data logic (sources, joins, lookups, expressions) is the same for every destination. Only the final write step changes, so we add one writer per destination type.

## 2. What already exists and works
| Item | Status |
|---|---|
| `ssis-to-glue/`: transformation definition (SKILL.md, guidelines, before/after examples) | Published to AWS Transform as `ssis-to-glue-pyspark` |
| `migration-ui/`: FastAPI + HTML wizard (Upload → Transform → Connect AWS → Deploy & Run → Validate) | Working locally |
| Pilot: 3 CSV packages converted, deployed and run in Glue | All 3 SUCCEEDED |
| CSV comparison, Glue output vs SSIS output | Package B: PASS. A and C failed for traced causes (wrong reference file; a missing column, now covered by a new rule) |
| Lessons fed back into the definition (missing scripts, output columns, path arguments) | Published; not yet re-tested with a Transform run |

**Way of working:** when a generated job is wrong, we fix the **definition** and re-run AWS Transform. We don't hand-edit the Glue code.

## 3. Target design

```
SSIS packages (.dtsx + .conmgr)
        │
        ▼
[1] Inventory / classify: detect destination per package (local, no credit)
        │
        ▼
[2] AWS Transform custom: ssis-to-glue-pyspark
        │   same data-flow rules for every package
        │   + destination writer: sqlserver | postgres | csv (shared glue_io.py)
        ▼
[3] Deploy to Glue: Glue connection + secret attached by destination type
        │
        ▼
[4] Run: Glue jobs, or a Glue Workflow when packages are chained
        │
        ▼
[5] Validate: CSV compare, or a DB validation Glue job → report in the UI
```

### How destinations are detected
| Signal in the `.dtsx` / connection manager | Destination |
|---|---|
| `OLEDBDestination` / `ADONETDestination` with a `SQLNCLI`, `MSOLEDBSQL` or `SqlClient` provider | SQL Server |
| `ODBCDestination` / `ADONETDestination` with a `PostgreSQL` / `Npgsql` driver | PostgreSQL |
| `FlatFileDestination` | CSV |
| More than one of the above | Mixed: one job with several writers |

### Rules each destination needs
| Topic | SQL Server | PostgreSQL | CSV |
|---|---|---|---|
| Write | JDBC append/overwrite | JDBC append/overwrite, `reWriteBatchedInserts=true` | `ssis-output/<Name>/` on S3 |
| Upsert / SCD | staging table + `MERGE` | staging table + `INSERT … ON CONFLICT DO UPDATE` | n/a |
| Types | keep SQL Server types | e.g. `nvarchar`→`varchar/text`, `datetime2`→`timestamp`, `bit`→`boolean`, `money`→`numeric(19,4)` | header + column order from the package |
| Naming | `[dbo].[T]` → `dbo.T` | quote names, or lowercase them consistently (Postgres lowercases unquoted names) | n/a |
| Network | Glue connection (VPC) + secret | Glue connection (VPC) + secret | none |

## 4. Phases

| Phase | Work | Deliverable | Uses Transform credit? |
|---|---|---|---|
| **1. Inventory** | UI scans the uploaded packages and shows destination, component counts and risk flags (Script Task, SCD, Execute Package) | "5 SQL Server · 10 CSV · 50 PostgreSQL" table before any run | No |
| **2. Definition** | Add `targets/sqlserver.md`, `postgres.md`, `csv.md`; a shared `jobs/common/glue_io.py`; a destination-detection rule; republish | Updated `ssis-to-glue-pyspark` | No |
| **4. UI: targets + DB validation** | AWS settings panel maps each SSIS connection manager to a Glue connection and secret; Deploy attaches them automatically; a reusable Glue validation job compares DB tables (row counts, sums, nulls, row hashes) and writes a report to S3, shown in step 05 | Deploy + validate DB jobs from the UI | No (small Glue costs only) |
| **3. Pilots** | Run 1 SQL Server, 1 CSV and 1 PostgreSQL package end to end; fix the definition, not the code; republish | Proven pattern for each destination type, plus real before/after examples | Yes: 3 runs |
| **5. Batch** | Transform the remaining 62 in groups by destination, with learning on (no `-d` flag). Remote mode for the 50 PostgreSQL packages. Skip packages already converted with the same definition version | All jobs converted, deployed, run and validated | Yes: 62 runs |

**Order:** 1 → 2 → 4 (no credit) → 3 (pilots) → 5 (bulk).

**Why pilots come before the bulk run:** a gap in a rule would repeat across 50 packages. Three pilot runs are much cheaper than re-running 50.

## 5. Approvals and cost control
- Nothing touches AWS without an approval tick in the UI. Transform, Deploy and Run each have their own tick.
- Transform credit is used only in phases 3 and 5.
- Glue runs and S3 storage are billed as normal Glue/S3 usage.
- Credentials stay in AWS CLI profiles and Secrets Manager. The UI only stores resource names.

## 6. Risks
| Risk | Mitigation |
|---|---|
| Glue can't reach the PostgreSQL or SQL Server databases | Glue connection in the right VPC, subnets and security group; test connection before deploy |
| Script Tasks or Execute Process tasks with missing code | Upload the scripts with the packages; otherwise the job is flagged "needs confirmation" in MIGRATION_NOTES.md |
| Type and rounding differences cause false validation failures | Numeric tolerance and ignore-case options; start strict, relax only after looking at the differences |
| Wrong reference outputs used for validation | Use outputs from actual SSIS runs of each package |
| Postgres name case mismatches | Quoting/lowercasing rule in `postgres.md`; pilot checks it |
| Packages chained by a master package | Deploy as a Glue Workflow in the same order |
| `atx` on Windows is experimental (CLI 3.3.0) | Update the CLI, or use WSL / remote mode for the bulk runs |

## 7. Open questions for the team
1. Are the PostgreSQL targets RDS/Aurora or self-hosted? Which VPC are they in?
2. Do the packages only insert, or also update (SCD / upsert)?
3. Which packages are chained by a master package (Execute Package tasks)?
4. Can we get SSIS output samples (CSV exports or table snapshots) for validation?
5. Who owns which phase?

## 8. Owners (to fill in)
| Phase | Owner |
|---|---|
| 1. Inventory | |
| 2. Definition updates | |
| 4. UI targets + DB validation | |
| 3. Pilots (SQL Server / CSV / Postgres) | |
| 5. Batch runs + sign-off | |
