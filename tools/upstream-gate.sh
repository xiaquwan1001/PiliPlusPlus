#!/usr/bin/env bash
# Pili++ 上游投递草稿门（adapter 级：显式调用；缺草稿/缺 cpg 返回 SKIP=3，不假绿）
# 用法： tools/upstream-gate.sh --draft <pr-body.md> --repo OWNER/NAME --profile pili [其它 cpg upstream check 参数...]
set -uo pipefail
DRAFT=""; REPO=""; PROFILE="pili"; ARGS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --draft) DRAFT="${2:?}"; shift 2 ;;
    --repo) REPO="${2:?}"; shift 2 ;;
    --profile) PROFILE="${2:?}"; shift 2 ;;
    -h|--help) sed -n '2,4p' "$0"; exit 0 ;;
    *) ARGS+=("$1"); shift ;;
  esac
done
[ -n "$DRAFT" ] && [ -f "$DRAFT" ] || { echo "SKIP upstream-gate: 无草稿（$DRAFT）"; exit 3; }
command -v cpg >/dev/null 2>&1 || { echo "SKIP upstream-gate: cpg 不在 PATH"; exit 3; }
[ -n "$REPO" ] || REPO="Starfallan/PiliNara"
exec cpg upstream check --profile "$PROFILE" --repo "$REPO" --draft "$DRAFT" --exit-style cpg "${ARGS[@]}"
