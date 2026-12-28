@echo off
setlocal
cd /d "%~dp0"
if /i "%VSCMD_ARG_TGT_ARCH%"=="x64" goto ready
set "VSWHERE=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
if not exist "%VSWHERE%" goto missing
for /f "usebackq tokens=*" %%i in (`"%VSWHERE%" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do set "VSROOT=%%i"
if not defined VSROOT goto missing
call "%VSROOT%\VC\Auxiliary\Build\vcvars64.bat" >nul || exit /b 1
:ready
if not exist build mkdir build
pushd build
set "NATIVE=..\src\native"
set "FLAGS=/nologo /EHsc /std:c++20 /utf-8 /O2 /MT /bigobj /permissive- /guard:cf"
cl %FLAGS% /LD %NATIVE%\JumpCore.cpp /link /out:JumpCore.dll windowsapp.lib shell32.lib ole32.lib uuid.lib || exit /b 1
cl %FLAGS% /LD %NATIVE%\JumpEdge.cpp %NATIVE%\Frost.cpp /link /out:JumpEdge.dll user32.lib gdi32.lib shell32.lib ole32.lib || exit /b 1
cl %FLAGS% /LD %NATIVE%\Typography.cpp /link /out:JumpType.dll || exit /b 1
cl %FLAGS% %NATIVE%\WinJumpZen.cpp /link /subsystem:windows /out:WinJumpZen.exe user32.lib ole32.lib oleaut32.lib uuid.lib || exit /b 1
rc /nologo /i ..\assets /fo WinJump.res %NATIVE%\WinJump.rc || exit /b 1
cl %FLAGS% %NATIVE%\Launcher.cpp WinJump.res /link /subsystem:windows /out:WinJump.exe user32.lib || exit /b 1
popd
python tools\package.py
exit /b %errorlevel%
:missing
echo Install Visual Studio 2022 Build Tools with Desktop development with C++ and a Windows 11 SDK.
exit /b 1
