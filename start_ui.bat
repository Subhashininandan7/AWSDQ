@echo off
rem Launches Migration UI from workspace root
cd /d "%~dp0migration-ui"
call Start_UI.cmd %*

