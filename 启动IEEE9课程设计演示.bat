@echo off
chcp 65001 >nul
setlocal
if not defined MATLAB_EXE for /f "delims=" %%I in ('where matlab.exe 2^>nul') do if not defined MATLAB_EXE set "MATLAB_EXE=%%I"
if not defined MATLAB_EXE if exist "%ProgramFiles%\MATLAB\R2022b\bin\matlab.exe" set "MATLAB_EXE=%ProgramFiles%\MATLAB\R2022b\bin\matlab.exe"
if not defined MATLAB_EXE if exist "D:\MATLAB\bin\matlab.exe" set "MATLAB_EXE=D:\MATLAB\bin\matlab.exe"
if not defined MATLAB_EXE (
    echo Set MATLAB_EXE or add matlab.exe to PATH.
    pause
    exit /b 1
)
"%MATLAB_EXE%" -sd "%~dp003_IEEE9节点深化工程" -r "start_ieee9_ui"
