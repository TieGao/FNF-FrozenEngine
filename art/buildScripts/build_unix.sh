#!/bin/sh
# 构建 release 成品。路径按脚本自身定位，从仓库根或 scripts 目录调用都可以。
set -e
cd "$(dirname "$0")/../.." || exit 1
. ./art/buildScripts/msvc_env.sh
haxelib run lime build cpp -release
cd ./export/release/
