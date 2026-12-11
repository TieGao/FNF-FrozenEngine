#!/usr/bin/env bash
# 本机一键构建（Windows x64 release）。
#
# 为什么需要这个脚本：本机沙箱拦 reg.exe，lime 自己探不到 MSVC 工具链，
# 直接 `haxelib run lime build windows` 会卡在 PCH 阶段（crtdbg.h not found）。
# 这里手动注入 INCLUDE / LIB / PATH 绕过探测。CI 上不需要这套（runner 有完整工具链）。
#
# 用法：
#   bash art/buildScripts/build_local.sh            # 构建
#   bash art/buildScripts/build_local.sh -release   # 附加参数原样透传给 lime
#
# 说明：lime build 的头一段就是 Haxe 编译，语法/类型错误会在这里直接报出来，
# 所以**不需要**再单独跑 `haxe <hxml> --no-output` 做类型检查。
set -euo pipefail

cd "$(dirname "$0")/../.."

MSVC="${MSVC_DIR:-C:\\Program Files\\Microsoft Visual Studio\\2022\\Community\\VC\\Tools\\MSVC\\14.44.35207}"
SDKINC="${SDK_INC_DIR:-C:\\Program Files (x86)\\Windows Kits\\10\\Include\\10.0.19041.0}"
SDKLIB="${SDK_LIB_DIR:-C:\\Program Files (x86)\\Windows Kits\\10\\Lib\\10.0.19041.0}"
SDKBIN="${SDK_BIN_DIR:-/c/Program Files (x86)/Windows Kits/10/bin/10.0.19041.0/x64}"
MSVCBIN="${MSVC_BIN_DIR:-$MSVC/bin/Hostx64/x64}"

export INCLUDE="$MSVC\\include;$MSVC\\atlmfc\\include;$SDKINC\\ucrt;$SDKINC\\um;$SDKINC\\shared;$SDKINC\\winrt;"
export LIB="$MSVC\\lib\\x64;$MSVC\\atlmfc\\lib\\x64;$SDKLIB\\ucrt\\x64;$SDKLIB\\um\\x64;"
export PATH="$PATH:$SDKBIN:$MSVCBIN"

if [ ! -d "$SDKBIN" ]; then
  echo "找不到 SDK bin: $SDKBIN" >&2
  echo "可用 MSVC_DIR / SDK_INC_DIR / SDK_LIB_DIR / SDK_BIN_DIR / MSVC_BIN_DIR 覆盖" >&2
  exit 1
fi

echo "== lime build windows ${*:-} =="
haxelib run lime build windows "$@"

EXE="export/release/windows/bin/FrozenEngine.exe"
if [ -f "$EXE" ]; then
  echo
  echo "== 产物 =="
  ls -l "$EXE"
else
  echo "构建结束但没找到 $EXE" >&2
  exit 1
fi
