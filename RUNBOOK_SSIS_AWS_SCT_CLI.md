# AWS SCT CLI Runbook: SSIS to AWS Glue Migration Assessment & Conversion

This runbook guides any engineer through executing the **AWS Schema Conversion Tool (AWS SCT)** in **Headless CLI / Batch Mode** to analyze Microsoft SSIS packages and generate AWS Glue migration artifacts.

---

## 1. Prerequisites & Environment Setup

### 1.1. System Requirements
* **Operating System:** Windows 10/11 or Windows Server (64-bit).
* **AWS Schema Conversion Tool (SCT):** Version 1.0.670+ installed.
  * Default Path: `C:\Program Files\AWS Schema Conversion Tool\`
  * Includes bundled Java runtime at: `C:\Program Files\AWS Schema Conversion Tool\runtime\bin\java.exe`
* **Directory Structure:**
  Place your project files in a dedicated workspace (e.g., `C:\ssis_to_aws\`):
  ```text
  ssis_to_aws/
  ├── input/                                # Place .dtsx package files here
  │   └── daily_sales_agg.dtsx
  ├── output/                               # Assessment reports & Glue scripts output
  ├── sct_project/                          # SCT internal project metadata
  ├── ssis_migration_cli_workflow.scts      # SCT CLI scenario script
  ├── run_sct_migration.ps1                 # Automated PowerShell runner
  └── run_sct_migration.bat                 # Automated 1-click Batch runner
  ```

---

## 2. Quick Start (1-Click Run)

### Option A: Using PowerShell (Recommended)
Open PowerShell in the workspace directory and execute:
```powershell
.\run_sct_migration.ps1
```

### Option B: Using Windows Command Prompt / Double-Click
Double-click `run_sct_migration.bat` or run:
```cmd
run_sct_migration.bat
```

---

## 3. Manual Step-by-Step Command Execution

If you prefer running commands manually without the helper wrapper:

### Step 1: Prepare the `.scts` Script
Create a script named `migration_workflow.scts` (**Must be saved as UTF-8 WITHOUT BOM**):

```scts
CreateProject
    -name: 'SSIS_CLI_Analysis'
    -directory: 'C:\ssis_to_aws\sct_project'
/

AddSource
    -name: 'SSIS_SOURCE'
    -vendor: 'SSIS'
    -host: 'C:\ssis_to_aws\input'
/

AddServerMapping
    -sourceTreePath: 'ETL.SSIS_SOURCE'
    -targetTreePath: 'ETL.<Glue (virtual)>'
/

CreateReport
    -treePath: 'ETL.SSIS_SOURCE.Packages'
/

SaveReportPDF
    -file: 'C:\ssis_to_aws\output\SSIS_Assessment_Report.pdf'
/

SaveReportCSV
    -directory: 'C:\ssis_to_aws\output'
/

Convert
    -treePath: 'ETL.SSIS_SOURCE.Packages'
/

SaveToLocalFolder
    -treePath: 'ETL.<Glue (virtual)>.Package scripts'
    -directory: 'C:\ssis_to_aws\output\glue_scripts'
/

SaveProject
/
```

### Step 2: Execute SCT Batch Runner
Execute from Command Prompt or PowerShell:
```cmd
"C:\Program Files\AWS Schema Conversion Tool\app\RunSCTBatch.cmd" --pathtoscts "C:\ssis_to_aws\migration_workflow.scts" --messagelevel "INFO"
```

---

## 4. Understanding the Script Syntax & Logic

| SCT Command | Parameter | Meaning / Purpose |
| :--- | :--- | :--- |
| `CreateProject` | `-name`, `-directory` | Creates the offline SCT project workspace. |
| `AddSource` | `-vendor: 'SSIS'` | Specifies SSIS as the source engine. |
| | `-host: '<folder>'` | **Crucial:** Points to the directory where `.dtsx` files reside. |
| `AddServerMapping` | `-sourceTreePath: 'ETL.SSIS_SOURCE'` | Root path for source SSIS objects. |
| | `-targetTreePath: 'ETL.<Glue (virtual)>'` | Targets AWS Glue without requiring active AWS account credentials. |
| `CreateReport` | `-treePath: 'ETL.SSIS_SOURCE.Packages'` | Analyzes control flows, data flows, components, and SQL statements. |
| `SaveReportPDF` | `-file: '<path>.pdf'` | Outputs the executive visual migration report. |
| `SaveReportCSV` | `-directory: '<folder>'` | Outputs machine-readable action items and summary CSVs. |
| `Convert` | `-treePath: 'ETL.SSIS_SOURCE.Packages'` | Transforms SSIS tasks & pipelines into PySpark / AWS Glue code. |
| `SaveToLocalFolder`| `-treePath: 'ETL.<Glue (virtual)>.Package scripts'` | Dumps the generated Python Glue scripts to disk. |
| `SaveProject` | *(none)* | Saves all metadata and conversions to the `.sct` project file. |

> **Format Rule:** Every command statement must end with `/` on a new line, and argument values must use single quotes `'value'`.

---

## 5. Output Deliverables Generated

Once the script completes, check the `output/` folder:

1. **`SSIS_Assessment_Report.pdf`**:
   Executive-level report with graphs, conversion percentages, and action item details.
2. **`output/SSIS_SOURCE/3cGlue (virtual)3e/`**:
   * `..._Summary.csv`: Statistics of automatically converted objects vs manual action items.
   * `..._Action_Items_Summary.csv`: Action items with issue codes, complexity rating, and remediation advice.
3. **`output/glue_scripts/Amazon Glue-<timestamp>/0. create-body-script/`**:
   * `0. <package_name>.<package_name>.py`: Main orchestration Glue job with execution logging.
   * `1. <package_name>.<dataflow_task>.py`: Fully transformed PySpark data pipeline (joins, filters, aggregations, target load).
   * `2. <package_name>.variables.py`: Package variables and configuration parameters.

---

## 6. Troubleshooting Common Pitfalls

| Symptom / Error | Root Cause | Solution |
| :--- | :--- | :--- |
| `AntlrParsingException at line 1:0` | File was saved with UTF-8 BOM (`\xEF\xBB\xBF`). | Save `.scts` file with **UTF-8 without BOM** or **ASCII**. |
| `Illegal argument: packagesfolder` | Using outdated documentation parameter. | In AWS SCT CLI, pass the package directory using `-host: 'path'`. |
| `Unexpected error opening jar` | JVM signature file limit exceeded. | Run via `RunSCTBatch.cmd` which passes `-Djdk.jar.maxSignatureFileSize=50000000`. |
| `Unsupported database vendor on OpenProject` | `OpenProject` in CLI has strict vendor checks for SSIS. | Use `CreateProject` in your batch script to run fresh conversions idempotently. |

