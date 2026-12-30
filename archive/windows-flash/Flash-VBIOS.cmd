@echo off
setlocal EnableDelayedExpansion
cd /d "%~dp0"

REM ============================================================
REM  NOTE: Paths and SHA-256 below are recorded from the author's
REM  own RX 580 2048SP card and USB layout. If you are flashing a
REM  different card, dump your OWN stock ROM, patch it with
REM  scripts/vbios_patch.py, and update T315 / TARGET / STOCK /
REM  EXPECT (or pass them via environment variables) before running.
REM ============================================================
if not defined T315 set "T315=%~dp0..\tools\amdvbflash_win_3.15\amdvbflash.exe"
if not defined TARGET set "TARGET=%~dp0vbios-67DF-FLASH.rom"
if not defined STOCK set "STOCK=%~dp0vbios-6FDF-STOCK-BACKUP.rom"
if not defined OUT set "OUT=%~dp0..\from-Windows\flash-result"
if not defined EXPECT set "EXPECT=8800764358ADA7A58525764A36611BA17C39EBD052394D28EE833417391B239C"

echo ============================================================
echo  Flash patched VBIOS 1002:6FDF to 1002:67DF (adapter 0)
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
if not exist "%TARGET%" (
  echo [ERROR] Target ROM missing: %TARGET%
  pause
  exit /b 1
)
if not exist "%STOCK%" (
  echo [ERROR] Stock backup missing: %STOCK%
  pause
  exit /b 1
)
if not exist "%OUT%" mkdir "%OUT%"

powershell -NoProfile -Command "$h=(Get-FileHash -Algorithm SHA256 -LiteralPath '%TARGET%').Hash; if ($h -eq '%EXPECT%') { Write-Host ('[OK] Target SHA256 matches: ' + $h); exit 0 } else { Write-Host ('[BAD] Target SHA256: ' + $h); exit 1 }"
if errorlevel 1 (
  echo [ERROR] Target ROM hash mismatch. Nothing was flashed.
  pause
  exit /b 1
)

echo.
echo [1/5] Adapter info
"%T315%" -i
echo.

echo [2/5] Pre-flash sanity dump, compare to stock backup...
if exist "%OUT%\preflash-check.rom" del /q "%OUT%\preflash-check.rom"
"%T315%" -s 0 "%OUT%\preflash-check.rom" > "%OUT%\preflash-dump.log" 2>&1
if not exist "%OUT%\preflash-check.rom" (
  echo [ERROR] Could not read the adapter.
  echo         Run tools\amdvbflash_win_3.15\AMDVBFlashDriverInstaller.exe, click Install, then retry.
  pause
  exit /b 1
)
fc /b "%OUT%\preflash-check.rom" "%STOCK%" > "%OUT%\preflash-compare.txt" 2>&1
if errorlevel 1 (
  echo [STOP] Current card content does NOT match the stock backup in this folder.
  echo        Do not continue. Inspect the logs in "%OUT%" before retrying.
  pause
  exit /b 1
)
echo [OK] Card content matches the stock backup.
echo.

echo [3/5] Ready to write the patched ROM.
echo   Only 3 bytes differ from stock: checksum 0x21, strap 0xD5, PCIR device ID 0x25F.
echo   The stock dump is kept in this folder for rollback.
echo.
set "ANS="
set /p "ANS=Type FLASH and press Enter to write the patched ROM: "
if not "%ANS%"=="FLASH" (
  echo Cancelled. Nothing was written.
  pause
  exit /b 0
)

echo.
echo [4/5] Unlock and flash...
"%T315%" -unlockrom 0 > "%OUT%\unlockrom.log" 2>&1
type "%OUT%\unlockrom.log"
"%T315%" -p 0 "%TARGET%" -fa -fp > "%OUT%\flash.log" 2>&1
type "%OUT%\flash.log"
findstr /i /c:"verified" "%OUT%\flash.log" >nul
if errorlevel 1 goto FLASHFAIL

echo.
echo [5/5] Read back and compare to target...
if exist "%OUT%\readback.rom" del /q "%OUT%\readback.rom"
"%T315%" -s 0 "%OUT%\readback.rom" > "%OUT%\readback-dump.log" 2>&1
if not exist "%OUT%\readback.rom" goto READBACKFAIL
fc /b "%OUT%\readback.rom" "%TARGET%" > "%OUT%\flash-compare.txt" 2>&1
if errorlevel 1 goto READBACKFAIL

echo.
echo ============================================================
echo  [OK] FLASH SUCCESS - readback matches the patched ROM.
echo ============================================================
echo  Next steps:
echo    1. Shut down Windows completely. Do NOT use Restart.
echo    2. Wait about 10 seconds, then power on.
echo    3. Boot macOS via OpenCore (internal ESP or recovery USB).
echo    4. Remove the GPU device-id injection from EFI\OC\config.plist and verify Metal.
echo ============================================================
echo.
pause
exit /b 0

:FLASHFAIL
echo.
echo ============================================================
echo  [STOP] The tool did not report verification success.
echo  Do NOT power off yet.
echo ============================================================
set "ANS2="
set /p "ANS2=Type RESTORE and press Enter to write the STOCK VBIOS back now (recommended), or just Enter to stop: "
if /i not "%ANS2%"=="RESTORE" (
  echo Stopped. Do NOT power off. Inspect the logs in "%OUT%" before taking further action.
  pause
  exit /b 2
)
echo Restoring stock VBIOS...
"%T315%" -p 0 "%STOCK%" -fa -fp > "%OUT%\restore.log" 2>&1
type "%OUT%\restore.log"
findstr /i /c:"verified" "%OUT%\restore.log" >nul
if errorlevel 1 (
  echo [WARN] Restore did not report verification success. Do NOT power off. Inspect "%OUT%\restore.log".
  pause
  exit /b 3
)
"%T315%" -s 0 "%OUT%\restore-readback.rom" > "%OUT%\restore-dump.log" 2>&1
fc /b "%OUT%\restore-readback.rom" "%STOCK%" > "%OUT%\restore-compare.txt" 2>&1
if errorlevel 1 (
  echo [WARN] Restore readback differs. Do NOT power off. Inspect "%OUT%\restore-compare.txt".
  pause
  exit /b 4
)
echo [OK] Stock VBIOS restored and verified. You may reboot normally.
echo.
pause
exit /b 0

:READBACKFAIL
echo.
echo ============================================================
echo  [STOP] Readback check failed. Do NOT power off.
echo  Bring or inspect the logs in "%OUT%" before powering off.
echo ============================================================
echo.
pause
exit /b 5
