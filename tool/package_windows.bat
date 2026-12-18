@echo off
setlocal
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0package_windows.ps1" %*
if errorlevel 1 exit /b %errorlevel%
exit /b 0
