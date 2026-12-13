#!/bin/sh
# 构建未签名 HAP（CI 与本地都能用）
# 用法：./scripts/ci-build-unsigned.sh [额外 hvigor 参数]
set -e
cd "$(dirname "$0")/.." || exit 1

# 未签名构建：若本地工作区带了签名配置，临时换成干净版本，构建结束自动还原
backup=""
restore() {
  if [ -n "$backup" ] && [ -f "$backup" ]; then
    mv "$backup" build-profile.json5
  fi
}
trap restore EXIT
if grep -q '"keyPassword"' build-profile.json5 2>/dev/null; then
  backup=$(mktemp)
  cp build-profile.json5 "$backup"
  python3 scripts/git-hooks/strip-signing.py --print > build-profile.json5.clean
  mv build-profile.json5.clean build-profile.json5
  echo "--- 已临时移除签名配置（构建后自动还原）"
fi

DEVECO_HOME="${DEVECO_STUDIO_HOME:-/Applications/DevEco-Studio.app/Contents}"
export DEVECO_SDK_HOME="${DEVECO_SDK_HOME:-$DEVECO_HOME/sdk}"
HVIGORW="${HVIGORW:-$DEVECO_HOME/tools/hvigor/bin/hvigorw}"
OHPM="${OHPM:-$DEVECO_HOME/tools/ohpm/bin/ohpm}"

command -v "$HVIGORW" >/dev/null 2>&1 || { echo "找不到 hvigorw：$HVIGORW（可用 HVIGORW 环境变量指定）" >&2; exit 1; }
[ -d "$DEVECO_SDK_HOME" ] || { echo "找不到 SDK：$DEVECO_SDK_HOME（可用 DEVECO_SDK_HOME 环境变量指定）" >&2; exit 1; }

# 依赖（oh_modules 不入库，首次必须安装）
if [ ! -d oh_modules ]; then
  if [ -x "$OHPM" ]; then
    echo "--- ohpm install --all"
    "$OHPM" install --all
  else
    echo "缺少 oh_modules 且找不到 ohpm：$OHPM" >&2
    exit 1
  fi
fi

echo "--- hvigorw assembleHap（未签名）"
"$HVIGORW" --no-daemon assembleHap --mode module -p product=default "$@"

out="entry/build/default/outputs/default/entry-default-unsigned.hap"
[ -f "$out" ] || { echo "未生成未签名产物：$out" >&2; exit 1; }
echo "--- 产物：$out ($(wc -c < "$out" | tr -d ' ') 字节)"
