@echo off
chcp 65001 >nul
title SEP Bao Hanh - Dong bo len dien thoai
cd /d "%~dp0"

echo ========================================================
echo   SEP BAO HANH 125LVV - DONG BO LEN DIEN THOAI ANDROID
echo ========================================================
echo.
echo [1/2] Dang mo tab Bao hanh va lam moi danh sach SEP...
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0sep_refresh_warranty.ps1" -MonthsBack 12 -ClearSoAndImei
if errorlevel 1 (
  echo.
  echo [LOI] Khong the lam moi SEP. Hay chac chan SEP HCM dang mo va dang nhap!
  pause
  exit /b 1
)

echo.
echo Dang cho SEP tai du lieu (4 giay)...
timeout /t 4 /nobreak >nul

echo [2/2] Dang doc danh sach SO va day len Firebase Firestore...
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0analyze_sep.ps1" -ShiftLabel "SYNC"
if errorlevel 1 (
  echo.
  echo [LOI] Doc SEP hoac dong bo that bai.
  pause
  exit /b 1
)

echo.
echo ========================================================
echo   HOAN TAT! Mo app tren dien thoai bam Lam moi (icon xoay)
echo ========================================================
echo.
pause
