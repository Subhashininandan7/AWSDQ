<#
.SYNOPSIS
    SSIS Package Version and AWS SCT Compatibility Auditor.
.DESCRIPTION
    Scans project subfolders in input/, detects PackageFormatVersion and SSIS release,
    and identifies which packages require upgrade before AWS SCT migration.
#>

param(
    [string]$ProjectName
)

$ErrorActionPreference = "Stop"

Write-Host "=================================================================" -ForegroundColor Cyan
Write-Host " SSIS Package Version & AWS SCT Compatibility Auditor            " -ForegroundColor Cyan
Write-Host "=================================================================" -ForegroundColor Cyan

$ScriptDir    = $PSScriptRoot
$InputDir     = Join-Path $ScriptDir "input"
$PythonScript = if (Test-Path (Join-Path $ScriptDir "classifier\main.py")) {
    Join-Path $ScriptDir "classifier\main.py"
} else {
    Join-Path $ScriptDir "ssis-classifier\main.py"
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
    $TargetDir = Join-Path $InputDir $ProjectName
    if (-not (Test-Path $TargetDir)) {
        Write-Error "[ERROR] Project directory '$TargetDir' does not exist."
        pause
        exit 1
    }
    $SelectedProjects = @($ProjectName)
} elseif ($Subfolders.Count -gt 0) {
    Write-Host "`n[*] Discovered SSIS Projects in 'input\':" -ForegroundColor Yellow
    for ($i = 0; $i -lt $Subfolders.Count; $i++) {
        $pkgCount = (Get-ChildItem -Path $Subfolders[$i].FullName -Filter *.dtsx -Recurse).Count
        Write-Host "  [$($i + 1)] $($Subfolders[$i].Name) ($pkgCount package(s))" -ForegroundColor White
    }
    Write-Host "  [A] Audit ALL Projects" -ForegroundColor Cyan
    Write-Host "  [D] Audit entire root input\ folder" -ForegroundColor Gray

    $choice = Read-Host "`nEnter your choice (1-$($Subfolders.Count), A, or D)"
    $choice = $choice.Trim().ToUpper()

    if ($choice -eq "A") {
        $SelectedProjects = $Subfolders | ForEach-Object { $_.Name }
    } elseif ($choice -eq "D" -or $choice -eq "") {
        $SelectedProjects = @("")
    } elseif ($choice -match '^\d+$' -and [int]$choice -ge 1 -and [int]$choice -le $Subfolders.Count) {
        $SelectedProjects = @($Subfolders[[int]$choice - 1].Name)
    } else {
        Write-Warning "Defaulting to entire root input\ folder."
        $SelectedProjects = @("")
    }
} else {
    $SelectedProjects = @("")
}

# 2. Run Version Check for each selected project
foreach ($proj in $SelectedProjects) {
    $EffInput = if ($proj -ne "") { Join-Path $InputDir $proj } else { $InputDir }
    Write-Host "`n>>> Auditing Project: [$(if ($proj) { $proj } else { 'Root input\' })] <<<" -ForegroundColor Green

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = "python"
    $psi.Arguments = "`"$PythonScript`" check-version --input `"$EffInput`""
    $psi.UseShellExecute = $false

    $proc = [System.Diagnostics.Process]::Start($psi)
    $proc.WaitForExit()

    if ($proc.ExitCode -ne 0) {
        Write-Host "[ERROR] Version audit encountered an issue (Exit Code $($proc.ExitCode))." -ForegroundColor Red
    }
}

Write-Host "`n=================================================================" -ForegroundColor Cyan

