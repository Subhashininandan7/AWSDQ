@ECHO OFF
REM ==============================================================================
REM  1-Click Runner for AWS SCT SSIS to AWS Glue Migration CLI Automation Toolkit
REM  Supports project-isolated subfolders inside input\ and output\
REM ==============================================================================
SETLOCAL EnableDelayedExpansion

SET "TOOLKIT_DIR=%~dp0"
CD /D "%TOOLKIT_DIR%"

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%TOOLKIT_DIR%run_migration.ps1" %*

IF %ERRORLEVEL% NEQ 0 (
    ECHO.
    ECHO [ERROR] Migration workflow failed with error code %ERRORLEVEL%.
)

ECHO.
PAUSE

