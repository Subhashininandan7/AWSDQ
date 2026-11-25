# AWS Transform custom: guide for this project

For teammates who are new to AWS Transform custom. It explains what the tool does, how we
use it to convert SSIS packages to AWS Glue, the commands, where its output goes, and how
our migration UI uses it.

Applies to: `atx` CLI 3.3.0 on Windows (PowerShell), PennyMac AWS account `178137476317`,
region `ap-southeast-2`, transformation definition `ssis-to-glue-pyspark`.

---

## 1. What AWS Transform custom does

AWS Transform custom is an AWS service with a command-line tool, `atx`. You give it:
1. a **transformation definition**: written rules for how to change code ("SSIS
   component X becomes PySpark Y", "never hardcode passwords", examples of good output), and
2. a **code folder** (a git repository), here a folder of SSIS `.dtsx` packages.

An AI agent in AWS then reads the code, plans the change, writes the new files in your
folder, checks its own work against the definition's rules, and commits the result to git.
It runs on your machine through the CLI, but the agent itself runs in AWS (the region of
your AWS profile).

AWS also publishes ready-made definitions (`AWS/java-version-upgrade` and others). None of
them convert SSIS, so we wrote our own: **`ssis-to-glue-pyspark`**. It turns each SSIS
package into an AWS Glue 4.0 PySpark job, plus config files and migration notes.

What it is not: it doesn't deploy or run anything in Glue, and it doesn't prove the output
is correct. Deploy, run and validation are done by our migration UI (section 9).

---

## 2. Before you start

| Need | Check |
|---|---|
| `atx` CLI | `atx --version` (install: see the AWS Transform docs) |
| AWS CLI, signed in to **PennyMac** | `aws sts get-caller-identity --profile pennymac` must show `178137476317` |
| git | `git --version` (the code folder must be a git repo) |
| Python 3.10+ | only for our scanner, build script and UI |

**Use the PennyMac account only.** The `default` profile on some laptops points to the
Sonata account. Set the profile for your terminal before any `atx` command:
```powershell
$env:AWS_PROFILE = "pennymac"          # this terminal only
setx AWS_PROFILE pennymac              # permanent (open a new terminal afterwards)
```
`atx` runs in the region of that profile (`ap-southeast-2`). A definition published in one
region isn't visible in another.

IAM: your user needs `transform-custom:*` permissions.

---

## 3. Where the definition lives (files the transform uses)

Everything is in `ssis-to-glue/` in this repo:

```
ssis-to-glue/
├── SKILL.md                     # main rules: mappings, MUST DO / MUST NOT, process steps
├── references/
│   ├── guidelines/              # one topic per file
│   │   ├── component-mapping.md     # Data Flow components → PySpark
│   │   ├── control-flow.md          # Execute SQL, Execute Process, Script Task, precedence
│   │   ├── connections-and-params.md# .conmgr / parameters → Glue connections, job args
│   │   ├── expressions.md           # SSIS expressions → PySpark functions
│   │   ├── target-writers.md        # CSV / SQL Server / PostgreSQL writers, upserts
│   │   ├── scd-handling.md          # slowly changing dimensions
│   │   ├── glue-job-structure.md    # job skeleton, path argument convention
│   │   ├── known-defects.md         # checklist the agent must pass before finishing
│   │   └── migration-guide.md       # per-package process
│   └── examples/<case>/         # before.md (or .dtsx summary) + after.py (good output)
├── scanner_inventory.py         # local: classifies packages (target type, risks)
├── build_definition.ps1         # bundles all of the above into one file
└── atx_definition/
    └── transformation_definition.md   # the bundle that gets published
```

**What gets published:** one file, `atx_definition/transformation_definition.md`.
`build_definition.ps1` builds it from `SKILL.md` (without its YAML header), every
guideline, and every example's `before`/`after` files, in that order. We bundle into one
file because that is the format we have tested with `atx custom def publish --sd`; we have
not verified whether `atx` reads other files from the folder, so keep everything in the bundle.

**To change behaviour, edit the source files, never the bundle**, then rebuild and publish
(section 5). Never hand-edit generated Glue code to fix a conversion problem; fix the rule.

Rules for examples:
- Real, small, correct cases. Each `after.py` must parse and pass the defect scanner.
- No real hostnames, users, passwords, table or connection names (the agent copies them).
  Use placeholders and job arguments.

---

## 4. Commands

### Publish (or update) the definition. Free, no credit
```powershell
cd ssis-to-glue
$env:AWS_PROFILE = "pennymac"
powershell -ExecutionPolicy Bypass -File build_definition.ps1
atx custom def publish -n ssis-to-glue-pyspark `
  --description "Converts SSIS packages (.dtsx, .conmgr, .params) to AWS Glue 4.0+ PySpark jobs (S3 CSV, SQL Server, PostgreSQL targets) with Glue Workflow orchestration" `
  --sd atx_definition
```
Success prints `Published the transformation 'ssis-to-glue-pyspark' with version '<id>'`.
Each publish creates a new version; runs use the latest unless you pass `--tv`.

Check what's published:
```powershell
atx custom def list --json                 # all definitions in this account + region
```

Optional before publishing, check examples locally:
```powershell
python -c "import ast,glob; [ast.parse(open(f,encoding='utf-8').read()) for f in glob.glob('references/examples/*/after.py')]; print('ok')"
python ..\glue_ready\remediation\scanner.py references\examples\<case>
```

### Run a transformation. **Uses credit; ask first**
```powershell
# 1. put the packages in a git repo
mkdir C:\work\my_packages; cd C:\work\my_packages
copy <your .dtsx, .conmgr, .params, sample/expected CSVs> .
git init; git add -A; git commit -m "SSIS input"

# 2. run (non-interactive)
$env:AWS_PROFILE = "pennymac"
atx custom def exec -n ssis-to-glue-pyspark -p . -x -t > atx_run.log 2>&1
```
- Include expected SSIS output CSVs if you have them; the definition uses them to check columns.
- A small package took 10–20 minutes. Two of our runs used 39 and 47 agent minutes for
  1 and 3 packages (from `metadata.json`, see section 6). Check pricing with AWS.
- Redirect output to a file: the spinner floods the terminal.

### Other useful commands
| Purpose | Command |
|---|---|
| Interactive chat with the agent | `atx` |
| Resume the last conversation | `atx --resume` |
| Resume a specific one (≤ 30 days) | `atx --conversation-id <id>` |
| Download a definition you own | `atx custom def get -n ssis-to-glue-pyspark --td <existing folder>` |
| Save as draft (expires after 30 days, not listed) | `atx custom def save-draft -n <name> --description "<d>" --sd atx_definition` |
| Delete a definition (all versions) | `atx custom def delete -n <name>` |
| Knowledge items learned from runs | `atx custom def list-ki -n <name>` · `get-ki --id <id>` · `update-ki-status --id <id> --status ENABLED\|DISABLED` · `export-ki-markdown -n <name>` |
| Auto-approve learned items | `atx custom def update-ki-config -n <name> --auto-enabled TRUE\|FALSE` |
| Update the CLI | `atx update` (we're on 3.3.0; 3.23.0 is available) |

AWS-managed definitions (`AWS/...`) can't be downloaded.

---

## 5. Flags for `atx custom def exec`

| Flag | Long form | Meaning |
|---|---|---|
| `-n` | `--transformation-name <name>` | Definition to run (`ssis-to-glue-pyspark`) |
| `-p` | `--code-repository-path <path>` | Code folder (`.` = current). Must be a git repo |
| `-x` | `--non-interactive` | No questions; the agent decides and finishes on its own |
| `-t` | `--trust-all-tools` | Auto-approve the agent's file and shell actions (required with `-x`) |
| `-d` | `--do-not-learn` | Don't save learnings from this run (use for experiments) |
| `-g` | `--configuration '<key=val>'` | Extra input, e.g. `additionalPlanContext=Target PostgreSQL`. On our 3.3.0 + Windows setup this failed with "too many arguments"; avoid until tested |
| `--tv` | `--transformation-version <v>` | Run a specific published version |

Known quirks on our setup (3.3.0, native Windows, "experimental"):
- `--telemetry` needs a value; leave it out.
- `--category` on `publish` isn't supported; leave it out.
- Windows prints a "support is experimental" warning; it still works. WSL is the safer setup.

Environment variables: `AWS_PROFILE`, `ATX_DISABLE_UPDATE_CHECK=true` (skip the update
check), `ATX_SHELL_TIMEOUT` (seconds per shell command, default 900).

---

## 6. Where to see the output

### a) In your code folder: the result
- New files, e.g. `glue_project/jobs/<package>.py`, `glue_project/config/connections.json`,
  `glue_project/config/job_args.json`, `glue_project/workflow/*.json`,
  `glue_project/MIGRATION_NOTES.md` (layout can vary per run).
- A **git commit** with a message like "Convert 3 SSIS packages… Build status: Success".
  See it with `git log --oneline -3` and `git show --stat HEAD`.
- `MIGRATION_NOTES.md` is the first thing to read: inventory, decisions, items that need a
  human (missing scripts, Integrated Security, source-package bugs), checks the agent ran.

### b) Run folder: how the agent worked (explore → plan → change → assess)
Every run gets a folder:
```
%USERPROFILE%\.aws\atx\custom\<yyyymmdd_hhmmss_id>\
├── metadata.json            # definition, repo path, region, start commit, agent minutes, files changed
├── logs\<time>-conversation.log   # full transcript: exploration (files read, commands run),
│                                  #   the plan, every file write, the self-checks
├── artifacts\
│   ├── worklog.log          # short per-step summary: what, files changed, verification, issues
│   ├── validation_summary.md# assessment: before/after summary, OVERALL STATUS, and each
│   │                        #   exit criterion from the definition with PASS/FAIL + evidence
│   ├── git_instructions.md  # how to merge the result branch into yours (squash or keep commits)
│   └── tp-staging\          # working area (usually empty)
└── mcp_usage.json
```
Where to look for each stage:

| Stage | File |
|---|---|
| **Explore** (what it read: `.dtsx`, `.conmgr`, CSVs) | `logs\…-conversation.log`, look for `Using tool: file_read` / `shell` |
| **Plan** (how it mapped components, which rules applied) | `logs\…-conversation.log`, before the first `file_write` |
| **Changes** | `logs\…-conversation.log` (`file_write`), `artifacts\worklog.log`, and the git commit |
| **Assessment** (did it meet the definition's rules?) | `artifacts\validation_summary.md` |

Watch a run live:
```powershell
Get-Content "$env:USERPROFILE\.aws\atx\custom\<id>\logs\*-conversation.log" -Wait -Tail 30
```
The run's log path is also printed near the start of the `atx` output ("Conversation log: …").

`git_instructions.md` mentions a result branch named `atx-result-staging-<id>`. Check
`git branch` in the code folder to see where the result commit is before merging.

---

## 7. Interactive mode: when and how

Default for our work is **non-interactive** (`-x -t`): no questions, the agent finishes on its
own. Use interactive mode when you want to steer or approve:

| Situation | What to run | What happens |
|---|---|---|
| Want to approve each file/shell action | `atx custom def exec -n ssis-to-glue-pyspark -p .` (no `-x`, no `-t`) | It asks before tools run; answer in the terminal |
| Approve nothing, but answer questions | `atx custom def exec -n … -p . -t` (no `-x`) | Tools run automatically; it may pause to ask you to choose (e.g. missing script: guess or stop?) |
| Explore or ask questions, design a new definition | `atx` | Chat session; describe what you want |
| Run was interrupted, or you want to continue | `atx --resume` or `atx --conversation-id <id>` | Continues the same conversation |

Tips:
- Answer its questions with concrete facts ("transform.ps1 is not available; keep all input columns").
- If something is wrong in the result, **fix the rule in the definition** and re-run. Don't
  correct it only in the chat; the next run won't remember it unless learning is on and the
  knowledge item is approved.
- Press Ctrl+C to stop a run.

---

## 8. A typical loop

1. Collect packages + sample inputs + expected SSIS outputs in a git repo.
2. Run (`exec -x -t`), or use the UI (section 9).
3. Read `MIGRATION_NOTES.md` and `validation_summary.md`.
4. Deploy and run the job in Glue, compare with the SSIS output (UI steps 04–05).
5. If something is wrong: change `ssis-to-glue/` (rule or example) → rebuild → publish →
   re-run the package. Record what you changed.

---

## 9. What our migration UI does with AWS Transform

`migration-ui/` is a local web app (`.\start_ui.bat` → http://127.0.0.1:8080). It wraps the
transform so teammates don't need the commands above:

| UI step | What it does |
|---|---|
| **01 Upload** | Saves your `.dtsx` + files (or clones a Git repo) into `migration-ui/sessions/<id>/repo/`; inventory shows target type and risks per package |
| **02 Transform** | Commits the folder to git, then runs `atx custom def exec -n ssis-to-glue-pyspark -p . -x -t -d` under the UI's AWS profile (`pennymac`). Shows the live log; when done, moves generated jobs into `repo/jobs/`, runs the defect scanner, lists files and offers a zip. Needs your approval tick (credit). Demo mode replays saved output without credit |
| **03 Connect AWS** | Profile, region, S3 bucket, prefix, Glue role; read-only connection test |
| **04 Deploy & run** | Per package: uploads the input files the job reads, uploads the script, creates/updates the Glue job (Glue 4.0, 2 × G.1X; JDBC connection only for database jobs), runs it with approval, shows status and CloudWatch logs |
| **05 Validate** | Downloads Glue's output and compares it with the SSIS output: columns, row counts, row-by-row values, totals; PostgreSQL readback for DB jobs; downloadable report |

### Run the application

**First time** (after cloning):
```powershell
git clone git@github.com:harihara-v/SSIS_to_AWS.git
cd SSIS_to_AWS
aws sts get-caller-identity --profile pennymac      # must show 178137476317
```
Needs on PATH: `python` (3.10+), `git`, `aws`, `atx`.

**Start** (from the repo root, PowerShell):
```powershell
.\start_ui.bat demo     # demo mode: Transform replays saved output, no credit used
.\start_ui.bat          # actual mode: Transform calls AWS Transform (uses credit)
```
Or from `migration-ui\`: `.\Start_UI.cmd demo` / `.\Start_UI.cmd`.
In PowerShell the leading `.\` is required.

What happens:
- First start creates `migration-ui\.venv` and installs `requirements.txt` (1–2 minutes).
- The browser opens **http://127.0.0.1:8080**. The app listens on this machine only.
- Leave the terminal open. **Ctrl+C** stops the server. Code changes reload automatically.
- The window uses `AWS_PROFILE=pennymac` unless you set another profile first.

**First use in the browser:**
1. Click **AWS settings** and check: profile `pennymac`, region `ap-southeast-2`, bucket
   `ssis-glue-postgre`, prefix `ssis-migration/`, Glue role `GlueDimLocationRole`.
   **Save and test**: all three checks must be green. Saved to `migration-ui\settings.json`
   (not in git; each person has their own).
2. Step 01: upload `.dtsx` + input CSVs + expected SSIS output CSVs, or clone a Git repo.
3. Step 02: tick approval → **Transform** (actual mode ≈ 10–20 min per small package).
4. Steps 03–05: test AWS, Deploy, Run, Compare.

**Demo mode on a fresh clone:** it replays `pilot/daily_sales_agg`, which isn't in git.
Without that folder, the demo Transform finishes with no files.

**Run manually** (if the launcher fails):
```powershell
cd migration-ui
python -m venv .venv
.venv\Scripts\python.exe -m pip install -r requirements.txt
$env:AWS_PROFILE = "pennymac"
$env:MIGRATION_UI_FAKE_ATX = "1"      # only for demo mode; remove for actual mode
.venv\Scripts\python.exe -m uvicorn app:app --host 127.0.0.1 --port 8080
```

| Problem | Fix |
|---|---|
| `Start_UI.cmd is not recognized` | Use `.\start_ui.bat` (PowerShell needs `.\`) |
| Port 8080 already in use | Stop the other window, or run uvicorn with `--port 8081` |
| AWS check red: expired | `aws login --profile pennymac`, then **Test connection** again |
| Wrong bucket/region | Fix them in **AWS settings** |

The UI uses the same definition and the same run folders described above; look in
`%USERPROFILE%\.aws\atx\custom\` for its runs too (`codeRepositoryPath` in `metadata.json`
points to the session folder).

---

## 10. Quick troubleshooting

| Symptom | Fix |
|---|---|
| `Your session has expired` / token errors | `aws login --profile pennymac` (or `aws sso login --profile pennymac`) |
| `ssis-to-glue-pyspark` not found | Wrong account or region: check `aws sts get-caller-identity` and the profile's region |
| `error: unknown option '--category'` / `--telemetry` needs a value | Old CLI; remove the flag |
| `--target-directory does not exist` on `def get` | Create the folder first |
| Run finished but output is wrong | Read `validation_summary.md` + `MIGRATION_NOTES.md`; fix the rule in `ssis-to-glue/`, publish, re-run |
| Glue job fails with missing `--base_uri` | Deploy with job arguments (the UI fills `base_uri` from settings) |

More context: `HANDOFF.md` (current state), `MIGRATION_PLAN.md` (rollout plan).
