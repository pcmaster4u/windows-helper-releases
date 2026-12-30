@echo off
:: =====================================================================
::  Activation and Sysprep Helper - Launcher
::  Performs UAC elevation and starts the WinForms GUI script.
::  Keep this .bat in the same folder as helper-gui.ps1
:: =====================================================================
setlocal
title Activation Helper Launcher
cd /d "%~dp0"

set "PS_SCRIPT=%~dp0helper-gui.ps1"

:: Always 64-bit Windows PowerShell 5.1 (from a 32-bit process "powershell" would be the 32-bit one)
set "PS_EXE=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "PS_EXE=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"

if not exist "%PS_SCRIPT%" (
    echo [ERROR] helper-gui.ps1 not found in:
    echo         "%~dp0"
    echo.
    echo Place this .bat next to the .ps1 file.
    pause
    exit /b 1
)

:: ----- Check admin rights -----
:: Fast path: fltmc works only with admin rights (~0.1 s instead of ~0.6 s for a PowerShell start)
set "FLTMC_EXE=%SystemRoot%\System32\fltmc.exe"
if exist "%SystemRoot%\Sysnative\fltmc.exe" set "FLTMC_EXE=%SystemRoot%\Sysnative\fltmc.exe"
"%FLTMC_EXE%" >nul 2>&1
if %errorLevel% equ 0 goto :run
:: First start without rights: elevate right away (fltmc failed = no admin)
if /i not "%~1"=="--elevated" goto :elevate
:: Elevated, but fltmc still failed: confirm with the full check before giving up
:: Not "net session": it also fails when the Server (LanmanServer) service is stopped
"%PS_EXE%" -NoProfile -Command "if (([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { exit 0 } else { exit 1 }" >nul 2>&1
if %errorLevel% equ 0 goto :run

:: Already elevated once but still no admin rights - stop instead of an endless UAC loop
if /i "%~1"=="--elevated" (
    echo [ERROR] Administrator rights were not obtained.
    pause
    exit /b 1
)

:elevate
:: ----- Self-elevate via UAC -----
echo Requesting administrator privileges via UAC...
echo If you cancel the UAC prompt, the application will not start.
:: Apostrophes in the path are doubled for the PowerShell single-quoted string
set "SELF=%~f0"
set "SELF=%SELF:'=''%"
"%PS_EXE%" -NoProfile -Command "Start-Process -FilePath '%SELF%' -ArgumentList '--elevated' -Verb RunAs" 2>nul
exit /b

:run
:: ----- Launch the GUI -----
:: Console window stays visible behind the GUI for debugging.
:: If the script crashes before showing the form, the error will be visible here.
:: One block with exit inside: cmd reads it whole before the GUI starts,
:: so an update may safely replace this file while the GUI is running.
(
    "%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%PS_SCRIPT%" && exit /b 0
    call set "RC=%%errorlevel%%"
    echo.
    echo ====================================================
    call echo  Script exited with code %%RC%%.
    echo  See messages above for details.
    echo ====================================================
    pause
    call exit /b %%RC%%
)
