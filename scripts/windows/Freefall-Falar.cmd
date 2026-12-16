@echo off
rem Abre o Freefall ouvindo o microfone e agindo de verdade (pede "live" antes).
rem Esc duas vezes para tudo. Feche a janela para sair.
powershell -NoProfile -ExecutionPolicy Bypass -NoExit -File "%~dp0freefall.ps1" falar
