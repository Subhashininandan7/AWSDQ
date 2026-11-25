<#
.SYNOPSIS
    Prerequisite and Environment Verifier for SSIS to AWS Migration Toolkit.
#>

$ErrorActionPreference = "Continue"

Write-Host "=================================================================" -ForegroundColor Cyan
Write-Host " SSIS to AWS Migration Toolkit - Environment Check               " -ForegroundColor Cyan
Write-Host "=================================================================" -ForegroundColor Cyan

$ScriptDir   = $PSScriptRoot
$ConfigFile  = Join-Path $ScriptDir "config.ini"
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

$SctBatchCmd = if ($Config["SCT_BATCH_CMD"]) { $Config["SCT_BATCH_CMD"] } else { "C:\Program Files\AWS Schema Conversion Tool\app\RunSCTBatch.cmd" }

$AllOk = $true

# 1. Check Python
Write-Host "`n[1] Checking Python Installation..." -ForegroundColor Yellow
$PythonCmd = Get-Command "python" -ErrorAction SilentlyContinue
if (-not $PythonCmd) {
    $PythonCmd = Get-Command "py" -ErrorAction SilentlyContinue
}

if ($PythonCmd) {
    $pyVer = & $PythonCmd.Source --version 2>&1
    Write-Host "  [OK] Python detected: $pyVer" -ForegroundColor Green
    Write-Host "       Binary Path: $($PythonCmd.Source)" -ForegroundColor Gray
} else {
    Write-Host "  [MISSING] Python is not installed or not in your system PATH." -ForegroundColor Red
    Write-Host "       Download Python 3.8+ from: https://www.python.org/downloads/" -ForegroundColor White
    Write-Host "       IMPORTANT: Check 'Add python.exe to PATH' during installation!" -ForegroundColor Yellow
    $AllOk = $false
}

# 2. Check AWS Schema Conversion Tool (AWS SCT)
Write-Host "`n[2] Checking AWS Schema Conversion Tool (AWS SCT)..." -ForegroundColor Yellow
if (Test-Path $SctBatchCmd) {
    Write-Host "  [OK] AWS SCT Batch CLI detected at:" -ForegroundColor Green
    Write-Host "       $SctBatchCmd" -ForegroundColor Gray
} else {
    Write-Host "  [MISSING] AWS SCT Batch runner not found at:" -ForegroundColor Red
    Write-Host "       $SctBatchCmd" -ForegroundColor Red
    Write-Host "       Download AWS SCT from: https://docs.aws.amazon.com/SchemaConversionTool/latest/userguide/CHAP_Installing.html" -ForegroundColor White
    Write-Host "       If installed in a custom directory, update SCT_BATCH_CMD in 'config.ini'." -ForegroundColor Yellow
    $AllOk = $false
}

# 3. Check Toolkit Directories
Write-Host "`n[3] Checking Toolkit Folders..." -ForegroundColor Yellow
$ClassifierName = if (Test-Path (Join-Path $ScriptDir "classifier")) { "classifier" } elseif (Test-Path (Join-Path $ScriptDir "ssis-classifier")) { "ssis-classifier" } else { "classifier" }

@($ClassifierName, "input", "output", "reports") | ForEach-Object {
    $p = Join-Path $ScriptDir $_
    if (Test-Path $p) {
        Write-Host "  [OK] Folder present: $_" -ForegroundColor Green
    } else {
        New-Item -ItemType Directory -Path $p -Force | Out-Null
        Write-Host "  [CREATED] Created folder: $_" -ForegroundColor Cyan
    }
}

# Final Verdict
Write-Host "`n=================================================================" -ForegroundColor Cyan
if ($AllOk) {
    Write-Host " [SUCCESS] Environment is 100% ready!" -ForegroundColor Green
    Write-Host " You can proceed to:" -ForegroundColor White
    Write-Host "   1. Run '02_check_version.bat'    to audit package versions & SCT compatibility." -ForegroundColor White
    Write-Host "   2. Run '03_upgrade_packages.bat' if you have legacy SSIS 2005/2008 packages." -ForegroundColor White
    Write-Host "   3. Run '04_run_classifier.bat'   to triage package complexity & build wave order." -ForegroundColor White
    Write-Host "   4. Run '05_run_migration.bat'    to convert packages to AWS Glue PySpark." -ForegroundColor White
} else {
    Write-Host " [WARNING] Some prerequisites are missing. Please review the items above." -ForegroundColor Yellow
}
Write-Host "=================================================================" -ForegroundColor Cyan

