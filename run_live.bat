@echo off
cd /d "%~dp0"
python -m pip install opencv-python numpy
python python\live_camera.py %*
pause
