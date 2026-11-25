param(
    [string]$Destination = 'D:\Validation\SSIS_to_AWS-main'
)
$ErrorActionPreference = 'Stop'
$Source = Split-Path -Parent $MyInvocation.MyCommand.Path
$srcUi = Join-Path $Source 'migration-ui'
$dstUi = Join-Path $Destination 'migration-ui'
if (!(Test-Path (Join-Path $srcUi 'app.py'))) { throw 'Run this installer from the extracted SSIS_to_AWS-main folder.' }
New-Item -ItemType Directory -Force -Path $dstUi | Out-Null
$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backup = Join-Path $Destination ("migration-ui-backup-" + $timestamp)
New-Item -ItemType Directory -Force -Path $backup | Out-Null
$protected = @('settings.json', 'postgres_parity.json', 'change_tracking.json')
# This installer does not remove or replace sessions, migration outputs, Python environment,
# existing AWS settings, or a previously verified destination mapping.
$files = Get-ChildItem $srcUi -Recurse -File | Where-Object {
    $relative = $_.FullName.Substring($srcUi.Length + 1).Replace('/', '\')
    -not ($relative -match '^(sessions|\.venv|__pycache__|\.pytest_cache|validation_evidence|validation_s3_cache)\\' -or
          $relative -match '\\(__pycache__|\.pytest_cache|\.git)\\' -or
          $relative -match '\.pyc$')
}
foreach ($file in $files) {
    $relative = $file.FullName.Substring($srcUi.Length + 1)
    $target = Join-Path $dstUi $relative
    if ($protected -contains $relative -and (Test-Path $target)) {
        Write-Host "Preserved existing configuration: $relative"
        continue
    }
    if (Test-Path $target) {
        $old = Join-Path $backup $relative
        New-Item -ItemType Directory -Force -Path (Split-Path $old -Parent) | Out-Null
        Copy-Item -LiteralPath $target -Destination $old -Force
    }
    New-Item -ItemType Directory -Force -Path (Split-Path $target -Parent) | Out-Null
    Copy-Item -LiteralPath $file.FullName -Destination $target -Force
}
Write-Host "Updated application: $dstUi"
Write-Host "Backup of replaced files: $backup"
Write-Host 'Sessions, user configuration and existing virtual environment were kept.'
Write-Host 'Next: restart migration-ui\Start_UI.cmd. Existing Glue jobs do not need redeployment.'
