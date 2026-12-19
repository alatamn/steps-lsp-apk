#!/usr/bin/env bash
# 一键更新两个 GitHub 仓库
#   私有 steps-lsp  ：全量备份，源码/密钥/工具链/历史 APK 全部保留，只增量覆盖
#   公开 steps-lsp-apk：删旧 APK，仅保留最新一个 + README
# 用法：GITHUB_PAT='ghp_xxx' bash update.sh
# token 仅从环境变量读取，不写入文件，输出自动打码。
set -euo pipefail

[ -n "${GITHUB_PAT:-}" ] || { echo "缺少 GITHUB_PAT"; exit 1; }
TOK="$GITHUB_PAT"
WORK="/workspace/一加步数-3.8.10"
PRIV="/workspace/steps-lsp-private"
PUB="/workspace/steps-lsp-apk-repo"
SRCDIR="$WORK/01-完整源码"

echo "=== 1. 校验三处版本号一致 ==="
VER=$(grep -o 'VER="[0-9.]*"' "$SRCDIR/build.sh" | head -1 | grep -o '[0-9.]*')
MV=$(grep -o 'android:versionName="[0-9.]*"' "$SRCDIR/AndroidManifest.xml" | grep -o '[0-9.]*')
HV=$(grep -o 'VER = "[0-9.]*"' "$SRCDIR/src/com/ala/stepslsp/Hook.java" | grep -o '[0-9.]*')
echo "build.sh=$VER  Manifest=$MV  Hook.VER=$HV"
[ "$MV" = "$VER" ] && [ "$HV" = "$VER" ] || { echo "✗ 版本号不一致，请先同步三处"; exit 1; }

echo "=== 2. 编译 ==="
( cd "$SRCDIR" && bash build.sh )
NEWAPK=$(ls "$SRCDIR/out/"ColorOS步数-*.apk 2>/dev/null | head -1)
[ -n "$NEWAPK" ] || { echo "✗ 未找到编译产物 APK"; exit 1; }
echo "最新 APK: $NEWAPK"

echo "=== 3. 私有仓库：全量覆盖同步（历史全部保留）==="
cp -r "$WORK/." "$PRIV/"
cd "$PRIV"
git add -A && git commit -q -m "backup: $VER 全量同步" || echo "(无变更)"
GIT_TERMINAL_PROMPT=0 git -c credential.helper= push \
  "https://oauth2:${GITHUB_PAT}@github.com/alatamn/steps-lsp.git" master:main 2>&1 \
  | sed "s/${GITHUB_PAT}/***PAT***/g" | tail -5

echo "=== 4. 公开仓库：删旧 APK，仅留最新（删旧留新）==="
rm -f "$PUB"/*.apk
cp -f "$NEWAPK" "$PUB/"
# 更新 README 中的版本表格行与直链
python3 - "$PUB/README.md" "$VER" "$NEWAPK" <<'PY'
import sys, os, re
p, v, apk = sys.argv[1], sys.argv[2], sys.argv[3]
a, b, c = (v.split('.') + ['0','0'])[:3]
code = int(a) * 1000 + int(b) * 100 + int(c)
kb = os.path.getsize(apk) / 1024.0
s = open(p, encoding='utf-8').read()
s = re.sub(r'\| \*\*[\d.]+\*\*（最新） \|.*', f'| **{v}**（最新） | [ColorOS步数-{v}.apk](./ColorOS步数-{v}.apk) | versionCode {code}，约 {kb:.0f}KB |', s)
s = re.sub(r'https://github\.com/alatamn/steps-lsp-apk/raw/main/ColorOS步数-[\d.]+\.apk', f'https://github.com/alatamn/steps-lsp-apk/raw/main/ColorOS步数-{v}.apk', s)
open(p, 'w', encoding='utf-8').write(s)
PY
cd "$PUB"
git add -A && git commit -q -m "release: $VER APK（删旧留新）" || echo "(无变更)"
GIT_TERMINAL_PROMPT=0 git -c credential.helper= push \
  "https://oauth2:${GITHUB_PAT}@github.com/alatamn/steps-lsp-apk.git" master:main 2>&1 \
  | sed "s/${GITHUB_PAT}/***PAT***/g" | tail -5

echo "===== 更新完成：$VER ====="
