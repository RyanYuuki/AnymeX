@echo off

cd /d "%~dp0"

set APPARGS=
if /I "%~1"=="noapp" set APPARGS=--no-app

set RELEASE_DIR=build\windows\x64\runner\Release
set ISS=build\windows\x64\installer\Release\inno-script.iss
set ISCC=%LOCALAPPDATA%\Programs\Inno Setup 6\ISCC.exe
if not exist "%ISCC%" set ISCC=%ProgramFiles(x86)%\Inno Setup 6\ISCC.exe
if not exist "%ISCC%" echo ISCC.exe not found, install Inno Setup 6. & exit /b 1

if exist "%RELEASE_DIR%\anymex.exe.WebView2" rmdir /S /Q "%RELEASE_DIR%\anymex.exe.WebView2"

if exist "%ISS%" del "%ISS%"

call dart run inno_bundle --no-installer %APPARGS%
if not exist "%ISS%" echo ISS script not found: %ISS% & exit /b 1

powershell -NoProfile -Command "$f='%ISS%'; (Get-Content $f -Raw) -replace ' skipifsilent','' | Set-Content $f -NoNewline"

"%ISCC%" "%ISS%"
if errorlevel 1 echo Inno compilation failed & exit /b 1

echo.
echo Installer ready in build\windows\x64\installer\Release\
