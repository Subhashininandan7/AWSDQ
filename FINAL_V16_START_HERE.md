# Consolidated v16 — corrected missing destination registry

## Findings from the uploaded Validation.zip

- The `migration-ui` directory included only `postgres_parity.example.json` and `change_tracking.example.json`. **Neither active configuration file existed.** The run endpoint checks those files before starting tracked execution, which explains `No mapped database destination`.
- The archive contains session `0e390d316111` with A/B/C source packages and deployed A/B/C Glue scripts; **it does not contain the older session `e34bf73c0da6`**. Keep the older session directory from your actual machine, if present. The installer explicitly does not overwrite sessions.
- The actual Scenario C Glue script generates an S3 CSV and has no database-writing action. The application implements a *separate opt-in downstream PostgreSQL UPSERT* worker, and a separate read-only snapshot worker. Successful execution of both workers in your AWS account has **not** been verified.

## Fixes included

1. Ships an active `migration-ui/postgres_parity.json` for the **user-confirmed Scenario C demo destination**, mapping `C_Unsupported_Execute_Process_AI_Demo.dtsx` + `ActiveEmployees` to `migration_demo.active_employees_ai`, with key `EmployeeID`. This is a **confirmed demo contract**, not an inferred target for arbitrary SSIS packages.
2. Ships an empty active `change_tracking.json` so the application can merge the package-level PostgreSQL destination into the tracking workflow. The generic tracking validator still requires explicit evidence of the destination for other packages.
3. Shows which deployed jobs have a registered database destination; a tracked run with an unmapped job reports a targeted message **before** invoking the API. S3-only jobs can continue through normal Run.
4. Includes `Install_Into_Existing.ps1` which preserves `sessions`, the Python `.venv`, `settings.json`, and any existing destination configurations. It backs up overwritten application files.
5. Retains the v15 AWS snapshot error message (job ID, run ID and redacted AWS failure classification), not a misleading `PASS`.

## Install (PowerShell, no admin rights)

Unzip the complete package. In the extracted `SSIS_to_AWS-main` folder run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Install_Into_Existing.ps1 -Destination 'D:\Validation\SSIS_to_AWS-main'
```

Then restart your existing `migration-ui\Start_UI.cmd` and reopen your existing completed session. Existing sessions and previous AWS deployments need not be repeated.

The active demo mapping is used only when the installation does not already contain a `postgres_parity.json` (an existing mapping is preserved).

## What to expect

- A and B are S3-only, so run them **without** database tracking.
- C is linked to the PostgreSQL demo table by the supplied active mapping. Its tracking workflow requires explicit AWS snapshot and UPSERT approvals. The application attempts `BEFORE snapshot → original Glue → downstream PostgreSQL UPSERT → AFTER snapshot → reconcile`.
- This update **fixes the missing mapping error**. It does **not guarantee the AWS BEFORE snapshot can connect**. If the connection, target table, permissions, VPC access or JDBC driver is missing, the worker must fail safely and show its AWS job/run failure. No software can infer an absent database from the S3 file alone.
- Do **not** use the writer against production until the destination schema, primary/unique key on `EmployeeID`, intended records and permissions have been reviewed. Upsert may overwrite existing employee records. Existing before/after evidence is required to report net inserted/updated/deleted counts.

## Scope/limits

This is a migration demo binding, **not** a universal automatic database discovery guarantee. For other packages, only verified destination configuration or unambiguous deployment metadata may authorize database operations. Read-only validation and upsert must never automatically guess a target table.

## Smoke checks

```powershell
cd 'D:\Validation\SSIS_to_AWS-main\migration-ui'
.\.venv\Scripts\python.exe -m py_compile .\app.py .\bulk_input_parity.py .\postgres_downstream_loader.py
.\.venv\Scripts\python.exe -m pytest -q
```
