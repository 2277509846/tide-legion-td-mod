@echo off
setlocal
chcp 65001 >nul
pushd "%~dp0"
where python >nul 2>&1
if errorlevel 1 (
  py -3 -B -X utf8 tests\balance.py --menu
) else (
  python -B -X utf8 tests\balance.py --menu
)
set "status=%errorlevel%"
popd
if not "%status%"=="0" pause
exit /b %status%
