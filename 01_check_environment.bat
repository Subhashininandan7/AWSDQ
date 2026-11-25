@ECHO OFF
REM ==============================================================================
REM  Step 1: Check Environment and Prerequisites
REM ==============================================================================
SETLOCAL EnableDelayedExpansion
SET "TOOLKIT_DIR=%~dp0"
CD /D "%TOOLKIT_DIR%"

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%TOOLKIT_DIR%check_environment.ps1" %*

ECHO.
PAUSE

