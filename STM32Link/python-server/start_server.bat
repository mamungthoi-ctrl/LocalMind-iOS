@echo off
chcp 65001 >nul
cd /d "%~dp0"
echo === Kiem tra thu vien Python (websockets, pyserial) ===
python -m pip install -q -r requirements.txt
echo === Khoi chay STM32Link Python Bridge Server ===
python server.py %*
pause
