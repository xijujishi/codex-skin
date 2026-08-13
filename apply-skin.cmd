@echo off
setlocal
chcp 65001 >nul

if "%~1"=="" (
  echo Drag a PNG, JPG, JPEG, WEBP, GIF or BMP image onto this file.
  echo.
  echo 请把图片直接拖到这个文件上。
  pause
  exit /b 1
)

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\skin.ps1" apply -Image "%~1" -RestartCodex
set "exit_code=%ERRORLEVEL%"
if not "%exit_code%"=="0" pause
exit /b %exit_code%
