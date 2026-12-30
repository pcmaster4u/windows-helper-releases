@echo off
chcp 65001 >nul
setlocal
set "XD_SELF=%~f0"
set "XD_PS1=%~dp0Expand-SystemDisk.ps1"

rem --- права администратора ---
fltmc >nul 2>&1
if not errorlevel 1 goto run
echo Запрашиваю права администратора...
powershell -NoProfile -Command "Start-Process -FilePath $env:XD_SELF -Verb RunAs"
exit /b

:run
if not exist "%XD_PS1%" goto missing
rem Скрипт сам показывает план и один раз спрашивает подтверждение
powershell -NoProfile -ExecutionPolicy Bypass -File "%XD_PS1%" -Apply -Pause
exit /b %errorlevel%

:missing
echo Не найден файл Expand-SystemDisk.ps1 рядом с этим файлом.
pause
exit /b 1
