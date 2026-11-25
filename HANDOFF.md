# HANDOFF: read this first (for any agent or teammate)

State of the SSIS → AWS Glue (PySpark) work as of 2026-11-17.
Plans: `MIGRATION_PLAN.md` (multi-target rollout). Parity/audit plan: ask for `PARITY_PLAN.md` (drafted, not yet saved).

## 1. AWS account: PennyMac only
| Profile | Account | Use |
|---|---|---|
| `pennymac` | 178137476317 (PennyMac) | **All** Glue, S3, Transform work |
| `ssis-poc` | 178137476317 (same PennyMac account) | Older alias; prefer `pennymac` |
| `default` | 116981535288 (Sonata, Harihara.V@sonata-software.com) | **Never** use for this project |

Region: **ap-southeast-2**. Commands without `--profile` use `AWS_PROFILE`; set it once with
`setx AWS_PROFILE pennymac` (new terminal afterwards). Access keys stay in `~/.aws/`, never in the repo.

## 2. What exists
| Path | What it is |
|---|---|
| `ssis-to-glue/` | AWS Transform **custom** definition (rules source of truth): `SKILL.md`, `references/guidelines/*.md` (incl. `target-writers.md` for SQL Server/PostgreSQL), `references/examples/<case>/{before,after}` |
| `ssis-to-glue/scanner_inventory.py` | Classifies each `.dtsx`: target type (CSV / SQL Server / PostgreSQL / Mixed), update logic, risky tasks |
| `ssis-to-glue/build_definition.ps1` | Bundles everything into `atx_definition/transformation_definition.md` (the published file) |
| `migration-ui/` | Local UI (FastAPI + HTML/JS): Upload → Transform → Connect AWS → Deploy & Run → Validate. Runs `atx` under the UI's AWS profile |
| `migration-ui/sessions/<id>/` | One folder per migration: `repo/` (inputs, generated jobs, references, git history), `session.json`, `transform.log` |
| `glue_ready/remediation/scanner.py` | Defect scanner for generated Glue scripts |
| `start_ui.bat`, `migration-ui/Start_UI.cmd` | Launchers (uvicorn with `--reload`) |

Published definition: **`ssis-to-glue-pyspark`**, PennyMac account, profile region ap-southeast-2,
latest version `3h9b4x6ckjw64jzs13fypulr` (2026-11-17). Older versions also exist in us-east-1 (same account).

## 3. Working rules
1. **Never hand-edit generated Glue code** to make a result pass. Fix the rule in `ssis-to-glue/`,
   rebuild, republish, re-run Transform. (Package A's Status edit broke this; it has been reverted.)
2. A PASS only counts against a reference produced by **that** package in SSIS.
3. Ask before anything that uses Transform credit (`atx custom def exec`) or billable Glue runs. Publishing is free.
4. No hostnames, users, passwords, table or connection names as defaults in jobs or examples.
   DB jobs take `--target_table` + `--connection_name` (or `--target_secret`) as arguments.

## 4. How to run things (PowerShell)
```powershell
aws sts get-caller-identity --profile pennymac      # must show 178137476317

.\start_ui.bat                                       # or migration-ui\Start_UI.cmd [demo]
# -> http://127.0.0.1:8080

# Rebuild + publish (from ssis-to-glue\)
$env:AWS_PROFILE = "pennymac"
powershell -ExecutionPolicy Bypass -File build_definition.ps1
atx custom def publish -n ssis-to-glue-pyspark --description "Converts SSIS packages (.dtsx, .conmgr, .params) to AWS Glue 4.0+ PySpark jobs (S3 CSV, SQL Server, PostgreSQL targets) with Glue Workflow orchestration" --sd atx_definition

# Transform directly (uses credit; folder must be a git repo)
atx custom def exec -n ssis-to-glue-pyspark -p <folder> -x -t      # -d disables learning
```
atx 3.3.0 on native Windows: no `--category`; omit `--telemetry`; redirect output to a file.

## 5. UI settings (`migration-ui/settings.json`)
profile `pennymac`, region `ap-southeast-2`, bucket `ssis-glue-postgre`, prefix `ssis-migration/`,
role `GlueDimLocationRole`. Path convention: `base_uri` required; inputs `input/<File>.csv`; outputs `ssis-output/<Name>/`.

## 6. Current sessions
Main demo session: **`b11b215c922c`** (packages A, B, C). Also `acc5d01f94cb` (used for the PostgreSQL readback demo).
`8b3201430302` and `a45eec7f03fb` are older (us-east-1 era).

| Package | State in `b11b215c922c` |
|---|---|
| A_Employees_Active_Bonus | Job reverted to AWS Transform's version (5 columns, no `Status`, matches the `.dtsx`). Reference `references/ActiveEmployees_SSIS.csv` is now 5 columns (old 6-column file kept as `ActiveEmployees_SSIS_6col.backup`). **The Glue job in AWS still has the edited 6-column script: Deploy + Run A again, then Compare.** Earlier PASS is not valid. |
| B_CSV_Customer_Order_Join | PASS (ValidOrders + RejectedOrders) |
| C_Unsupported_Execute_Process | PASS with 6 columns (`Status` kept, correct for C). PostgreSQL readback shown in step 05 |

## 7. Known issues / TODO
- A must be re-deployed and re-run (see above) before demos.
- UI shows an expired AWS login as a validation FAIL; should show "sign in again".
- Global Python: `fastapi 0.162.5` needs `opentelemetry-api>=1.44`; `opentelemetry-sdk 1.43` pins 1.43. UI uses its own `.venv`.
- `pilot/` has its own `.git`; add to `.gitignore` if it should not be committed.
- `GENERIC_SSIS_TO_GLUE_PLAN.md` lives in Antigravity's app folder; copy into the repo if teammates need it.

## 8. Next steps
1. Re-run A (Deploy, Run, Compare).
2. Multi-target rollout (`MIGRATION_PLAN.md`): pilots for SQL Server and PostgreSQL targets.
3. Parity/audit platform (Data Catalog, Glue Data Quality, Spark parity job, CDC, dashboard), plan drafted.
