#!/bin/bash
set -euo pipefail

# 需求/规格文件 → 业务背景内容（v1.7.3，吸收自 OpenCodeReview --background-file）：
#   read-review-background.sh <文件路径> <内容输出路径> [解析基准目录]
#
# 主 Skill 在用户提供需求/规格文件路径后调用；边界判定全部确定性完成，不依赖模型目测：
#   - 路径解析：绝对路径原样；相对路径先按当前工作目录，不存在再按 [解析基准目录]
#     （主 Skill 传 PROJECT_DIR）；两处都不存在 = NOT_FOUND。
#   - 只读常规文件：目录 / FIFO / socket / 设备 = NOT_REGULAR_FILE（命名管道读取会阻塞）。
#   - 原始大小 ≤ 1 MiB，超限不读取 = TOO_LARGE。
#   - 规范化：剥 BOM、CRLF/CR → LF、去行尾空白、3 个以上连续空行折叠为 1 个空行；
#     非法 UTF-8 字节降级为 U+FFFD，不中断。规范化后为空 = EMPTY_CONTENT。
#   - 规范化后 > 8000 字符（按码点计，与 REVIEW_BACKGROUND 的 8000 字符硬上限同口径）
#     时在行边界截断并追加一行截断说明，输出总长仍 ≤ 8000。
#
# stdout 契约（恒 7 行、键序固定；文件不可用属 fail-open，一律 exit 0，由主 Skill
# 披露后按既有默认背景规则继续，绝不阻断审查）：
#   BACKGROUND_FILE_STATUS=OK | NOT_FOUND | NOT_REGULAR_FILE | TOO_LARGE | READ_ERROR | EMPTY_CONTENT
#   BACKGROUND_SOURCE_PATH=<解析后的绝对路径；NOT_FOUND 时为原始输入>
#   BACKGROUND_SOURCE_NAME=<文件名>
#   BACKGROUND_RAW_CHARS=<规范化后字符数；未读取为 0>
#   BACKGROUND_CHARS=<输出字符数（≤8000）；未读取为 0>
#   BACKGROUND_TRUNCATED=true | false
#   BACKGROUND_CONTENT_FILE=<内容输出路径；仅 OK 时有值>
# exit 1：用法错误（参数缺失 / 路径含换行）或内容输出文件写入失败（stderr 带标签）。

SRC_INPUT="${1:-}"
OUT_PATH="${2:-}"
BASE_DIR="${3:-}"

USAGE="用法: read-review-background.sh <文件路径> <内容输出路径> [解析基准目录]"
[ -n "$SRC_INPUT" ] || { echo "$USAGE" >&2; exit 1; }
[ -n "$OUT_PATH" ] || { echo "$USAGE" >&2; exit 1; }
case "$SRC_INPUT" in *$'\n'*|*$'\r'*) echo "文件路径不能包含换行符" >&2; exit 1 ;; esac

perl -e '
  use strict; use warnings;
  use utf8;
  use Encode qw(decode encode FB_DEFAULT);
  use Cwd qw(abs_path);

  my ($input, $out, $base) = @ARGV;
  my $MAX_BYTES = 1048576;   # 1 MiB
  my $MAX_CHARS = 8000;      # 与 REVIEW_BACKGROUND 硬上限同口径

  my $name = $input;
  $name =~ s{/+\z}{};
  $name =~ s{^.*/}{};             # 最后一段路径分量（不依赖 locale 与正则元字符处理）

  # 相对路径：先当前工作目录，再解析基准目录。
  my @cands = ($input);
  push @cands, "$base/$input" if $input !~ m{^/} && defined $base && length $base;
  my $resolved = "";
  for my $c (@cands) { if (-e $c) { $resolved = $c; last; } }

  my $emit = sub {
    my ($status, $path, $raw, $chars, $trunc, $content) = @_;
    print "BACKGROUND_FILE_STATUS=$status\n";
    print "BACKGROUND_SOURCE_PATH=$path\n";
    print "BACKGROUND_SOURCE_NAME=$name\n";
    print "BACKGROUND_RAW_CHARS=", ($raw || 0), "\n";
    print "BACKGROUND_CHARS=", ($chars || 0), "\n";
    print "BACKGROUND_TRUNCATED=", ($trunc ? "true" : "false"), "\n";
    print "BACKGROUND_CONTENT_FILE=", ($content || ""), "\n";
  };
  my $shown = length($resolved) ? (eval { abs_path($resolved) } // $resolved) : $input;
  my $skip = sub { my ($status) = @_; $emit->($status, $shown, 0, 0, 0, ""); exit 0; };

  $skip->("NOT_FOUND") unless length $resolved;
  $skip->("NOT_REGULAR_FILE") unless -f $shown;
  my $size = -s $shown;
  $skip->("TOO_LARGE") if defined $size && $size > $MAX_BYTES;
  open my $fh, "<:raw", $shown or $skip->("READ_ERROR");
  my $bytes = do { local $/; <$fh> };
  close $fh;
  $bytes = "" unless defined $bytes && length $bytes;

  my $text = decode("UTF-8", $bytes, FB_DEFAULT);
  $text =~ s/\A\x{FEFF}//;
  $text =~ s/\r\n/\n/g;
  $text =~ s/\r/\n/g;
  $text =~ s/[ \t]+$//mg;
  $text =~ s/\n{3,}/\n\n/g;
  $text =~ s/\A\s+//;
  $text =~ s/\s+\z//;
  my $raw_chars = length $text;
  $skip->("EMPTY_CONTENT") unless $raw_chars;

  my $truncated = 0;
  if ($raw_chars > $MAX_CHARS) {
    my $notice = "\n\n…（背景已截断：原文共 $raw_chars 字符，仅保留开头部分）";
    my $budget = $MAX_CHARS - length $notice;
    my $head = substr($text, 0, $budget);
    my $cut = rindex($head, "\n");
    $head = substr($head, 0, $cut) if $cut >= int($budget * 0.5);   # 优先在行边界截断
    $head =~ s/\s+\z//;
    $text = $head . $notice;
    $truncated = 1;
  }

  my $write_fail = sub { print STDERR "BACKGROUND_WRITE_ERROR=$out\n"; exit 1; };
  open my $of, ">:raw", $out or $write_fail->();
  print {$of} encode("UTF-8", $text, FB_DEFAULT) or $write_fail->();
  close $of or $write_fail->();
  $emit->("OK", $shown, $raw_chars, length($text), $truncated, $out);
' "$SRC_INPUT" "$OUT_PATH" "$BASE_DIR"
