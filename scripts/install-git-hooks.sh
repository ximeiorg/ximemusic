#!/bin/sh
# 安装仓库自带的 Git 钩子（首次 clone 后执行一次）
set -e
cd "$(dirname "$0")/.." || exit 1
git rev-parse --git-dir >/dev/null 2>&1 || { echo "当前目录还不是 Git 仓库，先执行 git init"; exit 1; }
hooks_dir=$(git rev-parse --git-dir)/hooks
mkdir -p "$hooks_dir"
cp scripts/git-hooks/pre-commit "$hooks_dir/pre-commit"
chmod +x "$hooks_dir/pre-commit"
echo "已安装 pre-commit 钩子：提交时自动剥离 build-profile.json5 中的签名配置"
