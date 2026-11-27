#!/bin/bash
set -euo pipefail
# read-review-background.sh 契约测试（v1.7.3，需求/规格文件 → 业务背景内容）。
#
# 覆盖面：
#   [1] 用法错误：参数缺失 / 路径含换行 → exit 1，stdout 无契约输出
#   [2] stdout 契约：恒 7 行、键序固定；文件不可用一律 fail-open exit 0
#   [3] 路径解析：绝对路径原样；相对路径先当前工作目录、其次解析基准目录；均不存在 = NOT_FOUND
#   [4] 规范化：剥 BOM、CRLF/CR → LF、去行尾空白、3+ 空行折叠；中文按码点计数
#   [5] 截断：> 8000 码点在行边界截断并追加截断说明，输出 ≤ 8000；恰好 8000 不截断
#   [6] 确定性：同一输入连跑两次，stdout 与内容文件逐字节一致
#   [7] 边界状态：EMPTY_CONTENT / NOT_REGULAR_FILE（目录、FIFO）/ TOO_LARGE（> 1 MiB）
#   [8] 非法 UTF-8 降级为 U+FFFD 不中断
#   [9] 内容输出文件写入失败 → exit 1 + BACKGROUND_WRITE_ERROR 标签
#  两个上限常量（1 MiB / 8000 字符）在 SKILL.md 与 AGENTS/CLAUDE 文档中同时声明，
#  改动时需同步（test_contract_docs.sh 钉住文档侧字面量）。

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
SCRIPT="$ROOT_DIR/scripts/core/read-review-background.sh"
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/core-bg.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

fail() { echo "FAIL: core read-review-background: $*" >&2; exit 1; }
test -x "$SCRIPT" || fail "script missing or not executable"

# 读出单个键的值（契约第 N 行）。
val() { sed -n "${2}p" "$1" | sed "s/^$3=//"; }
# 码点计数（独立于被测脚本实现）。
cp_count() {
  perl -CS -MEncode=decode,FB_DEFAULT -e 'open my $f, "<:raw", $ARGV[0] or die; local $/; my $t = decode("UTF-8", <$f>, FB_DEFAULT); print length($t), "\n"' "$1"
}

# ============ [1] 用法错误 ============
rc=0; OUT="$(bash "$SCRIPT" 2>/dev/null)" || rc=$?
[ "$rc" -eq 1 ] || fail "no args must exit 1 (got $rc)"
[ -z "$OUT" ] || fail "usage error must not emit contract lines"
rc=0; OUT="$(bash "$SCRIPT" "a.md" 2>/dev/null)" || rc=$?
[ "$rc" -eq 1 ] || fail "missing output path must exit 1 (got $rc)"
rc=0; OUT="$(bash "$SCRIPT" $'a.md\nb' "$TMP_DIR/o.md" 2>/dev/null)" || rc=$?
[ "$rc" -eq 1 ] || fail "newline in path must exit 1 (got $rc)"
[ -z "$OUT" ] || fail "newline-in-path error must not emit contract lines"

# ============ [2] 契约形状 + [3] NOT_FOUND ============
bash "$SCRIPT" "no/such/req.md" "$TMP_DIR/unused.md" "$TMP_DIR/base" > "$TMP_DIR/nf.out"
[ "$(wc -l < "$TMP_DIR/nf.out" | tr -d ' ')" = "7" ] || fail "stdout must be exactly 7 lines"
[ "$(sed -n '1p' "$TMP_DIR/nf.out")" = "BACKGROUND_FILE_STATUS=NOT_FOUND" ] || fail "missing file status"
[ "$(sed -n '2p' "$TMP_DIR/nf.out")" = "BACKGROUND_SOURCE_PATH=no/such/req.md" ] || fail "NOT_FOUND keeps original input as source path"
[ "$(sed -n '3p' "$TMP_DIR/nf.out")" = "BACKGROUND_SOURCE_NAME=req.md" ] || fail "source name"
[ "$(sed -n '4,7p' "$TMP_DIR/nf.out")" = "BACKGROUND_RAW_CHARS=0
BACKGROUND_CHARS=0
BACKGROUND_TRUNCATED=false
BACKGROUND_CONTENT_FILE=" ] || fail "skip contract tail"
[ ! -e "$TMP_DIR/unused.md" ] || fail "skipped read must not create the content file"

# ============ [3] 路径解析：相对路径 cwd 优先，其次基准目录 ============
mkdir -p "$TMP_DIR/base/docs" "$TMP_DIR/cwd/docs"
printf 'from-base\n' > "$TMP_DIR/base/docs/req.md"
( cd "$TMP_DIR/cwd" && bash "$SCRIPT" "docs/req.md" "$TMP_DIR/r1.md" "$TMP_DIR/base" > "$TMP_DIR/r1.out" )
[ "$(val "$TMP_DIR/r1.out" 1 BACKGROUND_FILE_STATUS)" = "OK" ] || fail "base-dir fallback must resolve"
[ "$(val "$TMP_DIR/r1.out" 2 BACKGROUND_SOURCE_PATH)" = "$TMP_DIR/base/docs/req.md" ] || fail "resolved path must be absolute under base dir"
[ "$(cat "$TMP_DIR/r1.md")" = "from-base" ] || fail "base-dir fallback content"
printf 'from-cwd\n' > "$TMP_DIR/cwd/docs/req.md"
( cd "$TMP_DIR/cwd" && bash "$SCRIPT" "docs/req.md" "$TMP_DIR/r2.md" "$TMP_DIR/base" > "$TMP_DIR/r2.out" )
[ "$(cat "$TMP_DIR/r2.md")" = "from-cwd" ] || fail "cwd must take precedence over base dir"

# ============ [4] 规范化（中文文件名 + 空格 + 正则元字符） ============
REQ="$TMP_DIR/base/支付 需求+v1.md"
printf '\xef\xbb\xbf# \xe6\x94\xaf\xe4\xbb\x98\xe9\x9c\x80\xe6\xb1\x82\r\n\r\n- PAY-1: a   \r\n- PAY-2: b\r\n\r\n\r\n\r\n- PAY-3: c\n' > "$REQ"
bash "$SCRIPT" "$REQ" "$TMP_DIR/req.md" > "$TMP_DIR/req.out"
[ "$(val "$TMP_DIR/req.out" 1 BACKGROUND_FILE_STATUS)" = "OK" ] || fail "ok status"
[ "$(val "$TMP_DIR/req.out" 2 BACKGROUND_SOURCE_PATH)" = "$REQ" ] || fail "abs source path with spaces/CJK"
[ "$(val "$TMP_DIR/req.out" 3 BACKGROUND_SOURCE_NAME)" = "支付 需求+v1.md" ] || fail "source name with spaces/CJK/plus"
[ "$(sed -n '7p' "$TMP_DIR/req.out")" = "BACKGROUND_CONTENT_FILE=$TMP_DIR/req.md" ] || fail "content file line"
[ "$(cat "$TMP_DIR/req.md")" = "# 支付需求

- PAY-1: a
- PAY-2: b

- PAY-3: c" ] || fail "normalization (BOM strip / CRLF / trailing ws / blank-line collapse)"
N="$(cp_count "$TMP_DIR/req.md")"
[ "$(val "$TMP_DIR/req.out" 4 BACKGROUND_RAW_CHARS)" = "$N" ] || fail "raw chars must be code points"
[ "$(sed -n '5p' "$TMP_DIR/req.out")" = "BACKGROUND_CHARS=$N" ] || fail "chars equals content code points"
[ "$(sed -n '6p' "$TMP_DIR/req.out")" = "BACKGROUND_TRUNCATED=false" ] || fail "short file must not be truncated"
# 首字节不得是 BOM
[ "$(head -c 3 "$TMP_DIR/req.md" | od -An -tx1 | tr -d ' ')" != "efbbbf" ] || fail "BOM must be stripped"

# ============ [5] 截断：120 行 × 100 码点 ============ 
perl -e 'print "\xe9\x9c\x80" x 100, "\n" for 1 .. 120' > "$TMP_DIR/long.md"   # 每行 100 个「需」
bash "$SCRIPT" "$TMP_DIR/long.md" "$TMP_DIR/long.out.md" > "$TMP_DIR/long.out"
[ "$(sed -n '6p' "$TMP_DIR/long.out")" = "BACKGROUND_TRUNCATED=true" ] || fail "long file must be truncated"
[ "$(sed -n '4p' "$TMP_DIR/long.out")" = "BACKGROUND_RAW_CHARS=12119" ] || fail "raw chars 120*100+119"
EMITTED="$(cp_count "$TMP_DIR/long.out.md")"
[ "$EMITTED" -le 8000 ] || fail "emitted content must be <= 8000 code points (got $EMITTED)"
[ "$(sed -n '5p' "$TMP_DIR/long.out")" = "BACKGROUND_CHARS=$EMITTED" ] || fail "reported chars must equal emitted code points"
[ "$(tail -n 1 "$TMP_DIR/long.out.md")" = "…（背景已截断：原文共 12119 字符，仅保留开头部分）" ] || fail "truncation notice"
[ "$(head -n 1 "$TMP_DIR/long.out.md" | tr -d '\n' | cp_count /dev/stdin)" = "100" ] || fail "must keep whole source lines"
[ "$(LC_ALL=C awk 'length($0) == 300 { n++ } END { print n + 0 }' "$TMP_DIR/long.out.md")" = "78" ] || fail "expected 78 complete lines kept (cut on line boundary)"
# 恰好 8000 不截断；8001 截断后仍 ≤ 8000
perl -e 'print "\xe5\xad\x97" x 8000' > "$TMP_DIR/e8000.md"
perl -e 'print "\xe5\xad\x97" x 8001' > "$TMP_DIR/e8001.md"
bash "$SCRIPT" "$TMP_DIR/e8000.md" "$TMP_DIR/e8000.out.md" > "$TMP_DIR/e8000.out"
[ "$(sed -n '6p' "$TMP_DIR/e8000.out")" = "BACKGROUND_TRUNCATED=false" ] || fail "exactly 8000 must not truncate"
[ "$(sed -n '5p' "$TMP_DIR/e8000.out")" = "BACKGROUND_CHARS=8000" ] || fail "exactly 8000 chars"
bash "$SCRIPT" "$TMP_DIR/e8001.md" "$TMP_DIR/e8001.out.md" > "$TMP_DIR/e8001.out"
[ "$(sed -n '6p' "$TMP_DIR/e8001.out")" = "BACKGROUND_TRUNCATED=true" ] || fail "8001 must truncate"
[ "$(sed -n '5p' "$TMP_DIR/e8001.out" | sed 's/.*=//')" -le 8000 ] || fail "truncated output must stay <= 8000"

# ============ [6] 确定性 ============
cp "$TMP_DIR/long.out.md" "$TMP_DIR/long.run1.md"; cp "$TMP_DIR/long.out" "$TMP_DIR/long.run1.out"
bash "$SCRIPT" "$TMP_DIR/long.md" "$TMP_DIR/long.out.md" > "$TMP_DIR/long.out"
cmp -s "$TMP_DIR/long.run1.md" "$TMP_DIR/long.out.md" || fail "content must be byte-identical across runs"
cmp -s "$TMP_DIR/long.run1.out" "$TMP_DIR/long.out" || fail "stdout must be byte-identical across runs"

# ============ [7] 边界状态 ============
: > "$TMP_DIR/empty.md"
bash "$SCRIPT" "$TMP_DIR/empty.md" "$TMP_DIR/never1.md" > "$TMP_DIR/empty.out"
[ "$(sed -n '1p' "$TMP_DIR/empty.out")" = "BACKGROUND_FILE_STATUS=EMPTY_CONTENT" ] || fail "empty file status"
printf '   \n\n \t \n' > "$TMP_DIR/blank.md"
bash "$SCRIPT" "$TMP_DIR/blank.md" "$TMP_DIR/never2.md" > "$TMP_DIR/blank.out"
[ "$(sed -n '1p' "$TMP_DIR/blank.out")" = "BACKGROUND_FILE_STATUS=EMPTY_CONTENT" ] || fail "whitespace-only file status"
mkdir -p "$TMP_DIR/adir"
bash "$SCRIPT" "$TMP_DIR/adir" "$TMP_DIR/never3.md" > "$TMP_DIR/dir.out"
[ "$(sed -n '1p' "$TMP_DIR/dir.out")" = "BACKGROUND_FILE_STATUS=NOT_REGULAR_FILE" ] || fail "directory status"
mkfifo "$TMP_DIR/pipe.md"
bash "$SCRIPT" "$TMP_DIR/pipe.md" "$TMP_DIR/never4.md" > "$TMP_DIR/pipe.out"
[ "$(sed -n '1p' "$TMP_DIR/pipe.out")" = "BACKGROUND_FILE_STATUS=NOT_REGULAR_FILE" ] || fail "named pipe must be rejected before opening"
head -c 1048577 /dev/zero > "$TMP_DIR/big.md"
bash "$SCRIPT" "$TMP_DIR/big.md" "$TMP_DIR/never5.md" > "$TMP_DIR/big.out"
[ "$(sed -n '1p' "$TMP_DIR/big.out")" = "BACKGROUND_FILE_STATUS=TOO_LARGE" ] || fail "> 1 MiB status"
for f in never1 never2 never3 never4 never5; do
  [ ! -e "$TMP_DIR/$f.md" ] || fail "$f: skipped read must not create content file"
done

# ============ [8] 非法 UTF-8 降级 ============
printf 'abc\xff\xfedef\n' > "$TMP_DIR/bad.md"
bash "$SCRIPT" "$TMP_DIR/bad.md" "$TMP_DIR/bad.out.md" > "$TMP_DIR/bad.out"
[ "$(sed -n '1p' "$TMP_DIR/bad.out")" = "BACKGROUND_FILE_STATUS=OK" ] || fail "invalid UTF-8 must not fail"
[ "$(cp_count "$TMP_DIR/bad.out.md")" = "8" ] || fail "invalid bytes must degrade to one U+FFFD each"
[ "$(od -An -tx1 "$TMP_DIR/bad.out.md" | tr -d ' \n')" = "616263efbfbdefbfbd646566" ] || fail "U+FFFD (efbfbd) replacement bytes"

# ============ [9] 写失败 ============
rc=0; ERR="$(bash "$SCRIPT" "$TMP_DIR/bad.md" "$TMP_DIR/no-such-dir/x.md" 2>&1 >/dev/null)" || rc=$?
[ "$rc" -eq 1 ] || fail "write failure must exit 1 (got $rc)"
[ "$ERR" = "BACKGROUND_WRITE_ERROR=$TMP_DIR/no-such-dir/x.md" ] || fail "write failure stderr label (got '$ERR')"

echo "PASS: core read-review-background"
