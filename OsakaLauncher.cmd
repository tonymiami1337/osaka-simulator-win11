@echo off
setlocal
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -STA -File "%~dp0Start-OsakaLauncher.ps1" %*
set "launcher_exit=%errorlevel%"
if not "%launcher_exit%"=="0" (
    echo.
    echo Osaka Launcher failed to start with exit code %launcher_exit%.
    pause
)
exit /b %launcher_exit%
