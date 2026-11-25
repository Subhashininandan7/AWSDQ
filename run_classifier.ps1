<#
.SYNOPSIS
    Interactive SSIS Pre-Migration Package Classifier Runner.
.DESCRIPTION
    Discovers project subfolders in input/, prompts user to choose a project
    (or process all), and outputs reports to dedicated project subfolders.
#>

param(
    [string]$ProjectName
)

$ErrorActionPreference = "Stop"

Write-Host "=================================================================" -ForegroundColor Cyan
Write-Host " SSIS Pre-Migration Classification Engine - Project Runner       " -ForegroundColor Cyan
Write-Host "=================================================================" -ForegroundColor Cyan

$ScriptDir   = $PSScriptRoot
$PythonScript = if (Test-Path (Join-Path $ScriptDir "classifier\main.py")) {
    Join-Path $ScriptDir "classifier\main.py"
} else {
    Join-Path $ScriptDir "ssis-classifier\main.py"
}

# Read config.ini so INPUT_DIR / REPORTS_DIR overrides behave the same as in run_migration.ps1.
$ConfigFile = Join-Path $ScriptDir "config.ini"
$Config = @{}
if (Test-Path $ConfigFile) {
    Get-Content $ConfigFile | ForEach-Object {
        $line = $_.Trim()
        if ($line -and -not ($line.StartsWith("#") -or $line.StartsWith(";"))) {
            $parts = $line.Split("=", 2)
            if ($parts.Length -eq 2) { $Config[$parts[0].Trim()] = $parts[1].Trim() }
        }
    }
}
$InputDir   = if ($Config["INPUT_DIR"])   { $Config["INPUT_DIR"] }   else { Join-Path $ScriptDir "input" }
$ReportsBase = if ($Config["REPORTS_DIR"]) { $Config["REPORTS_DIR"] } else { Join-Path $ScriptDir "reports" }
$ReportsDir = Join-Path $ReportsBase "classification"

# Resolve the Python executable (prefer 'python', fall back to the 'py' launcher)
# to match 01_check_environment.bat, which accepts either.
$PythonExe = $null
$pyCmd = Get-Command "python" -ErrorAction SilentlyContinue
if (-not $pyCmd) { $pyCmd = Get-Command "py" -ErrorAction SilentlyContinue }
if ($pyCmd) { $PythonExe = $pyCmd.Source }
if (-not $PythonExe) {
    Write-Error "[FATAL] Python was not found on PATH. Install Python 3.8+ (check 'Add python.exe to PATH') or run 01_check_environment.bat."
    pause
    exit 1
}

if (-not (Test-Path $PythonScript)) {
    Write-Error "[FATAL] Classifier entrypoint not found at: '$PythonScript'"
    pause
    exit 1
}

# 1. Discover Project Subfolders in input/
$Subfolders = Get-ChildItem -Path $InputDir -Directory -ErrorAction SilentlyContinue | Where-Object {
    (Get-ChildItem -Path $_.FullName -Filter *.dtsx -Recurse).Count -gt 0
}

$SelectedProjects = @()

if ($ProjectName) {
    # Passed explicitly via CLI parameter
    $TargetDir = Join-Path $InputDir $ProjectName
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
        Write-Warning "Invalid selection. Defaulting to entire root input\ folder."
        $SelectedProjects = @("")
    }
} else {
    # No subfolders, process root input folder
    $SelectedProjects = @("")
}

# 2. Run Classification for each selected project
foreach ($proj in $SelectedProjects) {
    if ($proj -ne "") {
        $EffInput   = Join-Path $InputDir $proj
        $EffOutput  = Join-Path $ReportsDir $proj
        Write-Host "`n>>> Processing Project: [$proj] <<<" -ForegroundColor Green
    } else {
        $EffInput   = $InputDir
        $EffOutput  = $ReportsDir
        Write-Host "`n>>> Processing All Packages in root input\ <<<" -ForegroundColor Green
    }

    New-Item -ItemType Directory -Path $EffOutput -Force | Out-Null

    $cmdArgs = "analyze --input `"$EffInput`" --output `"$EffOutput`""
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $PythonExe
    $psi.Arguments = "`"$PythonScript`" $cmdArgs"
    $psi.UseShellExecute = $false
    
    $proc = [System.Diagnostics.Process]::Start($psi)
    $proc.WaitForExit()

    if ($proc.ExitCode -eq 0) {
        Write-Host "[SUCCESS] Classification reports generated in: $EffOutput" -ForegroundColor Green
        Write-Host "  - HTML Dashboard: $EffOutput\classification_report.html" -ForegroundColor White
        Write-Host "  - Summary CSV   : $EffOutput\classification_summary.csv" -ForegroundColor White
    } else {
        Write-Host "[ERROR] Classification failed for project '$proj' with exit code $($proc.ExitCode)." -ForegroundColor Red
    }
}

Write-Host "`n=================================================================" -ForegroundColor Cyan

