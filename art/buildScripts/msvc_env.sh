#!/bin/sh
# 由 build_unix*.sh source，不要直接执行。
#
# 在 Windows 的 Git Bash / MSYS 里补 MSVC + Windows SDK 的 INCLUDE / LIB。
#
# 为什么需要：lime 靠注册表探测 VS 安装位置，探不到时只带 MSVC 自己的 include，
# 缺 Windows SDK 的 ucrt，编译第一步就死在 "crtdbg.h: No such file or directory"。
# 这里按目录扫已装版本自己拼环境；已经有 INCLUDE（在 VS 开发者命令行里跑）就不覆盖。
# 非 Windows 平台直接跳过。

fnf_setup_msvc_env()
{
	case "$(uname -s)" in
		MINGW*|MSYS*|CYGWIN*) ;;
		*) return 0 ;;
	esac

	if [ -n "$INCLUDE" ]; then
		return 0
	fi

	msvc=""
	for root in "/c/Program Files/Microsoft Visual Studio/2022" \
				"/c/Program Files (x86)/Microsoft Visual Studio/2022" \
				"/c/Program Files (x86)/Microsoft Visual Studio/2019"; do
		[ -d "$root" ] || continue
		msvc="$(ls -d "$root"/*/VC/Tools/MSVC/*/ 2>/dev/null | sort -V | tail -1)"
		if [ -n "$msvc" ]; then
			break
		fi
	done

	sdk_root="/c/Program Files (x86)/Windows Kits/10"
	sdk_inc=""
	if [ -d "$sdk_root/Include" ]; then
		sdk_inc="$(ls -d "$sdk_root"/Include/*/ 2>/dev/null | sort -V | tail -1)"
	fi

	if [ -z "$msvc" ] || [ -z "$sdk_inc" ]; then
		echo "msvc_env: 没找到 MSVC 或 Windows SDK，沿用当前环境" >&2
		return 0
	fi

	msvc="${msvc%/}"
	sdk_inc="${sdk_inc%/}"
	sdk_ver="$(basename "$sdk_inc")"

	win() { cygpath -m "$1"; }

	INCLUDE="$(win "$msvc")/include;$(win "$sdk_inc")/ucrt;$(win "$sdk_inc")/shared;$(win "$sdk_inc")/um"
	LIB="$(win "$msvc")/lib/x64;$(win "$sdk_root")/Lib/$sdk_ver/ucrt/x64;$(win "$sdk_root")/Lib/$sdk_ver/um/x64"
	export INCLUDE LIB

	echo "msvc_env: MSVC $(basename "$msvc") + Windows SDK $sdk_ver"
}

fnf_setup_msvc_env
