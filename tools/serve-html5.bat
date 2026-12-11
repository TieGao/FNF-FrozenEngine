@echo off
chcp 65001 >nul
setlocal
cd /d "%~dp0.."

where node >nul 2>nul
if errorlevel 1 goto nonode

node "tools\serve-html5.js" %*
if errorlevel 1 pause
goto :eof

:nonode
echo 没找到 node。装一个 Node.js 18+ 再跑，或者自己起静态服务器指向 export\release\html5\bin
echo 注意 .js 的 MIME 要正确、并且支持 Range。
pause
