@echo off
REM Starts the KopraGrade API in reload mode for local development.
REM The FastAPI app lives in backend\app, so uvicorn must run from backend\.
cd /d "%~dp0backend" || exit /b 1
".venv\Scripts\python.exe" -m uvicorn app.main:app --reload
