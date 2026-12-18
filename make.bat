@echo off
setlocal
if exist C:\cygwin64\bin\make.exe set "PATH=C:\cygwin64\bin;%PATH%"
make.exe %*
exit /b %errorlevel%
