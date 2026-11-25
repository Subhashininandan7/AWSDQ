<#
.SYNOPSIS
    Automated Project-Isolated Runner for AWS SCT SSIS to AWS Glue Migration CLI.
.DESCRIPTION
    Supports project subfolders in input/, prompts user to choose a project
    (or process all), isolates output/ and reports/ per project, and executes AWS SCT.
#>

param(
    [string]$ProjectName
)

$ErrorActionPreference = "Stop"

Write-Host "=================================================================" -ForegroundColor Cyan
Write-Host " AWS SCT SSIS to AWS Glue Migration CLI - Project Runner         " -ForegroundColor Cyan
Write-Host "=================================================================" -ForegroundColor Cyan

# 1. Base directory and paths
$ScriptDir    = $PSScriptRoot
$ConfigFile   = Join-Path $ScriptDir "config.ini"
$Config = @{}
if (Test-Path $ConfigFile) {
    Get-Content $ConfigFile | ForEach-Object {
        $line = $_.Trim()
        if ($line -and -not ($line.StartsWith("#") -or $line.StartsWith(";"))) {
            $parts = $line.Split("=", 2)
            if ($parts.Length -eq 2) {
                $Config[$parts[0].Trim()] = $parts[1].Trim()
            }
        }
    }
}

$BaseInputDir   = if ($Config["INPUT_DIR"])   { $Config["INPUT_DIR"] }   else { Join-Path $ScriptDir "input" }
$BaseOutputDir  = if ($Config["OUTPUT_DIR"])  { $Config["OUTPUT_DIR"] }  else { Join-Path $ScriptDir "output" }
$BaseReportsDir = if ($Config["REPORTS_DIR"]) { $Config["REPORTS_DIR"] } else { Join-Path $ScriptDir "reports" }
$BaseProjectDir = if ($Config["PROJECT_DIR"]) { $Config["PROJECT_DIR"] } else { Join-Path $ScriptDir "sct_project" }
$SctBatchCmd    = if ($Config["SCT_BATCH_CMD"]) { $Config["SCT_BATCH_CMD"] } else { "C:\Program Files\AWS Schema Conversion Tool\app\RunSCTBatch.cmd" }

if (-not (Test-Path $SctBatchCmd)) {
    Write-Error "[FATAL] AWS SCT batch runner not found at: '$SctBatchCmd'. Please verify your AWS Schema Conversion Tool installation."
    pause
    exit 1
}

# 2. Discover Project Subfolders in input/
$Subfolders = Get-ChildItem -Path $BaseInputDir -Directory -ErrorAction SilentlyContinue | Where-Object {
    (Get-ChildItem -Path $_.FullName -Filter *.dtsx -Recurse).Count -gt 0
}

$SelectedProjects = @()

if ($ProjectName) {
    # Explicit parameter
    $TargetDir = Join-Path $BaseInputDir $ProjectName
    if (-not (Test-Path $TargetDir)) {
        Write-Error "[ERROR] Project directory '$TargetDir' does not exist."
        pause
        exit 1
    }
    $SelectedProjects = @($ProjectName)
} elseif ($Subfolders.Count -gt 0) {
    # Interactive Selection Menu
    Write-Host "`n[*] Discovered SSIS Project Folders in 'input\':" -ForegroundColor Yellow
    for ($i = 0; $i -lt $Subfolders.Count; $i++) {
        $pkgCount = (Get-ChildItem -Path $Subfolders[$i].FullName -Filter *.dtsx -Recurse).Count
        Write-Host "  [$($i + 1)] $($Subfolders[$i].Name) ($pkgCount package(s))" -ForegroundColor White
    }
    Write-Host "  [A] Process ALL Projects" -ForegroundColor Cyan
    Write-Host "  [D] Process entire root input\ folder" -ForegroundColor Gray

    $choice = Read-Host "`nEnter your choice (1-$($Subfolders.Count), A, or D)"
    $choice = $choice.Trim().ToUpper()

    if ($choice -eq "A") {
        $SelectedProjects = $Subfolders | ForEach-Object { $_.Name }
    } elseif ($choice -eq "D" -or $choice -eq "") {
        $SelectedProjects = @("")
    } elseif ($choice -match '^\d+$' -and [int]$choice -ge 1 -and [int]$choice -le $Subfolders.Count) {
        $SelectedProjects = @($Subfolders[[int]$choice - 1].Name)
    } else {
        Write-Warning "Invalid selection. Defaulting to root input\ folder."
        $SelectedProjects = @("")
    }
} else {
    $SelectedProjects = @("")
}

# 3. Process Each Selected Project
foreach ($proj in $SelectedProjects) {
    if ($proj -ne "") {
        $EffInput   = Join-Path $BaseInputDir $proj
        $EffOutput  = Join-Path $BaseOutputDir $proj
        $EffReports = Join-Path $BaseReportsDir $proj
        $EffProject = Join-Path $BaseProjectDir $proj
        Write-Host "`n=================================================================" -ForegroundColor Green
        Write-Host " >>> Running AWS SCT Migration for Project: [$proj] <<<" -ForegroundColor Green
        Write-Host "=================================================================" -ForegroundColor Green
    } else {
        $EffInput   = $BaseInputDir
        $EffOutput  = $BaseOutputDir
        $EffReports = $BaseReportsDir
        $EffProject = $BaseProjectDir
        Write-Host "`n=================================================================" -ForegroundColor Green
        Write-Host " >>> Running AWS SCT Migration for Root input\ <<<" -ForegroundColor Green
        Write-Host "=================================================================" -ForegroundColor Green
    }

    # Ensure target project directories exist
    @($EffInput, $EffOutput, $EffReports, $EffProject) | ForEach-Object {
        if (-not (Test-Path $_)) {
            New-Item -ItemType Directory -Path $_ -Force | Out-Null
        }
    }

    $DtsxFiles = Get-ChildItem -Path $EffInput -Filter *.dtsx -Recurse -ErrorAction SilentlyContinue
    if ($DtsxFiles.Count -eq 0) {
        Write-Warning "No .dtsx packages found in '$EffInput'. Skipping."
        continue
    }

    Write-Host "[+] Found $($DtsxFiles.Count) package(s):" -ForegroundColor White
    $DtsxFiles | ForEach-Object { Write-Host "    - $($_.Name)" -ForegroundColor Gray }

    # Resolve direct host directory for AWS SCT (SCT requires host to be the folder directly containing .dtproj or .dtsx)
    $SctHostDir = $EffInput
    $directFiles = Get-ChildItem -Path $EffInput -Filter *.dtsx -ErrorAction SilentlyContinue
    $directProj  = Get-ChildItem -Path $EffInput -Filter *.dtproj -ErrorAction SilentlyContinue

    if ($directFiles.Count -eq 0 -and $directProj.Count -eq 0) {
        $subProj = Get-ChildItem -Path $EffInput -Filter *.dtproj -Recurse -ErrorAction SilentlyContinue |
            Where-Object { $_.FullName -notmatch '\\(bin|obj)\\' } | Select-Object -First 1
        if ($subProj) {
            $SctHostDir = $subProj.DirectoryName
            Write-Host "[+] Auto-detected nested SSIS project directory: $SctHostDir" -ForegroundColor Cyan
        } else {
            $firstDtsx = $DtsxFiles | Where-Object { $_.FullName -notmatch '\\(bin|obj)\\' } | Select-Object -First 1
            if ($firstDtsx) {
                $SctHostDir = $firstDtsx.DirectoryName
                Write-Host "[+] Auto-detected nested SSIS package directory: $SctHostDir" -ForegroundColor Cyan
            }
        }
    }

    # Generate isolated .scts scenario script without UTF-8 BOM
    $Timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
    $ProjectTag = if ($proj) { $proj } else { "Root" }
    $SctProjectName = "SSIS_${ProjectTag}_${Timestamp}"
    $SctsScriptPath = Join-Path $EffProject "workflow.scts"

    $SctsContent = @"
CreateProject
    -name: '$SctProjectName'
    -directory: '$EffProject'
/

AddSource
    -name: 'SSIS_SOURCE'
    -vendor: 'SSIS'
    -host: '$SctHostDir'
/

AddServerMapping
    -sourceTreePath: 'ETL.SSIS_SOURCE'
    -targetTreePath: 'ETL.<Glue (virtual)>'
/

CreateReport
    -treePath: 'ETL.SSIS_SOURCE.Packages'
/

SaveReportPDF
    -file: '$EffReports\SSIS_Assessment_Report.pdf'
/

SaveReportCSV
    -directory: '$EffReports'
/

Convert
    -treePath: 'ETL.SSIS_SOURCE.Packages'
/

SaveToLocalFolder
    -treePath: 'ETL.<Glue (virtual)>.Package scripts'
    -directory: '$EffOutput\glue_scripts'
/

SaveProject
/
"@

    $Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($SctsScriptPath, $SctsContent, $Utf8NoBom)
    Write-Host "[+] Generated Clean SCT Scenario: $SctsScriptPath" -ForegroundColor Green

    # Launch AWS SCT Batch CLI
    Write-Host "[*] Executing AWS Schema Conversion Tool CLI..." -ForegroundColor Yellow
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $SctBatchCmd
    $psi.Arguments = "--pathtoscts `"$SctsScriptPath`" --messagelevel INFO"
    $psi.UseShellExecute = $false
    $proc = [System.Diagnostics.Process]::Start($psi)
    $proc.WaitForExit()

    if ($proc.ExitCode -eq 0) {
        Write-Host "`n[SUCCESS] Migration completed for project: [$ProjectTag]" -ForegroundColor Green
        Write-Host "  - Assessment Report PDF : $EffReports\SSIS_Assessment_Report.pdf" -ForegroundColor White
        Write-Host "  - Itemized Action CSVs  : $EffReports\SSIS_SOURCE" -ForegroundColor White
        Write-Host "  - Converted PySpark Code: $EffOutput\glue_scripts\" -ForegroundColor White
        Write-Host "    (Look inside '0. create-body-script\' for the actual Python scripts)" -ForegroundColor Yellow
    } else {
        Write-Host "`n[ERROR] AWS SCT CLI failed for project [$ProjectTag] with exit code $($proc.ExitCode)." -ForegroundColor Red
    }
}

Write-Host "`n=================================================================" -ForegroundColor Cyan

