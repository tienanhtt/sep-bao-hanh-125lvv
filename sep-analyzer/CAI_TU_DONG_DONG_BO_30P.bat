@echo off
chcp 65001 >nul
title Cai dat tu dong dong bo SEP moi 30 phut
cd /d "%~dp0"

echo Dang dang ky lich Windows Task Scheduler tu dong dong bo SEP moi 30 phut...
schtasks /Create /F /SC MINUTE /MO 30 /TN "SEP_BaoHanh_AutoSync_30m" /TR "wscript.exe \"%~dp0run_auto_sync_hidden.vbs\""
if errorlevel 1 (
  echo [LOI] Khong the tao lich tu dong. Thu bam chuot phai -> Run as administrator.
  pause
  exit /b 1
)

echo.
echo [THANH CONG] Da bat tu dong dong bo SEP moi 30 phut (chay ngam, khong hien cua so den)!
echo De tat lich nay sau nay, chay: schtasks /Delete /TN "SEP_BaoHanh_AutoSync_30m" /F
echo.
pause
