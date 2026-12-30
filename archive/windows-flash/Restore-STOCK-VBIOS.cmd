@echo off
setlocal EnableDelayedExpansion
cd /d "%~dp0"

REM ============================================================
REM  NOTE: Paths and EXPECT_STOCK below are recorded from the
REM  author's own card. For any other card, update T315 / STOCK /
REM  EXPECT_STOCK (or pass EXPECT_STOCK via environment variable)
REM  to match YOUR OWN card's verified stock dump SHA-256.
REM ============================================================
if not defined T315 set "T315=%~dp0..\tools\amdvbflash_win_3.15\amdvbflash.exe"
if not defined STOCK set "STOCK=%~dp0vbios-6FDF-STOCK-BACKUP.rom"
if not defined OUT set "OUT=%~dp0..\from-Windows\flash-result"
if not defined EXPECT_STOCK set "EXPECT_STOCK=756E645C47AC2C19AD1A7BF039AD0B7F5EAFE33E2294ED17C5D95869573EF094"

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

if "%EXPECT_STOCK%"=="" (
  echo [ERROR] EXPECT_STOCK SHA-256 is empty. Set EXPECT_STOCK to your verified stock ROM hash first.
  pause
  exit /b 1
)
powershell -NoProfile -Command "$h=(Get-FileHash -Algorithm SHA256 -LiteralPath '%STOCK%').Hash; if ($h -eq '%EXPECT_STOCK%') { Write-Host ('[OK] Stock SHA256 matches: ' + $h); exit 0 } else { Write-Host ('[BAD] Stock SHA256: ' + $h); exit 1 }"
if errorlevel 1 (
  echo [ERROR] Stock ROM hash mismatch. Nothing was flashed.
  echo         If restoring a different card, update EXPECT_STOCK to your own stock dump SHA-256.
  pause
  exit /b 1
)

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
