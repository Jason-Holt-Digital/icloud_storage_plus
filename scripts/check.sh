#!/usr/bin/env bash
# Style and validation checks shared by the pre-commit hook and CI.
# Requires Flutter, uv (for lizard), and Node.js (for jscpd).
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

status=0
fail() {
  echo "error: $*" >&2
  status=1
}

echo "==> Formatting (dart format)"
dart format --output=none --set-exit-if-changed lib test example/lib || fail "run: dart format lib test example/lib"

echo "==> Static analysis (flutter analyze)"
flutter analyze || fail "flutter analyze reported issues"

echo "==> Cyclomatic complexity (lizard, CCN <= 15)"
# Test code is skipped (test/ is not listed, Swift Tests/ is excluded): lizard folds
# every closure in a Dart test main() into one function.
# scripts/lizard-baseline.txt lists functions that predate this check.
uvx --from lizard==1.26.1 lizard -l dart -l swift -C 15 -w \
  -W scripts/lizard-baseline.txt -x '*/Tests/*' \
  lib ios macos || fail "split functions above CCN 15 instead of extending the baseline"

echo "==> Duplicate code (jscpd, <= 6% duplicated lines)"
# macos/ mirrors ios/ on purpose (AGENTS.md: update both platforms), so it is skipped.
# jscpd skips files over 1000 lines or 100 KB by default; the limits below match
# the large-file gate so every allowed file is scanned.
npx --yes jscpd@4.3.0 --format dart,swift --threshold 6 --reporters console \
  --max-lines 3000 --max-size 512kb \
  --ignore '**/macos/**,**/.dart_tool/**,**/build/**' \
  lib test ios || fail "duplicated code is above 6%; extract the shared logic"

echo "==> Large files (source <= 3000 lines, any file <= 512 KB)"
while IFS= read -r -d '' file; do
  [[ -f "$file" ]] || continue
  bytes=$(($(wc -c <"$file")))
  if ((bytes > 524288)); then
    fail "$file is $bytes bytes (limit 524288)"
  fi
  case "$file" in
  *.dart | *.swift)
    lines=$(awk 'END { print NR }' "$file")
    if ((lines > 3000)); then
      fail "$file has $lines lines (limit 3000); split it"
    fi
    ;;
  esac
done < <(git ls-files -z)

echo "==> Tech debt markers (TODO/FIXME/HACK need a GitHub issue link)"
# Flutter style, which very_good_analysis enforces for Dart:
#   // TODO(username): message, https://github.com/OWNER/REPO/issues/123
# Matches markers anywhere on a line, so a marker inside a string literal also needs a link.
untracked_debt=$(git grep -nIE '(TODO|FIXME|HACK)[(:]' \
  -- lib test ios macos example/lib scripts .github |
  grep -vE 'https://github\.com/[^[:space:]]+/issues/[0-9]+' || true)
if [[ -n "$untracked_debt" ]]; then
  echo "$untracked_debt" >&2
  fail "link each TODO/FIXME/HACK to a GitHub issue"
fi

exit "$status"
