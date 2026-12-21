@echo off
rem Double-click to run the demo: pick an image, program the ZedBoard.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\demo.ps1" %*
pause
