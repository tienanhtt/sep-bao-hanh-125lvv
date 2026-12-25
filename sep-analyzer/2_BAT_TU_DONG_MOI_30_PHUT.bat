@echo off
chcp 65001 >nul
title SEP Bao Hanh - Tu dong dong bo moi 30 phut
cd /d "%~dp0"

echo ========================================================
echo   TU DONG DONG BO SEP BAO HANH MOI 30 PHUT
echo   (Thu nho cua so nay de chay ngam, dong cua so de dung)
echo ========================================================

:LOOP
echo.
echo [%DATE% %TIME%] Dang dong bo SEP len Firebase...
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0sep_refresh_warranty.ps1" -MonthsBack 12 -ClearSoAndImei
timeout /t 4 /nobreak >nul
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0analyze_sep.ps1" -ShiftLabel "AUTO 30M"
echo [%DATE% %TIME%] Cho 30 phut toi lan dong bo tiep theo...
timeout /t 1800 /nobreak >nul
goto LOOP
