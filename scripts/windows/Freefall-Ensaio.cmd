@echo off
rem Abre o Freefall ouvindo o microfone em modo ensaio: mostra o que faria, sem clicar.
powershell -NoProfile -ExecutionPolicy Bypass -NoExit -File "%~dp0freefall.ps1" ouvir
