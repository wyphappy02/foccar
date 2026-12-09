@echo off
rem ---------------------------------------------------------------
rem  一键烧录: 编译 + 通过板载 DAP-Link (pyOCD) 下载到 RA6M5
rem  用法:  flash.cmd          编译并烧录 build\Debug\foccar.elf
rem         flash.cmd erase    只擦除芯片
rem ---------------------------------------------------------------
setlocal
cd /d "%~dp0"

if /i "%~1"=="erase" (
    python -m pyocd erase -t r7fa6m5bf --chip
    goto :eof
)

cmake --build build\Debug
if errorlevel 1 goto :fail

python -m pyocd flash -t r7fa6m5bf "build\Debug\foccar.elf"
if errorlevel 1 goto :fail

echo.
echo [OK] 烧录完成
goto :eof

:fail
echo.
echo [ERROR] 烧录失败
exit /b 1
