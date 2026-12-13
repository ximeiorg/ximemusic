#!/bin/sh
# 运行本地单元测试（宿主环境，无需连接设备）
# 用法：./scripts/run_local_tests.sh
set -e
cd "$(dirname "$0")/.." || exit 1
export DEVECO_SDK_HOME="${DEVECO_SDK_HOME:-/Applications/DevEco-Studio.app/Contents/sdk}"
HVIGORW="${HVIGORW:-/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw}"
"$HVIGORW" test --mode module -p module=entry@default
echo "--- 测试结果 ---"
cat entry/.test/default/intermediates/test/coverage_data/test_result.txt
