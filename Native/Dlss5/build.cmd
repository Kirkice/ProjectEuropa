@echo off
setlocal
if "%~2"=="" (
    echo Usage: build.cmd ^<urp-dlss5-bridge directory^> ^<Unity Editor directory^> 1>&2
    exit /b 1
)
set "feeder=%~f1\DLSS5-Feeder"
set "api=%~f2\Data\PluginAPI"
set "output=%~dp0..\..\Assets\Plugins\x86_64\UnityDLSS5Bridge.dll"
call "%feeder%\tools\vcvars.bat" x64 || exit /b 1
set "tmpbuild=%TEMP%\EuropaDlss5-%RANDOM%"
mkdir "%tmpbuild%" || exit /b 1
pushd "%tmpbuild%"
cl /nologo /utf-8 /LD /EHsc /O2 /MD /W4 /std:c++20 /I"%api%" /I"%feeder%\external\ngx" /I"%feeder%\native\unity" ^
    "%~dp0EuropaDlss5.cpp" /link /OUT:UnityDLSS5Bridge.dll "%feeder%\external\ngx\libs\nvsdk_ngx_d.lib" d3d12.lib dxgi.lib user32.lib advapi32.lib psapi.lib
if errorlevel 1 exit /b 1
copy /Y UnityDLSS5Bridge.dll "%output%" || exit /b 1
popd
rmdir /s /q "%tmpbuild%"
