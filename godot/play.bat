@echo off
rem Builds the Rust part, then starts the 2D test. Double-click to play.
rem Godot somewhere else? Set the GODOT environment variable to its .exe.
setlocal
cd /d "%~dp0"
if not defined GODOT set "GODOT=D:\Downloads\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64.exe"

if not exist "%GODOT%" goto no_godot
where cargo >nul 2>nul
if errorlevel 1 goto no_rust

echo Building the Rust part. The first time takes several minutes...
pushd rust
cargo build
if errorlevel 1 goto build_failed
popd

if exist ".godot\global_script_class_cache.cfg" goto play
echo Preparing the pictures, only needed the first time...
start /wait "" "%GODOT%" --headless --path . --import

:play
start "" "%GODOT%" --path .
exit /b 0

:no_godot
echo Godot was not found at:
echo   %GODOT%
goto stop

:no_rust
echo Rust (cargo) was not found. Install it from https://rustup.rs and try again.
goto stop

:build_failed
popd
echo.
echo The build failed. Copy the text above into the chat.

:stop
echo.
pause
exit /b 1
