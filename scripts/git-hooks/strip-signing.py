#!/usr/bin/env python3
"""把 build-profile.json5 里的签名配置清空后写入 Git 索引，工作区文件保持不动。

签名材料（.p12/.p7b/.cer 与本机绝对路径、口令）不应进入公开仓库，
但 DevEco Studio 的「自动生成签名」会直接把签名块写回 build-profile.json5，
所以每次提交前用这个脚本生成一份干净版本送进索引即可。
"""
import subprocess
import sys

TARGET = 'build-profile.json5'


def repo_root() -> str:
    return subprocess.check_output(['git', 'rev-parse', '--show-toplevel'],
                                   text=True).strip()


def strip_signing(text: str) -> str:
    """把 signingConfigs 数组内容清空，并去掉 products 里的 signingConfig 引用。"""
    key = '"signingConfigs": ['
    start = text.find(key)
    if start < 0:
        return text
    open_idx = start + len(key) - 1
    depth = 0
    in_str = False
    escape = False
    end = -1
    for i in range(open_idx, len(text)):
        ch = text[i]
        if in_str:
            if escape:
                escape = False
            elif ch == '\\':
                escape = True
            elif ch == '"':
                in_str = False
            continue
        if ch == '"':
            in_str = True
        elif ch == '[':
            depth += 1
        elif ch == ']':
            depth -= 1
            if depth == 0:
                end = i
                break
    if end < 0:
        return text
    text = text[:open_idx] + '[]' + text[end + 1:]

    # 去掉 products 中的 "signingConfig": "default"（未签名构建不需要）
    # 注意：products 里的 "signingConfig": "default" 引用要**保留**。
    # 只清空 signingConfigs 数组即可让仓库不含任何签名材料；若把引用也删掉，
    # 本地 DevEco「自动签名」重新写入 signingConfigs 后仍会报
    # `No signingConfig found for product default`，导致只能出 unsigned 包。
    return text


def main() -> int:
    # --print：把清洗后的内容打到 stdout，不碰 Git（供 CI 脚本使用）
    if '--print' in sys.argv:
        with open(TARGET, 'r', encoding='utf-8') as f:
            sys.stdout.write(strip_signing(f.read()))
        return 0

    root = repo_root()
    path = f'{root}/{TARGET}'
    try:
        with open(path, 'r', encoding='utf-8') as f:
            raw = f.read()
    except FileNotFoundError:
        return 0

    clean = strip_signing(raw)

    tracked = subprocess.run(['git', 'ls-files', '--error-unmatch', TARGET],
                             cwd=root, capture_output=True)
    if tracked.returncode != 0:
        return 0

    blob = subprocess.run(['git', 'hash-object', '-w', '--stdin'],
                          cwd=root, input=clean.encode('utf-8'),
                          capture_output=True)
    if blob.returncode != 0:
        sys.stderr.write(blob.stderr.decode())
        return 1
    sha = blob.stdout.decode().strip()
    subprocess.run(['git', 'update-index', '--cacheinfo', f'100644,{sha},{TARGET}'],
                   cwd=root, check=True)
    print(f'[strip-signing] {TARGET} 已按无签名版本写入索引')
    return 0


if __name__ == '__main__':
    sys.exit(main())
