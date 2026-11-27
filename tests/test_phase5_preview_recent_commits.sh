#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/phase5 preview.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

# 本机可能装有监听 git 事件的异步守护进程（如 trace2 集成的 git-ai），会在提交后
# 往仓库异步写 refs/notes/ai，与测试退出时的 rm -rf 竞争，偶发「目录非空」清理失败。
# 测试仓库一律忽略全局/系统 git 配置：行为完全由测试内的局部配置决定（git >= 2.32）。
export GIT_CONFIG_GLOBAL=/dev/null
export GIT_CONFIG_SYSTEM=/dev/null

git -C "$TMP_DIR" init -q
git -C "$TMP_DIR" config user.email test@example.com
git -C "$TMP_DIR" config user.name test

for i in $(seq 1 12); do
  printf 'commit %s\n' "$i" >> "$TMP_DIR/A.java"
  git -C "$TMP_DIR" add A.java
  git -C "$TMP_DIR" commit -q -m "message $i"
done

OUTPUT="$(bash "$ROOT_DIR/scripts/core/preview-recent-commits.sh" "$TMP_DIR")"

echo "$OUTPUT" | grep -q "# === 最近提交预览 ==="
echo "$OUTPUT" | grep -Eq '^1\. [0-9a-f]+ message 12$'
echo "$OUTPUT" | grep -Eq '^10\. [0-9a-f]+ message 3$'
if echo "$OUTPUT" | grep -q "message 2"; then
  echo "preview should only include the 10 most recent commits" >&2
  exit 1
fi
