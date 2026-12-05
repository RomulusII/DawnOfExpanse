@echo off
rem Dawn of Expanse: main'i test sunucusuna dagitir (https://akinayan.de/dawn/).
rem Git kontrolu, Godot web export, zip, yukleme, sunucuda kurulum ve saglik kontrolu; olmazsa eski surume doner.
rem Secenekler: -Test (once testleri kos), -AllowDirty (commit edilmemis degisiklikle), -AnyBranch (main disi dal)
rem Gerekenler: SSH anahtari %USERPROFILE%\.ssh\akinayan_server (DOE_DEPLOY_KEY ile degisir),
rem             sunucu Administrator@akinayan.de (DOE_DEPLOY_HOST ile degisir),
rem             Godot 4.7.2 konsol exe'si (DOE_GODOT ile degisir; yoksa winget kurulumu aranir)
rem             ve Godot 4.7.2 web export sablonlari.
setlocal
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\deploy\deploy.ps1" %*
set RC=%ERRORLEVEL%
rem Pencere sonucu gostermek icin bekler (DOE_DEPLOY_NOPAUSE=1 ile beklemez).
if not defined DOE_DEPLOY_NOPAUSE pause
exit /b %RC%
