@ECHO OFF
REM ==============================================================================
REM  Step 3: Auto-Upgrade Legacy SSIS Packages (SSIS 2005/2008 -> SSIS 2016)
REM  Transforms XML schema to PackageFormatVersion 8 and synthesizes .dtproj
REM ==============================================================================
SETLOCAL EnableDelayedExpansion
SET "TOOLKIT_DIR=%~dp0"
CD /D "%TOOLKIT_DIR%"

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%TOOLKIT_DIR%upgrade_packages.ps1" %*

ECHO.
PAUSE

