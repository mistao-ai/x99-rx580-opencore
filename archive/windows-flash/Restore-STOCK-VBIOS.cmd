@echo off
setlocal EnableDelayedExpansion
cd /d "%~dp0"

set "T315=%~dp0..\tools\amdvbflash_win_3.15\amdvbflash.exe"
set "STOCK=%~dp0vbios-6FDF-STOCK-BACKUP.rom"
set "OUT=%~dp0..\from-Windows\flash-result"

echo ============================================================
echo  Restore STOCK VBIOS (1002:6FDF) to adapter 0
echo ============================================================
echo.

net session >nul 2>&1
if errorlevel 1 (
  echo [ERROR] Right-click this file and choose "Run as administrator".
  pause
  exit /b 1
)
if not exist "%T315%" (
  echo [ERROR] amdvbflash 3.15 not found: %T315%
  pause
  exit /b 1
)
if not exist "%STOCK%" (
  echo [ERROR] Stock backup missing: %STOCK%
  pause
  exit /b 1
)
if not exist "%OUT%" mkdir "%OUT%"

set "ANS="
set /p "ANS=Type RESTORE and press Enter to write the STOCK VBIOS back: "
if /i not "%ANS%"=="RESTORE" (
  echo Cancelled. Nothing was written.
  pause
  exit /b 0
)

"%T315%" -unlockrom 0 > "%OUT%\restore-unlock.log" 2>&1
"%T315%" -p 0 "%STOCK%" -fa -fp > "%OUT%\restore.log" 2>&1
type "%OUT%\restore.log"
findstr /i /c:"verified" "%OUT%\restore.log" >nul
if errorlevel 1 (
  echo [WARN] Restore did not report verification success. Do NOT power off.
  pause
  exit /b 2
)

if exist "%OUT%\restore-readback.rom" del /q "%OUT%\restore-readback.rom"
"%T315%" -s 0 "%OUT%\restore-readback.rom" > "%OUT%\restore-dump.log" 2>&1
fc /b "%OUT%\restore-readback.rom" "%STOCK%" > "%OUT%\restore-compare.txt" 2>&1
if errorlevel 1 (
  echo [WARN] Restore readback differs. Do NOT power off.
  pause
  exit /b 3
)
echo.
echo [OK] Stock VBIOS restored and verified. Reboot when ready.
echo.
pause
exit /b 0
