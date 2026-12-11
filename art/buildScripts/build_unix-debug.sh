#!/bin/sh
# 构建 debug 版本。路径按脚本自身定位，从仓库根或 scripts 目录调用都可以。
set -e
cd "$(dirname "$0")/../.." || exit 1
. ./art/buildScripts/msvc_env.sh
haxelib run lime build cpp -debug
cd ./export/debug/
