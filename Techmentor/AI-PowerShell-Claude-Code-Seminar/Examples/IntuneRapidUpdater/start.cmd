@echo off
setlocal
cd /d "%~dp0"

echo.
echo === Intune Rapid Updater (dev launch) ===
echo.

if not exist "node_modules\" (
    echo node_modules not found. Running npm install...
    call npm install
    if errorlevel 1 (
        echo.
        echo npm install failed. Aborting.
        pause
        exit /b 1
    )
    echo.
)

echo Launching Electron app...
echo.
call npm start

endlocal
