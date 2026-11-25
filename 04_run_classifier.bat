@ECHO OFF
REM ==============================================================================
REM  1-Click SSIS Pre-Migration Package Classifier
REM  Triages SSIS packages into EASY, MEDIUM, HARD, and MANUAL REVIEW REQUIRED
REM  Supports project-isolated subfolders inside input\ and output\
REM ==============================================================================
SETLOCAL EnableDelayedExpansion

SET "TOOLKIT_DIR=%~dp0"
CD /D "%TOOLKIT_DIR%"

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%TOOLKIT_DIR%run_classifier.ps1" %*

IF %ERRORLEVEL% NEQ 0 (
    ECHO.
    ECHO [ERROR] Classification failed with error code %ERRORLEVEL%.
)

ECHO.
PAUSE

