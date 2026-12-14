#!/usr/bin/env bash
# Spec 009 AC12a: the mobile app never holds the Gemini key or calls Gemini directly.
# Fails when mobile/ contains GEMINI_API_KEY, a Google API key shape or the Gemini host.
# Usage: check-mobile-secrets.sh [dir] (default: mobile). This script lives outside mobile/.
# Skipped, and nothing else:
# - <dir>/test/dev/no_ai_provider_test.dart, by its full path: the in-app twin of this gate holds the
#   same patterns. Any other file with that name is still checked.
# - pubspec.lock (the spec allows lockfiles; it lists package hosts only) and the untracked build
#   output folders (build, .dart_tool, .gradle, Pods), which are never committed.
# Generated *.g.dart files are checked like any source: they must not match either.
set -euo pipefail
dir="${1:-mobile}"
dir="${dir%/}"
pattern='GEMINI_API_KEY|AIza[0-9A-Za-z_-]{20,}|generativelanguage'
allowed="$dir/test/dev/no_ai_provider_test.dart"
# A missing folder (a typo, a moved app) must fail, never pass as "no hits" (009 security review).
if [ ! -d "$dir" ]; then
  echo "::error::$dir/ does not exist: nothing was checked"
  exit 1
fi
# grep exits 1 for "no match" (fine) and 2 or more for an error (unreadable file, bad pattern): fail on those.
set +e
raw=$(grep -rnIE "$pattern" "$dir" \
    --exclude=pubspec.lock \
    --exclude-dir=build --exclude-dir=.dart_tool --exclude-dir=.gradle --exclude-dir=Pods)
status=$?
set -e
if [ "$status" -ge 2 ]; then
  echo "::error::grep failed (exit $status) while checking $dir/"
  exit 1
fi
# Skip the allowed file only when its path is the whole file part of the hit (anchored at the start of the line,
# 009 security review): a line elsewhere that merely contains the path is still reported.
hits=$(printf '%s\n' "$raw" | awk -v p="$allowed:" 'NF && index($0, p) != 1')
if [ -n "$hits" ]; then
  echo "::error::Gemini key or host found under $dir/ (the key lives only on the backend):"
  echo "$hits"
  exit 1
fi
echo "OK: no Gemini key or host under $dir/"
