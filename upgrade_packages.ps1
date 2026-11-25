<#
.SYNOPSIS
    1-Click SSIS Package & Project Automated Upgrade Engine.
.DESCRIPTION
    Transpiles legacy SSIS 2005 / 2008 / 2008 R2 packages to SSIS 2016 (PackageFormatVersion 8).
    Extracts .dtsConfig files into modern .conmgr connection files and synthesizes a modern .dtproj manifest.
    Outputs a ready-to-run upgraded project inside input/<Project>_Upgraded_2016/ for AWS SCT.
#>

param(
    [string]$ProjectName
)

$ErrorActionPreference = "Stop"

Write-Host "=================================================================" -ForegroundColor Cyan
Write-Host " SSIS Automated Package Upgrade Engine (SSIS 2005/2008 -> 2016)  " -ForegroundColor Cyan
Write-Host "=================================================================" -ForegroundColor Cyan

$ScriptDir    = $PSScriptRoot
$InputDir     = Join-Path $ScriptDir "input"
$PythonScript = if (Test-Path (Join-Path $ScriptDir "classifier\main.py")) {
    Join-Path $ScriptDir "classifier\main.py"
} else {
    Join-Path $ScriptDir "ssis-classifier\main.py"
}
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

# Auto-detect Microsoft SSISUpgrade.exe
$SsisUpgradeExe = if ($Config["SSIS_UPGRADE_CMD"]) { $Config["SSIS_UPGRADE_CMD"] } else { $null }
if (-not $SsisUpgradeExe -or -not (Test-Path $SsisUpgradeExe)) {
    $searchRoots = @(
        "C:\Program Files (x86)\Microsoft SQL Server",
        "C:\Program Files\Microsoft SQL Server"
    )
    foreach ($root in $searchRoots) {
        if (Test-Path $root) {
            $found = Get-ChildItem -Path $root -Filter "SSISUpgrade.exe" -Recurse -Depth 4 -ErrorAction SilentlyContinue |
                     Sort-Object FullName -Descending | Select-Object -First 1
            if ($found) {
                $SsisUpgradeExe = $found.FullName
                break
            }
        }
    }
}

if ($SsisUpgradeExe -and (Test-Path $SsisUpgradeExe)) {
    Write-Host "`n[*] Upgrade Engine Status: Dual-Backend Available" -ForegroundColor Green
    Write-Host "  - Microsoft SSISUpgrade : $SsisUpgradeExe" -ForegroundColor White
    Write-Host "  - Native Engine        : Python AST Transpiler (Built-in)" -ForegroundColor White
} else {
    Write-Host "`n[*] Upgrade Engine Status: Native Engine Active" -ForegroundColor Green
    Write-Host "  - Microsoft SSISUpgrade.exe not found on system (standard developer setup)." -ForegroundColor Gray
    Write-Host "  - Using built-in native upgrade engine (zero dependencies required)." -ForegroundColor Gray
}

if (-not (Test-Path $PythonScript)) {
    Write-Error "[FATAL] Classifier entrypoint not found at: '$PythonScript'"
    pause
    exit 1
}

# 1. Discover Project Subfolders in input/ (excluding already upgraded ones)
$Subfolders = Get-ChildItem -Path $InputDir -Directory -ErrorAction SilentlyContinue | Where-Object {
    $_.Name -notmatch '_Upgraded' -and (Get-ChildItem -Path $_.FullName -Filter *.dtsx -Recurse).Count -gt 0
}

$SelectedProjects = @()

if ($ProjectName) {
    $TargetDir = Join-Path $InputDir $ProjectName
    if (-not (Test-Path $TargetDir)) {
        Write-Error "[ERROR] Project directory '$TargetDir' does not exist."
        pause
        exit 1
    }
    $SelectedProjects = @($ProjectName)
} elseif ($Subfolders.Count -gt 0) {
    Write-Host "`n[*] Discovered Source SSIS Projects in 'input\':" -ForegroundColor Yellow
    for ($i = 0; $i -lt $Subfolders.Count; $i++) {
        $pkgCount = (Get-ChildItem -Path $Subfolders[$i].FullName -Filter *.dtsx -Recurse).Count
        Write-Host "  [$($i + 1)] $($Subfolders[$i].Name) ($pkgCount package(s))" -ForegroundColor White
    }
    Write-Host "  [A] Upgrade ALL Projects" -ForegroundColor Cyan

    $choice = Read-Host "`nEnter your choice (1-$($Subfolders.Count) or A)"
    $choice = $choice.Trim().ToUpper()

    if ($choice -eq "A") {
        $SelectedProjects = $Subfolders | ForEach-Object { $_.Name }
    } elseif ($choice -match '^\d+$' -and [int]$choice -ge 1 -and [int]$choice -le $Subfolders.Count) {
        $SelectedProjects = @($Subfolders[[int]$choice - 1].Name)
    } else {
        Write-Warning "Invalid choice. Exiting."
        exit 0
    }
} else {
    Write-Host "[INFO] No SSIS projects found in 'input\'." -ForegroundColor Yellow
    exit 0
}

# 2. Select Upgrade Backend Mode (if Microsoft tool is available)
$UseMsUpgrade = $false
if ($SsisUpgradeExe -and (Test-Path $SsisUpgradeExe)) {
    Write-Host "`nSelect Upgrade Engine:" -ForegroundColor Yellow
    Write-Host "  [1] Built-in Automated Engine (Recommended - Instant, flattens & creates .dtproj/.conmgr for SCT)" -ForegroundColor White
    Write-Host "  [2] Microsoft SSISUpgrade.exe Wizard (Launches official Microsoft GUI tool)" -ForegroundColor White
    $modeChoice = Read-Host "`nEnter choice (1 or 2, default 1)"
    if ($modeChoice.Trim() -eq "2") {
        $UseMsUpgrade = $true
    }
}

# 3. Run Upgrade for each selected project
foreach ($proj in $SelectedProjects) {
    $EffInput  = Join-Path $InputDir $proj
    $EffOutput = Join-Path $InputDir "${proj}_Upgraded_2016"

    Write-Host "`n>>> Modernizing Project: [$proj] -> [${proj}_Upgraded_2016] <<<" -ForegroundColor Green

    if ($UseMsUpgrade) {
        Write-Host "Launching Microsoft SSIS Upgrade Wizard..." -ForegroundColor Cyan
        Write-Host "Please complete the wizard. Source: $EffInput | Target: $EffOutput" -ForegroundColor Gray
        $msProc = Start-Process -FilePath $SsisUpgradeExe -PassThru -Wait
        
        Write-Host "Synthesizing modern .dtproj and .conmgr manifest for AWS SCT compatibility..." -ForegroundColor Cyan
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = "python"
        $psi.Arguments = "`"$PythonScript`" upgrade --input `"$EffOutput`" --output `"$EffOutput`" --name `"$proj`""
        $psi.UseShellExecute = $false
        $proc = [System.Diagnostics.Process]::Start($psi)
        $proc.WaitForExit()
    } else {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = "python"
        $psi.Arguments = "`"$PythonScript`" upgrade --input `"$EffInput`" --output `"$EffOutput`" --name `"$proj`""
        $psi.UseShellExecute = $false

        $proc = [System.Diagnostics.Process]::Start($psi)
        $proc.WaitForExit()
    }

    if ($proc.ExitCode -eq 0) {
        Write-Host "`n[SUCCESS] Project modernized successfully!" -ForegroundColor Green
        Write-Host "  New Upgraded Project : $EffOutput" -ForegroundColor White
        Write-Host "  Target SSIS Version  : SSIS 2016 (PackageFormatVersion 8)" -ForegroundColor White
        Write-Host "`nNext Step: Run '04_run_classifier.bat' or '05_run_migration.bat' and select '${proj}_Upgraded_2016'!" -ForegroundColor Yellow
    } else {
        Write-Host "[ERROR] Upgrade failed with exit code $($proc.ExitCode)." -ForegroundColor Red
    }
}

Write-Host "`n=================================================================" -ForegroundColor Cyan
