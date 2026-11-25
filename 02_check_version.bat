@ECHO OFF
REM ==============================================================================
REM  Step 2: Check SSIS Package Version & AWS SCT Compatibility
REM  Audits packages to identify SSIS 2005/2008 and flags incompatibility
REM ==============================================================================
SETLOCAL EnableDelayedExpansion
SET "TOOLKIT_DIR=%~dp0"
CD /D "%TOOLKIT_DIR%"

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%TOOLKIT_DIR%check_version.ps1" %*

ECHO.
PAUSE

