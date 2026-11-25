# SSIS → AWS Glue Migration Workflow

This project converts SSIS packages to AWS Glue using **two tools, run in order**.
You drive the workflow — nothing is auto-approved and nothing is deployed to AWS
for you.

1. **SSIS_AWS_Migration_Toolkit/** — AWS SCT does the bulk conversion (~70%).
2. **ssis-ai-migration/** — an AI engine remediates what SCT could not convert
   (~30%), then combines and optionally wires the two halves together.

The end state is a **human-reviewed draft** with `TODO(...)` placeholders for the
real paths/connections. You fill those in and run a real Glue test on real data
before calling a package migrated.

> **Paths in this document are relative to the repository root** (the folder you
> get when you clone the repo). Wherever you see `<REPO>`, substitute the full
> path to your clone, e.g. `C:\work\SSIS_to_AWS`. Do not copy anyone else's
> absolute `C:\Users\...` paths — they won't exist on your machine.

---

## 0. One-time setup (after cloning)

```powershell
# clone and enter the repo
git clone https://github.com/harihara-v/SSIS_to_AWS.git
cd SSIS_to_AWS

# allow scripts to run in THIS PowerShell session (not persisted)
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force

# ---- AI engine setup ----
cd ssis-ai-migration
python -m pip install -r requirements.txt     # if requirements.txt is present
copy .env.example .env                          # then edit .env (see below)
cd ..
```

Edit `ssis-ai-migration\.env` and set your own values:

```
OPENROUTER_API_KEY=sk-or-v1-...     # YOUR key — never commit this file
OPENROUTER_MODEL=@preset/nemotron-auto-fallback
OPENROUTER_URL=https://openrouter.ai/api/v1/chat/completions
```

`.env` is git-ignored and must stay out of the repo. Get your own key from
<https://openrouter.ai/>.

**Also install, outside this repo:** AWS Schema Conversion Tool (SCT), a JRE/JDK
(SCT needs Java), and Python 3.10+. Part 1 drives SCT; Part 2 only needs Python.

> **Credit:** OpenRouter credit is spent on exactly three commands —
> `remediate --yes`, `combine --review --yes`, `combine --fix --yes`.
> Everything else (analyze, dry-run, validate, review, report) is free.

---

## Part 1 — Toolkit (AWS SCT), the ~70%

Run from `<REPO>\SSIS_AWS_Migration_Toolkit\`. The batch files are menu-driven
(pick the project number, `A` = all, `D` = root). Call them with a leading `.\`.

```powershell
cd <REPO>\SSIS_AWS_Migration_Toolkit

.\01_check_environment.bat     # verify SCT, Java, Python, paths
.\02_check_version.bat         # check SSIS package / project version
.\03_upgrade_packages.bat      # upgrade packages to supported version
.\04_run_classifier.bat        # classify what SCT can / cannot convert
.\05_run_migration.bat         # run the SCT conversion to Glue
```

(`03` is equivalent to `python main.py upgrade --input <in> --output <out>`.)

### Where each Part 1 step writes its output

All paths below are under `SSIS_AWS_Migration_Toolkit\`:

| Step | What it produces | Where it lands |
|------|------------------|----------------|
| 02 | version report | console / `reports\` |
| 03 | upgraded packages | `output\<project>_Upgraded_<ver>\` |
| 04 | classification report | `reports\<project>\` |
| 05 | **SCT report (CSV)** | `reports\<project>\SSIS_SOURCE\<Glue (virtual)>\Amazon Glue_<Glue (virtual)>.csv` |
| 05 | **Glue scripts (.py)** | `output\<project>\glue_scripts\Amazon Glue-<timestamp>\0. create-body-script\` |

> Use the **detailed** report CSV (`Amazon Glue_<Glue (virtual)>.csv`) — NOT
> `..._Summary.csv` or `..._Action_Items_Summary.csv`. The AI engine rejects
> summary CSVs.
>
> A `JAXP0801002 ... XPath ... exceeds the '100' limit` message in the SCT log is
> non-fatal — SCT still completes the conversion.

---

## 🔗 Handoff: Part 1 → Part 2

Part 2 needs **two inputs from Part 1**. Note these two folders down:

1. **`--report`** = the folder that contains the detailed SCT CSV:
   ```
   SSIS_AWS_Migration_Toolkit\reports\<project>\SSIS_SOURCE\<Glue (virtual)>\
   ```
2. **`--packages`** = the folder that contains the original `.dtsx` packages you
   fed into SCT (e.g. the upgraded output from step 03, or your source package
   folder):
   ```
   SSIS_AWS_Migration_Toolkit\output\<project>_Upgraded_<ver>\
   ```

You'll also need the **Glue-scripts folder** later for the `combine` step:
```
SSIS_AWS_Migration_Toolkit\output\<project>\glue_scripts\Amazon Glue-<timestamp>\0. create-body-script\
```

> Tip: wrap any path that contains spaces (and these do — `Amazon Glue-...`) in
> double quotes when you pass it on the command line.

---

## Part 2 — AI engine (ssis-ai-migration), the ~30%

Run from `<REPO>\ssis-ai-migration\`.

```powershell
cd <REPO>\ssis-ai-migration

# Optional: keep each project's tracker DB separate (recommended per project)
$env:SSIS_AI_DB = "<REPO>\ssis-ai-migration\database\<project>.db"

# 6. Ingest the SCT report + the original packages; find the gaps SCT left
python main.py analyze --report "<report_folder_from_handoff>" --packages "<packages_folder_from_handoff>"

# 7. See what was found
python main.py issues list
python main.py issues list --package <PackageName>
python main.py issue --id <tracking_id>

# 8. Preview remediation WITHOUT spending credit
python main.py remediate --all --dry-run

# 9. Generate fixes (SPENDS CREDIT; --yes is required to call the model)
python main.py remediate --all --max-calls <N> --yes
#    narrower scopes:
#    python main.py remediate --issue <code> --yes
#    python main.py remediate --package <PackageName> --yes
#    python main.py remediate --retry-invalid --yes

# 10. Static-validate the generated Python (free)
python main.py validate
python main.py validate --package <PackageName>

# 11. Human review — you decide (free)
python main.py review --id <tracking_id> --decision APPROVED --reviewer "Your Name"
#    other decisions: REJECTED | CHANGES_REQUESTED | VERIFIED

# 12. Produce a report of the run (free)
python main.py report --format all
python main.py report --package <PackageName> --out <dir>
```

### Where each Part 2 step writes its output

All paths below are under `ssis-ai-migration\`:

| Step | What it produces | Where it lands |
|------|------------------|----------------|
| 6 `analyze` | detected gaps recorded in the tracker DB | `database\*.db` (or `$env:SSIS_AI_DB`) |
| 9 `remediate` | generated Python fixes, one file per gap | `output\generated_code\` |
| 10 `validate` | validation results | `output\validation\` |
| 11 `review` | decisions recorded in the tracker DB | `database\*.db` |
| 12 `report` | run report (json / markdown / html) | `output\reports\` (or `--out`) |

Config/model check: `python main.py model show`.

---

## Part 3 — Combine the two halves

Still in `ssis-ai-migration\`. This stitches the **SCT Glue script** (from the
handoff) together with the **AI remediation** for the same package. Use the
Glue-scripts folder you noted in the handoff as `--sct`.

```powershell
# 13. Annotate-only combine (free): writes <pkg>_combined.py + a plan
python main.py combine --package <PackageName> --sct "<glue_scripts_folder>"

# 14. Ask the model to REVIEW the combined draft (1 call, SPENDS CREDIT)
python main.py combine --package <PackageName> --sct "<glue_scripts_folder>" --review --yes

# 15. Ask the model to WIRE the halves together (1 call, SPENDS CREDIT)
python main.py combine --package <PackageName> --sct "<glue_scripts_folder>" --fix --yes
```

### Where Part 3 writes its output

All under `ssis-ai-migration\output\combined\`:

| Command | Output file |
|---------|-------------|
| 13 `combine` | `<pkg>_combined.py` — annotated draft (always kept) |
| 14 `--review` | `<pkg>_combined.review.json` — model review notes |
| 15 `--fix` | `<pkg>_wired.py` — wired result (original `_combined.py` left intact) |

> `--fix` preserves the SCT control-flow/sequencing (e.g. create → validate →
> `DROP TABLE` order) and leaves real S3 paths / JDBC connections as `TODO(...)`.
> It never invents credentials or paths.

---

## Part 4 — Human finish (this is the "last 100%")

Human review alone is **not** 100%. To actually call a package migrated:

1. Open `output\combined\<pkg>_wired.py` and replace every `TODO(...)` with the
   real S3 paths, JDBC connections, and driver/connection details.
2. Reconcile any logic the model flagged (e.g. validation SQL still reading JDBC
   while data now writes Parquet).
3. Run the package as a real **AWS Glue** job against **real data**.
4. Only then record it as verified:
   ```powershell
   python main.py review --id <tracking_id> --decision VERIFIED --reviewer "Your Name"
   ```

---

## Worked example (real project in this repo)

Using the sample project `community_samples_2008_Upgraded_2016`:

```powershell
# --- Part 2 ---
cd <REPO>\ssis-ai-migration
$env:SSIS_AI_DB = "<REPO>\ssis-ai-migration\database\community_samples.db"

python main.py analyze `
  --report "<REPO>\SSIS_AWS_Migration_Toolkit\reports\community_samples_2008_Upgraded_2016\SSIS_SOURCE\Glue (virtual)" `
  --packages "<REPO>\SSIS_AWS_Migration_Toolkit\output\community_samples_2008_Upgraded_2016"

python main.py issues list
python main.py remediate --all --dry-run
python main.py remediate --all --max-calls 3 --yes
python main.py validate
python main.py review --id <tracking_id> --decision APPROVED --reviewer "Your Name"

# --- Part 3 ---
python main.py combine --package sample1 `
  --sct "<REPO>\SSIS_AWS_Migration_Toolkit\output\community_samples_2008_Upgraded_2016\glue_scripts\Amazon Glue-20261102-12-24-11\0. create-body-script"
python main.py combine --package sample1 --sct "...\0. create-body-script" --review --yes
python main.py combine --package sample1 --sct "...\0. create-body-script" --fix --yes
```

Backtick (`` ` ``) is the PowerShell line-continuation character.

---

## One-line mental model

```
SSIS packages
   │  Part 1: SCT toolkit (01 → 05)                      ~70% converted to Glue
   ▼
SCT report CSV  +  Glue scripts   ──►  handoff: --report / --packages / --sct
   │  Part 2: analyze → remediate → validate → review    ~30% AI-remediated
   ▼
AI fixes
   │  Part 3: combine → --review → --fix                 halves stitched, TODOs marked
   ▼
<pkg>_wired.py
   │  Part 4: fill TODOs → run in Glue on real data → VERIFIED
   ▼
Migrated package
```
