@echo off
color 0a
cd ..
@echo on
echo Installing dependencies...
echo This might take a few moments depending on your internet speed.
REM 每行都带 || exit /b 1：haxelib 装挂了必须立刻停。半装的库（典型是 luahscript
REM 只剩一个空目录）在后面的编译里表现为 Type not found，CI 还会把这份坏状态存进
REM 缓存、之后每轮都命中它。
haxelib git flixel https://github.com/TieGao/flixel --skip-dependencies || exit /b 1
haxelib git flixel-addons https://github.com/TieGao/flixel-addons --skip-dependencies || exit /b 1
haxelib install flixel-tools 1.5.1 --skip-dependencies || exit /b 1
	haxelib install hscript-iris 1.1.3 --skip-dependencies || exit /b 1
	rem tjson 已 vendor 进 source/tjson/，不再走 haxelib（2026-11-11）
	haxelib install hxdiscord_rpc 1.2.4 --skip-dependencies || exit /b 1
haxelib git hxvlc https://github.com/IceTheAxe/hxvlc --skip-dependencies --always || exit /b 1
haxelib git lime https://github.com/IceTheAxe/lime haxelib --always || exit /b 1
haxelib git openfl https://github.com/TieGao/openfl --skip-dependencies --always || exit /b 1
haxelib git moonchart https://github.com/MaybeMaru/moonchart --skip-dependencies || exit /b 1
haxelib install format --skip-dependencies || exit /b 1
haxelib install hxp --skip-dependencies || exit /b 1
rem 运行时改用 libhxcpp（openfl 接续维护的 hxcpp，170+ 修复），不再拉 TieGao/hxcpp。
rem 6.1.0 未发布到 lib.haxe.org，走 git 钉 commit；git 版要编一次 build tool
rem （tools/hxcpp 里 haxe compile.hxml）。最后 `libhxcpp setup` 把 `hxcpp` 名字重定向过去；
rem 回退是 `haxelib run libhxcpp off`。
haxelib git libhxcpp https://github.com/openfl/libhxcpp ff4d17f3a301a17e1baf76e7f8e1977616d7ebc6 --skip-dependencies || exit /b 1
rem git 版不带预编译的 build tool，必须现场编一次 hxcpp.n，否则 lime build 会弹
rem "Would you like to do this now [y/n]" 等 30 秒超时（CI 非交互，必挂）。unix.sh 已有同段。
for /f "usebackq tokens=*" %%i in (`haxelib libpath libhxcpp`) do set "LIBHXCPP_DIR=%%i"
if defined LIBHXCPP_DIR if not exist "%LIBHXCPP_DIR%hxcpp.n" (
	pushd "%LIBHXCPP_DIR%tools\hxcpp" && haxe compile.hxml && popd || exit /b 1
)
haxelib git flxanimate https://github.com/Dot-Stuff/flxanimate 0188d47c982913eb10fad7bd75f062ddfc680f4b --always --skip-dependencies || exit /b 1
haxelib git linc_luajit https://github.com/TieGao/linc_luajit_largs 82388eb8d9eb084d91da6ff63de44426c4df0a6e --always --skip-dependencies || exit /b 1
haxelib git luahscript https://github.com/VapireMox/luahscript 122acb150ba5a55d02b138c2530fa5619fb06c3a --always || exit /b 1
haxelib git funkin.vis https://github.com/IceTheAxe/funkVis 9137ac29ab3da195a575207c99f0065986b939e9 --always || exit /b 1
haxelib git grig.audio https://gitlab.com/haxe-grig/grig.audio.git cbf91e2180fd2e374924fe74844086aab7891666 --always || exit /b 1
haxelib run libhxcpp setup || exit /b 1
echo Finished!
pause
