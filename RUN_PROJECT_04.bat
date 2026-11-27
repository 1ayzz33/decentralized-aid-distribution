@echo off
chcp 65001 >nul
title Project 04 - AidDistrib DApp - Auto Run

echo.
echo ================================================
echo   PROJECT 04 - DECENTRALIZED AID DISTRIBUTION
echo ================================================
echo.

set "SCRIPT_DIR=%~dp0"
cd /d "%SCRIPT_DIR%"

where powershell >nul 2>&1
if errorlevel 1 (
    echo [X] PowerShell not found. Please install Windows PowerShell 5.1+.
    pause
    exit /b 1
)

powershell -ExecutionPolicy Bypass -File "RUN_PROJECT_04.ps1"

if errorlevel 1 (
    echo.
    echo Press any key to exit...
    pause >nul
)