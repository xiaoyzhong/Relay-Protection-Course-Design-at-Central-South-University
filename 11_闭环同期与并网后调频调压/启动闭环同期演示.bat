@echo off
setlocal
cd /d "%~dp0"

set "MATLAB_EXE="
if exist "D:\MATLAB\bin\matlab.exe" set "MATLAB_EXE=D:\MATLAB\bin\matlab.exe"
if not defined MATLAB_EXE if exist "C:\Program Files\MATLAB\R2022b\bin\matlab.exe" set "MATLAB_EXE=C:\Program Files\MATLAB\R2022b\bin\matlab.exe"
if not defined MATLAB_EXE if exist "D:\Program Files\MATLAB\R2022b\bin\matlab.exe" set "MATLAB_EXE=D:\Program Files\MATLAB\R2022b\bin\matlab.exe"

if not defined MATLAB_EXE (
  for /f "delims=" %%I in ('where matlab.exe 2^>nul') do if not defined MATLAB_EXE set "MATLAB_EXE=%%I"
)

if not defined MATLAB_EXE (
  echo MATLAB executable was not found.
  echo Please edit this BAT file and set MATLAB_EXE to your matlab.exe path.
  pause
  exit /b 1
)

start "Closed-loop synchronization demo" "%MATLAB_EXE%" -nosplash -r "try, cd('%~dp0'); start_closed_loop_sync_demo; catch ME, disp(getReport(ME,'extended')); errordlg(ME.message,'Startup error'); end"
endlocal
